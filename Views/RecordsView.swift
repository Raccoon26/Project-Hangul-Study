import SwiftUI

private struct RecordCourse: Identifiable {
    struct Line: Identifiable {
        let title: String
        let done,total: Int
        var id: String { title }
    }
    let level: LearningLevel
    let rows: [Line]
    var id: String { level.rawValue }
}

@MainActor
struct RecordsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.scenePhase) private var phase
    @State private var statistics: LearningStatistics?
    @State private var unseenWords = 0
    @State private var period = "今日"
    @State private var courses: [RecordCourse] = []
    @Environment(\.dynamicTypeSize) private var typeSize
    private let calendar = StudyLedger.tokyo()
    @State private var error: String?
    @State private var loading = false
    @State private var reloadID = UUID()
    var body: some View {
        StudyColumn {
            if let statistics = statistics {
                lifetime(statistics)
                activity(statistics)
                upcoming(statistics)
                courseDetails(statistics)
                roundDetails(statistics)
                StudySection("単語の学習") {
                    LearningValueRow("まだ見ていない",value:String(unseenWords))
                    LearningValueRow("学習で確認した",value:String(statistics.seenWords))
                    LearningValueRow("1周以上終えた単語",value:String(statistics.passedWords))
                    LearningValueRow("定着率",value:ActivityWindow.accuracy(correct:statistics.stableWords,wrong:statistics.reviewingWords))
                    LearningValueRow("長期復習の途中",value:String(statistics.reviewingWords))
                    LearningValueRow("長い間隔で復習",value:String(statistics.stableWords))
                    StudyLabel(text: "セットの完了と長期復習は重なる記録です。長い間隔は30日以上の段階を目安にしており、永久に覚えたという意味ではありません。", style: .footnote)
                }
                StudySection("文法の学習") {
                    LearningValueRow("学習で確認した",value:String(statistics.studiedGrammar))
                    LearningValueRow("定着率",value:ActivityWindow.accuracy(correct:statistics.stableGrammar,wrong:statistics.reviewingGrammar))
                    LearningValueRow("長期復習の途中",value:String(statistics.reviewingGrammar))
                    LearningValueRow("長い間隔で復習",value:String(statistics.stableGrammar))
                }
            } else if loading { ProgressView("記録を確認中") }
            if let services = model.container {
                StudySection {
                    NavigationLink("苦手な項目を確認") { SavedContentView(services:services,initial:.difficult) }.learningRow()
                    NavigationLink("維持学習") { MaintenanceView(services:services) }.learningRow()
                }
            }
            StudySection {
                Text("定着率は長期復習に入った項目のうち、間隔が30日以上の段階に進んだ割合です。自己評価は問題の正答率に含めません。途中の学習も保存されます。旧版の入力練習では再入力を含むことがあります。").font(.footnote).foregroundStyle(Color.primary).fixedSize(horizontal:false,vertical:true).accessibilityIdentifier("statistics-note")
            }
            if let error = error { Text(error); Button("読み直す") { reloadID = UUID() } }
        }
        .navigationTitle("記録").navigationBarTitleDisplayMode(.inline).task(id:reloadID) { await load() }
            .onChange(of:phase) { if $0 == .active { reloadID = UUID() } }
            .task {
                while !Task.isCancelled {
                    let now = Date()
                    guard let midnight = calendar.dateInterval(of:.day,for:now)?.end else { return }
                    do { try await Task.sleep(nanoseconds:UInt64(max(1,midnight.timeIntervalSince(now))*1_000_000_000)) }
                    catch { return }
                    reloadID = UUID()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for:.NSCalendarDayChanged)) { _ in reloadID = UUID() }
            .onReceive(NotificationCenter.default.publisher(for:UIApplication.significantTimeChangeNotification)) { _ in reloadID = UUID() }
    }
    @ViewBuilder private func lifetime(_ statistics: LearningStatistics) -> some View {
        let ledger = statistics.ledger
        if ledger.activeDays == 0 {
            StudySection("はじめての学習") {
                Text("学習を始めると、ここに進み具合や復習の予定が表示されます。")
            }
        }
        StudySection("これまでの学習") {
            LearningValueRow("連続学習",value:"\(statistics.consecutiveDays)日")
            LearningValueRow("学習した日",value:"\(ledger.activeDays)日")
            LearningValueRow("学習アクション",value:"\(ledger.spans.last?.actions ?? 0)回")
            LearningValueRow("予定された復習の完了",value:"\(ledger.spans.last?.reviews ?? 0)件")
        }
    }
    @ViewBuilder private func activity(_ statistics: LearningStatistics) -> some View {
        let ledger = statistics.ledger
        StudySection("学習量") {
            let layout = typeSize >= .xxLarge ? AnyLayout(VStackLayout(alignment:.leading)) : AnyLayout(HStackLayout())
            layout {
                ForEach(ledger.spans) { value in
                    Button {
                        period = value.id
                    } label: {
                        StudyLabel(text:value.title,style:.headline,color:StudyTheme.ink)
                            .fixedSize(horizontal:true,vertical:true)
                            .frame(maxWidth:.infinity,minHeight:44)
                            .contentShape(Rectangle())
                            .overlay(alignment:.bottom) {
                                if period == value.id { Rectangle().fill(StudyTheme.primary).frame(height:3) }
                            }
                    }.buttonStyle(.plain).accessibilityAddTraits(period == value.id ? .isSelected : [])
                }
            }
            if let span = ledger.spans.first(where:{ $0.id == period }) {
                LearningValueRow("学習した回数",value:"\(span.actions)回",valueIdentifier:"records-period")
                LearningValueRow("問題の正答率",value:ActivityWindow.accuracy(correct:span.right,wrong:span.wrong))
                LearningValueRow("正解・不正解",value:"\(span.right)問・\(span.wrong)問")
                LearningValueRow("聞き取り",value:"\(span.listening)問")
                LearningValueRow("復習した項目",value:"\(span.reviews)件")
            }
            StudyLabel(text:"日本時間の午前0時に日付が変わります。週は月曜日、月は1日からです。学習量は表示・回答などの回数です。再解答は集計から除き、正答率は正誤を判定した問題だけで計算します。",style:.footnote)
        }
        if ledger.activeDays > 0 {
            StudySection("最近7日間の学習") {
                let peak = max(1,ledger.days.map(\.actions).max() ?? 0)
                ForEach(ledger.days) { day in
                    let label = Self.dayTitle(day.date)
                    VStack(alignment:.leading,spacing:4) {
                        LearningValueRow(label,value:"\(day.actions)回")
                        ProgressView(value:Double(day.actions),total:Double(peak)).tint(StudyTheme.primary)
                            .accessibilityHidden(true)
                    }
                }
            }
        }
    }
    @ViewBuilder private func upcoming(_ statistics: LearningStatistics) -> some View {
        let ledger = statistics.ledger
        StudySection("復習の予定") {
            LearningValueRow("今できる復習",value:"\(ledger.due)件")
            LearningValueRow("今後の予定",value:"\(ledger.upcoming)件")
            if let next = ledger.nextDue { LearningValueRow("次の予定（日本時間）",value:Self.dayTitle(next,withTime:true)) }
            if let services = model.container {
                NavigationLink("復習一覧へ") { CurriculumReviewView(services:services) }.learningRow()
            }
        }
    }
    @ViewBuilder private func courseDetails(_ statistics: LearningStatistics) -> some View {
        StudySection("コース別の進み具合") {
            ForEach(courses) { course in
                NavigationLink {
                    if let services = model.container { CurriculumLevelView(services:services,level:course.level) }
                } label: {
                    VStack(alignment:.leading,spacing:8) {
                        StudyNavigationLabel(title:course.level.japaneseName)
                        ForEach(course.rows) { row in
                            LearningValueRow(row.title,value:"\(row.done) / \(row.total)")
                            ProgressView(value:Double(row.done),total:Double(row.total))
                                .accessibilityHidden(true)
                        }
                    }
                }.learningRow()
            }
            Text("各教材を初めて完了した時点で数えます。繰り返しても同じ項目は一つです。").font(.footnote)
        }
    }
    @ViewBuilder private func roundDetails(_ statistics: LearningStatistics) -> some View {
        let ledger = statistics.ledger
        if !ledger.rounds.isEmpty {
            StudySection("単語セットの周回 · 直近30回") {
                ForEach(ledger.rounds) { round in
                    VStack(alignment:.leading,spacing:6) {
                        Text("\(round.level.japaneseName) · セット\(round.number) · 通算\(round.index)回目").font(.headline)
                        Text(round.finished ? "完了" : "途中 · \((round.known+round.again)) / \(round.total)")
                        Text("覚えている \(round.known)語　もう一度 \(round.again)語")
                    }.accessibilityElement(children:.combine)
                    Divider()
                }
            }
        }
    }
    private static func dayTitle(_ day:Date, withTime:Bool = false) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier:"ja_JP")
        formatter.calendar = StudyLedger.tokyo()
        formatter.timeZone = StudyLedger.tokyo().timeZone
        formatter.dateFormat = withTime ? "yyyy年M月d日 H:mm" : "M/d（E）"
        return formatter.string(from:day)
    }
    private func load() async {
        guard let services = model.container else { return }; loading = true
        defer { if !Task.isCancelled { loading = false } }
        do {
            let now = Date()
            let loaded = try await services.progress.statistics(now:now,timeZone:calendar.timeZone)
            var count = 0, lines: [RecordCourse] = []
            for level in LearningLevel.allCases {
                var items: [RecordCourse.Line] = []
                for (kind,title) in [("lesson","文字・発音"),("vocabulary","単語"),("grammar","文法"),("listening","聞き取り")] {
                    var after = "", done = 0, total = 0
                    while true {
                        try Task.checkCancellation()
                        let ids = try await services.content.curriculumIDs(level:level,kind:kind,after:after)
                        guard let last = ids.last else { break }
                        if kind == "vocabulary" { count += try await services.progress.unseenVocabulary(in:ids) }
                        let counts = try await services.progress.curriculumCounts(ids:ids,kind:kind)
                        total += ids.count; done += counts.0
                        after = last.rawValue
                        if ids.count < 200 { break }
                    }
                    if total > 0 { items.append(.init(title:title,done:done,total:total)) }
                }
                if !items.isEmpty { lines.append(.init(level:level,rows:items)) }
            }
            try Task.checkCancellation()
            statistics = loaded; unseenWords = count; courses = lines; error = nil
        } catch is CancellationError {} catch { self.error = "記録を読み込めませんでした。保存済みの記録は変更していません。" }
    }
}

/// Keep the label and value readable without competing for one narrow line.
@MainActor
struct LearningValueRow: View {
    let title: String
    let value: String
    let valueIdentifier: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    init(_ title: String, value: String, valueIdentifier: String = "") {
        self.title = title; self.value = value; self.valueIdentifier = valueIdentifier
    }
    var body: some View {
        let layout = dynamicTypeSize >= .xxLarge || value.rangeOfCharacter(from: .letters) != nil
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        layout {
            label.frame(maxWidth: .infinity, alignment: .leading)
            number
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .font(.body).foregroundStyle(Color.primary)
        .fixedSize(horizontal: false, vertical: true)
    }
    private var label: some View { StudyLabel(text: title) }
    private var number: some View {
        StudyLabel(text: value, style: .headline)
            .accessibilityIdentifier(valueIdentifier)
    }
}
