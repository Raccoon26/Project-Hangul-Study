import Foundation

extension SQLiteProgressRepository {
    func statistics(now: Date, timeZone: TimeZone) async throws -> LearningStatistics {
        // One read transaction gives a consistent snapshot across counters and sessions.
        try db.transaction {
            var windows: [ActivityWindow] = []
            for days in [1,7,30] {
                let bounds: [SQLValue] = [.real(StatisticsCalendar.start(days:days,now:now,timeZone:timeZone).timeIntervalSince1970),.real(now.timeIntervalSince1970)]
                let rows = try db.query("""
                SELECT COUNT(CASE WHEN outcome!='skipped' THEN 1 END) AS actions,
                COUNT(CASE WHEN outcome='correct' THEN 1 END) AS correct,
                COUNT(CASE WHEN outcome='incorrect' THEN 1 END) AS incorrect,
                COUNT(CASE WHEN skill GLOB 'production_*' AND skill NOT GLOB 'production_retry_*' AND outcome='correct' THEN 1 END) AS pc,
                COUNT(CASE WHEN skill GLOB 'production_*' AND skill NOT GLOB 'production_retry_*' AND outcome='incorrect' THEN 1 END) AS pw,
                COUNT(CASE WHEN skill GLOB 'listening_*' AND skill!='listening_retry' AND outcome='correct' THEN 1 END) AS lc,
                COUNT(CASE WHEN skill GLOB 'listening_*' AND skill!='listening_retry' AND outcome='incorrect' THEN 1 END) AS lw
                FROM study_events WHERE occurred_at>=? AND occurred_at<=?
                """,bounds)
                guard let row = rows.first else { throw DatabaseError.invalidData("Missing statistics aggregate") }
                let reviews = try db.query("""
                SELECT
                (SELECT COUNT(*) FROM review_items i JOIN review_sessions s ON s.id=i.session_id
                 WHERE s.skill IN ('vocabulary','grammar') AND i.reviewed_at>=? AND i.reviewed_at<=?) +
                (SELECT COUNT(*) FROM listening_attempts WHERE is_review=1 AND attempt=0 AND occurred_at>=? AND occurred_at<=?) AS value
                """,bounds+bounds).first?.integer("value") ?? 0
                windows.append(ActivityWindow(days:days,actions:try row.integer("actions"),correct:try row.integer("correct"),incorrect:try row.integer("incorrect"),reviews:reviews,
                    productionCorrect:try row.integer("pc"),productionWrong:try row.integer("pw"),listeningCorrect:try row.integer("lc"),listeningWrong:try row.integer("lw")))
            }
            let row = try db.query("""
            SELECT
            (SELECT COUNT(DISTINCT content_id) FROM study_events WHERE skill IN ('vocabulary_pass','vocabulary_review','vocabulary_practice') OR skill GLOB 'production_*') AS seen,
            (SELECT COUNT(DISTINCT i.content_id) FROM vocabulary_set_items i JOIN vocabulary_sets s ON s.id=i.set_id WHERE s.completed_count>0) AS passed,
            (SELECT COUNT(DISTINCT content_id) FROM study_events WHERE skill GLOB 'grammar*') AS grammar
            """).first
            let states = try db.query("""
            SELECT skill,COUNT(CASE WHEN json_extract(state_json,'$.stage')<4 THEN 1 END) AS learning,
            COUNT(CASE WHEN json_extract(state_json,'$.stage')>=4 THEN 1 END) AS stable
            FROM srs_state WHERE skill IN ('vocabulary','grammar') AND algorithm=? AND algorithm_version=? GROUP BY skill
            """,[.text(StepReviewScheduler.algorithm),.integer(Int64(StepReviewScheduler.version))])
            let word = try states.first { try $0.text("skill") == "vocabulary" }
            let grammar = try states.first { try $0.text("skill") == "grammar" }
            var days = 0
            // Walk local calendar days, including DST boundaries, until the first gap.
            while true {
                let start = StatisticsCalendar.start(days: days + 1, now: now, timeZone: timeZone)
                let end = days == 0 ? now : StatisticsCalendar.start(days: days, now: now, timeZone: timeZone)
                let comparison = days == 0 ? "<=" : "<"
                let activity = try db.query("""
                    SELECT 1 FROM study_events WHERE outcome != 'skipped'
                    AND occurred_at >= ? AND occurred_at \(comparison) ? LIMIT 1
                    """, [.real(start.timeIntervalSince1970), .real(end.timeIntervalSince1970)])
                guard !activity.isEmpty, start < end || days == 0 else { break }
                days += 1
            }
            return LearningStatistics(ledger:try readLedger(now:now,timeZone:timeZone),consecutiveDays: days, windows:windows,seenWords:try row?.integer("seen") ?? 0,passedWords:try row?.integer("passed") ?? 0,
                reviewingWords:try word?.integer("learning") ?? 0,stableWords:try word?.integer("stable") ?? 0,studiedGrammar:try row?.integer("grammar") ?? 0,
                reviewingGrammar:try grammar?.integer("learning") ?? 0,stableGrammar:try grammar?.integer("stable") ?? 0)
        }
    }
    func unseenVocabulary(in ids: [ContentID]) async throws -> Int {
        guard ids.count <= 200, Set(ids).count == ids.count else { throw ReviewError.invalidState }
        guard !ids.isEmpty else { return 0 }
        let slots = Array(repeating:"?",count:ids.count).joined(separator:",")
        let count = try db.query("SELECT COUNT(DISTINCT content_id) AS n FROM study_events WHERE content_id IN (\(slots)) AND (skill IN ('vocabulary_pass','vocabulary_review','vocabulary_practice') OR skill GLOB 'production_*')",ids.map { .text($0.rawValue) }).first?.integer("n") ?? 0
        return ids.count-count
    }
    func maintenanceWords(now: Date, limit: Int) async throws -> [ContentID] {
        // Scheduled items belong exclusively to SRS. Never pull future-due items forward.
        // Do not interrupt the membership of an active round; lookup views are not learning.
        try db.query("""
        SELECT p.content_id FROM item_progress p
        WHERE p.last_seen_at<=? AND EXISTS(SELECT 1 FROM study_events e WHERE e.content_id=p.content_id AND e.skill IN ('vocabulary_pass','vocabulary_review','vocabulary_practice'))
        AND NOT EXISTS(SELECT 1 FROM srs_state s WHERE s.content_id=p.content_id AND s.skill='vocabulary')
        AND NOT EXISTS(SELECT 1 FROM vocabulary_set_items i JOIN vocabulary_sessions s ON s.set_id=i.set_id WHERE i.content_id=p.content_id AND s.status='active')
        ORDER BY p.last_seen_at,p.content_id LIMIT ?
        """,[.real(now.addingTimeInterval(-30*86400).timeIntervalSince1970),.integer(Int64(min(20,max(1,limit))))]).map { ContentID(rawValue:try $0.text("content_id")) }
    }
}

extension SQLiteProgressRepository {
    /// All intervals use the same snapshot and the same clock. Never sum overlapping windows.
    private func readLedger(now: Date, timeZone: TimeZone) throws -> StudyLedger {
        var result = StudyLedger()
        var calendar = StudyLedger.tokyo()
        calendar.timeZone = timeZone
        let today = calendar.startOfDay(for:now)
        let end = SQLValue.real(now.timeIntervalSince1970)
        let week = calendar.dateInterval(of:.weekOfYear,for:now)?.start ?? today
        let month = calendar.dateInterval(of:.month,for:now)?.start ?? today
        let periods: [(String,Date?)] = [("今日",today),("今週",week),("今月",month),("累計",nil)]
        for (title,start) in periods {
            let bounds: [SQLValue] = [.real(start?.timeIntervalSince1970 ?? Date.distantPast.timeIntervalSince1970),end]
            guard let row = try db.query("""
                SELECT COUNT(*) AS actions,
                    COUNT(CASE WHEN outcome='correct' THEN 1 END) AS right_count,
                    COUNT(CASE WHEN outcome='incorrect' THEN 1 END) AS wrong_count,
                    COUNT(CASE WHEN skill GLOB 'listening_*' THEN 1 END) AS heard
                FROM study_events WHERE occurred_at BETWEEN ? AND ? AND outcome!='skipped'
                    AND skill NOT GLOB '*_retry' AND skill NOT GLOB '*_retry_*'
                """,bounds).first else { throw DatabaseError.invalidData("Missing activity") }
            let reviews = try db.query("""
                SELECT
                (SELECT COUNT(*) FROM review_items i JOIN review_sessions s ON i.session_id=s.id
                 WHERE s.skill IN ('vocabulary','grammar') AND i.reviewed_at BETWEEN ? AND ?) +
                (SELECT COUNT(*) FROM listening_attempts WHERE is_review=1 AND attempt=0 AND occurred_at BETWEEN ? AND ?) AS n
                """,bounds+bounds).first?.integer("n") ?? 0
            result.spans.append(.init(title:title,actions:try row.integer("actions"),
                right:try row.integer("right_count"),wrong:try row.integer("wrong_count"),
                reviews:reviews,listening:try row.integer("heard")))
        }
        for n in (0...6).reversed() {
            guard let start = calendar.date(byAdding:.day,value:-n,to:today),
                  let next = calendar.date(byAdding:.day,value:1,to:start) else { continue }
            let actions = try db.query("""
                SELECT COUNT(*) AS n FROM study_events WHERE occurred_at>=? AND occurred_at<? AND occurred_at<=?
                AND outcome!='skipped' AND skill NOT GLOB '*_retry' AND skill NOT GLOB '*_retry_*'
                """,[.real(start.timeIntervalSince1970),.real(next.timeIntervalSince1970),end]).first?.integer("n") ?? 0
            result.days.append(.init(date:start,actions:actions))
        }
        let shift = timeZone.secondsFromGMT(for:now)
        let summary = try db.query("""
            SELECT COUNT(DISTINCT date(occurred_at+?,'unixepoch')) AS days,
            COUNT(DISTINCT CASE WHEN skill GLOB 'listening_*' AND skill!='listening_retry' THEN content_id END) AS heard
            FROM study_events WHERE occurred_at<=? AND outcome!='skipped'
            """,[.integer(Int64(shift)),end]).first
        result.activeDays = try summary?.integer("days") ?? 0
        result.heard = try summary?.integer("heard") ?? 0
        let schedule = try db.query("""
            SELECT COUNT(CASE WHEN due_at<=? THEN 1 END) AS due,
              COUNT(CASE WHEN due_at>? THEN 1 END) AS future,
              CAST(MIN(CASE WHEN due_at>? THEN due_at END) AS INTEGER) AS nearest
            FROM srs_state WHERE skill IN ('vocabulary','grammar','listening')
            AND algorithm=? AND algorithm_version=?
            """,[end,end,end,.text(StepReviewScheduler.algorithm),.integer(Int64(StepReviewScheduler.version))]).first
        result.due = try schedule?.integer("due") ?? 0
        result.upcoming = try schedule?.integer("future") ?? 0
        if let first = schedule?["nearest"]?.int { result.nextDue = Date(timeIntervalSince1970:Double(first)) }

        result.rounds = try db.query("""
            WITH latest AS (
                SELECT p.id,p.pass_number,p.completed_at,v.level,v.ordinal,p.scope_content_id,p.started_at
                FROM learning_passes p JOIN vocabulary_sets v ON v.id=p.scope_content_id
                WHERE p.started_at<=? ORDER BY p.started_at DESC,p.pass_number DESC,p.id LIMIT 30
            )
            SELECT p.id,p.level,p.ordinal,p.pass_number,COUNT(*) AS total,
                   COUNT(CASE WHEN i.completed_at<=? THEN 1 END) AS graded,
                   COUNT(CASE WHEN i.completed_at<=? AND EXISTS(
                     SELECT 1 FROM vocabulary_events e JOIN vocabulary_sessions s ON s.id=e.session_id
                     WHERE s.set_id=p.scope_content_id AND e.content_id=i.content_id AND e.kind='known'
                     AND e.occurred_at=i.completed_at) THEN 1 END) AS known,
                   p.completed_at IS NOT NULL AND p.completed_at<=? AS finished
            FROM latest p JOIN pass_items i ON p.id=i.pass_id
            GROUP BY p.id ORDER BY p.started_at DESC,p.pass_number DESC,p.id
            """,[end,end,end,end]).compactMap { row in
                guard let level = LearningLevel(rawValue:try row.text("level")) else { return nil }
                let known = try row.integer("known")
                return StudyLedger.Round(id:try row.text("id"),level:level,number:try row.integer("ordinal"),
                    index:try row.integer("pass_number"),known:known,again:try row.integer("graded")-known,
                    total:try row.integer("total"),finished:try row.integer("finished")==1)
            }
        return result
    }
}
