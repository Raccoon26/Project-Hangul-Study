import Foundation

extension SQLiteProgressRepository {
    func isFavorite(_ ref: LookupReference) async throws -> Bool {
        try !db.query("SELECT 1 FROM favorites WHERE content_id=? AND content_type=?",[.text(ref.contentID.rawValue),.text(ref.kind.rawValue)]).isEmpty
    }
    func setFavorite(_ ref: LookupReference, enabled: Bool) async throws {
        guard UUID(uuidString:ref.contentID.rawValue) != nil else { throw GrammarError.invalidState }
        if enabled {
            try db.execute("INSERT INTO favorites(content_id,created_at,content_type) VALUES(?,?,?) ON CONFLICT(content_id) DO NOTHING",[.text(ref.contentID.rawValue),.real(Date().timeIntervalSince1970),.text(ref.kind.rawValue)])
        } else {
            try db.execute("DELETE FROM favorites WHERE content_id=? AND content_type=?",[.text(ref.contentID.rawValue),.text(ref.kind.rawValue)])
        }
    }
    func savedReferences(list: SavedList, kind: LookupKind?, offset: Int, now: Date) async throws -> [LookupReference] {
        let filter = kind?.rawValue ?? ""
        let rows: [SQLRow]
        switch list {
        case .favorites:
            rows = try db.query("SELECT content_id,content_type FROM favorites WHERE (?='' OR content_type=?) ORDER BY created_at DESC,content_id LIMIT 30 OFFSET ?",[.text(filter),.text(filter),.integer(Int64(max(0,offset)))])
        case .recent:
            rows = try db.query("SELECT content_id,content_type FROM recent_content WHERE (?='' OR content_type=?) ORDER BY viewed_at DESC,content_id LIMIT 30 OFFSET ?",[.text(filter),.text(filter),.integer(Int64(max(0,offset)))])
        case .difficult:
            // Recent repeated difficulty, not a permanent label from one historical error.
            rows = try db.query("""
            SELECT content_id,skill AS content_type FROM srs_state
            WHERE skill IN ('vocabulary','grammar') AND (?='' OR skill=?)
            AND algorithm=? AND algorithm_version=? AND last_review_at>=? AND last_review_at<=?
            AND json_extract(state_json,'$.failureCount')>=2
            AND json_extract(state_json,'$.consecutiveSuccesses')<2
            AND json_extract(state_json,'$.stage')<4
            AND json_extract(state_json,'$.lastResult') IN ('difficult','unsure')
            ORDER BY last_review_at DESC,content_id LIMIT 30 OFFSET ?
            """,[.text(filter),.text(filter),.text(StepReviewScheduler.algorithm),.integer(Int64(StepReviewScheduler.version)),.real(now.addingTimeInterval(-30*86400).timeIntervalSince1970),.real(now.timeIntervalSince1970),.integer(Int64(max(0,offset)))])
        }
        return try rows.map {
            guard let kind = LookupKind(rawValue:try $0.text("content_type")) else { throw GrammarError.invalidState }
            return LookupReference(contentID:ContentID(rawValue:try $0.text("content_id")),kind:kind)
        }
    }
    func rememberLookup(_ ref: LookupReference, now: Date) async throws {
        try db.transaction {
            try db.execute("INSERT INTO recent_content(content_id,content_type,viewed_at) VALUES(?,?,?) ON CONFLICT(content_id,content_type) DO UPDATE SET viewed_at=excluded.viewed_at",[.text(ref.contentID.rawValue),.text(ref.kind.rawValue),.real(now.timeIntervalSince1970)])
            try db.execute("DELETE FROM recent_content WHERE rowid NOT IN (SELECT rowid FROM recent_content ORDER BY viewed_at DESC,content_id LIMIT 30)")
        }
    }
    func beginLookupPractice(ids: [ContentID], kind: LookupKind, now: Date) async throws -> ReviewSession {
        guard !ids.isEmpty, ids.count <= 20, Set(ids).count == ids.count else { throw ReviewError.invalidState }
        return try db.transaction {
            let skill = kind.rawValue + "_practice"
            if let other = try pendingPractice(kind) {
                // The engine permits one active snapshot per practice skill.
                // Never silently substitute someone else's selection.
                guard other.ids == ids else { throw ReviewError.staleCard }
                return other
            }
            let id = UUID(), stamp = now.timeIntervalSince1970
            try db.execute("INSERT INTO review_sessions(id,skill,status,started_at,updated_at) VALUES(?,?,'active',?,?)",[.text(id.uuidString),.text(skill),.real(stamp),.real(stamp)])
            for (ordinal,contentID) in ids.enumerated() {
                try db.execute("INSERT INTO review_items(session_id,content_id,ordinal) VALUES(?,?,?)",[.text(id.uuidString),.text(contentID.rawValue),.integer(Int64(ordinal))])
            }
            return try readReviewSession(id)
        }
    }
}

extension SQLiteProgressRepository {
    func activePractice(kind: LookupKind) async throws -> ReviewSession? {
        try pendingPractice(kind)
    }

    private func pendingPractice(_ kind: LookupKind) throws -> ReviewSession? {
        guard let row = try db.query("SELECT id FROM review_sessions WHERE skill=? AND status='active'",
                                     [.text(kind.rawValue + "_practice")]).first else { return nil }
        guard let id = UUID(uuidString: try row.text("id")) else { throw ReviewError.invalidState }
        return try readReviewSession(id)
    }

    func reviewResults(_ id: UUID) async throws -> ReviewResults {
        let session = try readReviewSession(id)
        var report = ReviewResults()
        let answers = try db.query("""
            SELECT content_id,result,next_due_at FROM review_items
            WHERE session_id=? AND result IS NOT NULL ORDER BY ordinal LIMIT 30
            """, [.text(id.uuidString)])
        for row in answers {
            guard let rating = ReviewRating(rawValue:try row.text("result")) else { throw ReviewError.invalidState }
            if rating == .remembered { report.remembered += 1 }
            else { report.again.append(ContentID(rawValue:try row.text("content_id"))) }
            if !session.isPractice, case .real(let stamp)? = row["next_due_at"] {
                let date = Date(timeIntervalSince1970:stamp)
                report.earliest = min(report.earliest ?? date, date)
            }
        }
        return report
    }

    // Only the most recent real grade for each ID decides membership. Automatic
    // retries and independent practice never supersede the source assessment.
    func recentMistakes(for area: MistakeArea) async throws -> [ContentID] {
        let filter: String
        switch area {
        case .grammar: filter = "skill IN ('grammar','grammar_quiz_review')"
        case .listening: filter = "skill IN ('listening_meaning','listening_korean','listening_dictation','listening_comprehension')"
        }
        return try db.query("""
            WITH graded AS (
              SELECT content_id, outcome, occurred_at,
                     ROW_NUMBER() OVER (PARTITION BY content_id ORDER BY occurred_at DESC, rowid DESC) AS rank
              FROM study_events WHERE \(filter) AND outcome IN ('incorrect','correct')
            )
            SELECT content_id FROM graded WHERE rank=1 AND outcome='incorrect'
            ORDER BY occurred_at DESC,content_id LIMIT 20
            """).map { ContentID(rawValue:try $0.text("content_id")) }
    }

    func reviewPlan(now: Date, timeZoneID: String) async throws -> ReviewPlan {
        var plan = ReviewPlan()
        plan.vocabulary = try await reviewSummary(now: now, timeZoneID: timeZoneID)
        plan.grammar = try await grammarReviewSummary(now: now)
        plan.listening = try await listeningDue(now: now).0
        plan.audioActive = try await activeListening(scope: "review") != nil
        plan.audioPractice = try await activeListening(scope: ListeningSession.mistakesScope) != nil
        plan.wordsPractice = try pendingPractice(.vocabulary)
        plan.grammarPractice = try pendingPractice(.grammar)
        plan.missedGrammar = try await recentMistakes(for: .grammar)
        plan.missedListening = try await recentMistakes(for: .listening)

        let calendar = try StepReviewScheduler.calendar(timeZoneID: timeZoneID)
        let start = calendar.startOfDay(for: now)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { throw ReviewError.invalidState }
        plan.completed = try db.query("""
            SELECT DISTINCT r.content_id FROM review_items r JOIN review_sessions s ON s.id=r.session_id
            WHERE s.skill='vocabulary' AND r.reviewed_at>=? AND r.reviewed_at<? ORDER BY r.content_id LIMIT 30
            """, [.real(start.timeIntervalSince1970), .real(end.timeIntervalSince1970)])
            .map { ContentID(rawValue: try $0.text("content_id")) }
        plan.words = try scheduledWordIDs(now: now, limit: 30).map { ContentID(rawValue: $0) }
        if let active = try db.query("SELECT id FROM review_sessions WHERE skill='vocabulary' AND status='active'").first,
           let activeID = UUID(uuidString: try active.text("id")) {
            let session = try readReviewSession(activeID)
            if let current = session.currentID, let index = session.ids.firstIndex(of:current) {
                let rest = session.ids[index...].filter { plan.words.contains($0) }
                plan.words = Array((rest + plan.words.filter { !rest.contains($0) }).prefix(30))
            }
        }
        let upcoming = try db.query("""
            SELECT due_at FROM srs_state WHERE skill='vocabulary' AND algorithm=? AND algorithm_version=? AND due_at>?
            ORDER BY due_at,content_id LIMIT 1
            """,[.text(StepReviewScheduler.algorithm),.integer(Int64(StepReviewScheduler.version)),.real(now.timeIntervalSince1970)])
        if case .real(let due)? = upcoming.first?["due_at"] { plan.next = Date(timeIntervalSince1970:due) }
        return plan
    }
}
