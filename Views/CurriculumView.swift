import SwiftUI

@MainActor
struct CurriculumView: View {
    let services: AppContainer
    @State private var current: LearningLevel?
    @State private var totals: [LearningLevel: Int] = [:]
    @State private var loadError: String?

    var body: some View {
        List {
            ForEach(Array(LearningLevel.allCases.enumerated()), id: \.element.rawValue) { index, level in
                NavigationLink {
                    CurriculumLevelView(services: services, level: level)
                } label: {
                    HStack(spacing: 18) {
                        Image(systemName: level == .maintenance ? "arrow.triangle.2.circlepath" : "book.fill")
                            .font(.title).foregroundStyle([StudyTheme.primary, .teal, .blue, .orange, .indigo][index % 5])
                            .frame(width: 48).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(level.japaneseName).font(.headline)
                            if level == .maintenance {
                                Text("苦手な項目・復習")
                            } else if let total = totals[level], total > 0 {
                                Text("単語 \(total)語")
                            } else if level == .hangul {
                                Text("文字・発音・書き方")
                            } else if totals[level] == 0 {
                                Text("開始位置を設定")
                            }
                        }.font(.subheadline).foregroundStyle(StudyTheme.ink)
                        Spacer(minLength: 0)
                        if current == level {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(StudyTheme.accent)
                                .accessibilityLabel("現在のコース")
                        }
                    }.padding(.vertical, 8).padding(.horizontal, 8)
                }
                .accessibilityIdentifier("course." + level.rawValue)
                .listRowBackground(current == level ? StudyTheme.pale : Color(uiColor: .systemBackground))
            }
            NavigationLink("開始位置・レベル診断") { PlacementView(services: services) }.learningRow()
            if let loadError {
                Text(loadError)
                Button("読み直す") { Task { await load() } }
            }
        }.navigationTitle("学習コース").navigationBarTitleDisplayMode(.inline)
            .task { await load() }
    }

    private func load() async {
        do {
            current = try await services.progress.curriculumProfile()?.level
            for level in LearningLevel.allCases {
                try Task.checkCancellation()
                totals[level] = try await services.content.vocabularyCount(level: level)
            }
            loadError = nil
        } catch is CancellationError {
            return
        } catch {
            loadError = LearningErrorMessage.message(for: error)
        }
    }
}
@MainActor
struct CurriculumLevelView: View {
    let services: AppContainer
    let level: LearningLevel
    @State private var counts: [CurriculumCount] = []
    @State private var courses: [Course] = []
    @State private var doneLessons: Set<ContentID> = []
    @State private var launch: LessonLaunch?
    @State private var error: String?
    @State private var loading = true
    @State private var saved = false
    @State private var saving = false
    private struct LessonLaunch: Identifiable { let course: Course; let index: Int; var id: String { course.lessons[index].id.rawValue } }
    private func count(_ kind: String) -> Int { counts.first { $0.kind == kind }?.total ?? 0 }
    var body: some View {
        StudyColumn {
            StudySection {
                Button(saved ? "開始位置に設定しました" : "ここから始める") { Task { await select() } }.frame(minHeight:44).disabled(saved || saving)
                Text("開始位置を変えても、学習記録と復習予定は残ります。").font(.footnote).foregroundStyle(Color.primary).fixedSize(horizontal:false,vertical:true)
            }
            if level == .maintenance {
                StudySection {
                    Text("終わりを決めず、これまでの内容を復習します。未学習のコースにも戻れます。")
                    NavigationLink("維持学習を始める") { MaintenanceView(services:services) }.learningRow()
                    NavigationLink("活用・入力を練習") { ProductionCatalogView(services:services) }.learningRow()
                    NavigationLink("聞いて確認") { ListeningCatalogView(services:services) }.learningRow()
                }
            } else {
                if loading { ProgressView("進み具合を確認中") }
                StudySection("学ぶ") {
                    if count("vocabulary") > 0 {
                        NavigationLink {
                            VocabularyStudySetsView(services:services,level:level)
                        } label: {
                            StudyNavigationLabel(title: "単語 · 小さなセットで回読")
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("course.words")
                    }
                    if count("grammar") > 0 {
                        NavigationLink {
                            GrammarCatalogView(services:services,level:level)
                        } label: {
                            StudyNavigationLabel(title: "文法 · 意味と使い方")
                        }
                        .buttonStyle(.plain)
                    }
                    if count("vocabulary") > 0 {
                        NavigationLink { ProductionCatalogView(services:services,level:level) } label: {
                            StudyNavigationLabel(title:"活用・入力練習")
                        }
                    }
                    if count("listening") > 0 {
                        NavigationLink { ListeningBatchView(services:services,level:level) } label: {
                            StudyNavigationLabel(title:"リスニング・書き取り")
                        }
                    }
                    NavigationLink { CurriculumReviewView(services:services) } label: {
                        StudyNavigationLabel(title:"今日の復習 · 全段階")
                    }
                }
                if let next = nextLesson {
                    StudySection("次のレッスン") {
                        Button { launch = next } label: {
                            StudyNavigationLabel(title:next.course.lessons[next.index].title)
                        }
                    }
                }
                ForEach(courses) { course in
                    StudySection(course.title) {
                        StudyProgress(completed: course.lessons.filter { doneLessons.contains($0.id) }.count,
                                      total: course.lessons.count)
                        StudyLabel(text: course.description, style: .subheadline)
                        ForEach(Array(course.lessons.enumerated()),id:\.element.id) { index,lesson in
                            Button { launch = LessonLaunch(course:course,index:index) } label: {
                                HStack {
                                    StudyLabel(text: "第\(index + 1)章、" + lesson.title)
                                    Spacer()
                                    if doneLessons.contains(lesson.id) {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(StudyTheme.accent)
                                            .accessibilityLabel("完了")
                                    }
                                }
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                        }
                    }
                }
                if !loading && counts.allSatisfy({ $0.total == 0 }) {
                    StudyRecovery(icon:"books.vertical",title:"教材の準備中",
                                  message:"この段階の教材はまだ収録されていません。開始位置は保存でき、収録済みのコースと復習をいつでも利用できます。") {
                        NavigationLink("収録済みの初級コース") {
                            CurriculumLevelView(services:services,level:.beginner)
                        }.buttonStyle(StudyActionStyle(primary:false))
                    }
                }
                StudySection("学習の記録") {
                    ForEach(counts.filter { $0.total > 0 }) { value in
                        VStack(alignment:.leading,spacing:8) {
                            StudyProgress(completed: value.completed, total: value.total)
                            Text("\(value.title) · \(value.completed) / \(value.total) 確認済み")
                            if value.kind != "lesson" { Text("長期復習が進んだ項目：\(value.stable)").font(.caption).foregroundStyle(Color.primary).fixedSize(horizontal:false,vertical:true) }
                        }.padding(.vertical,4)
                    }
                    Text("確認済みと長期記憶は別の記録です。教材が増えると総数は増えますが、確認済みの記録は消えません。長期復習は30日以上の段階を目安に表示します。").font(.footnote).foregroundStyle(Color.primary).fixedSize(horizontal:false,vertical:true).accessibilityIdentifier("curriculum-progress-note")
                }
                if !counts.isEmpty && counts.contains(where: { $0.total > 0 }) && counts.allSatisfy({ $0.completed == $0.total }), let next = nextLevel {
                    StudySection {
                        Text("収録されている内容を一通り確認しました。復習を続けながら次の段階も見てみましょう。")
                        NavigationLink("次の段階："+next.japaneseName) { CurriculumLevelView(services:services,level:next) }.learningRow()
                    }
                }
            }
            if let error = error { Text(error); Button("読み直す") { Task { await load() } } }
        }
        .buttonStyle(.plain)
        // Keep VoiceOver in the active lesson while the course list is covered.
        .accessibilityHidden(launch != nil)
        .navigationTitle(level.japaneseName).navigationBarTitleDisplayMode(.inline)
            .task { await load() }
            .fullScreenCover(item:$launch,onDismiss:{ Task { await load() } }) { item in
                LessonFlowView(services:services,course:item.course,start:item.index)
            }
    }
    private var nextLesson: LessonLaunch? {
        for course in courses {
            if let index = course.lessons.firstIndex(where: { !doneLessons.contains($0.id) }) { return LessonLaunch(course:course,index:index) }
        }
        return nil
    }
    private var nextLevel: LearningLevel? {
        guard let i = LearningLevel.allCases.firstIndex(of:level), i+1 < LearningLevel.allCases.count else { return nil }
        return LearningLevel.allCases[i+1]
    }
    private func select() async {
        guard !saving else { return }; saving = true
        defer { saving = false }
        do { try await services.progress.saveCurriculumProfile(CurriculumProfile(level:level,skippedHangul:level != .hangul)); saved = true }
        catch { self.error = LearningErrorMessage.message(for: error) }
    }
    private func load() async {
        loading = true; error = nil
        defer { loading = false }
        do {
            var values: [CurriculumCount] = []; var lessonIDs = Set<ContentID>()
            for kind in ["lesson","vocabulary","grammar","listening"] {
                var count = CurriculumCount(kind:kind); var after = ""
                while true {
                    try Task.checkCancellation()
                    let ids = try await services.content.curriculumIDs(level:level,kind:kind,after:after)
                    if ids.isEmpty { break }
                    let progress = try await services.progress.curriculumCounts(ids:ids,kind:kind)
                    count.total += ids.count; count.completed += progress.0; count.stable += progress.1
                    if kind == "lesson" { lessonIDs.formUnion(ids) }
                    after = ids.last?.rawValue ?? after
                    if ids.count < 200 { break }
                }
                values.append(count)
            }
            counts = values
            courses = try await services.content.courses().compactMap { c in
                let lessons = c.lessons.filter { lessonIDs.contains($0.id) }
                return lessons.isEmpty ? nil : Course(id:c.id,title:c.title,description:c.description,lessons:lessons)
            }
            doneLessons = Set(try await services.progress.lessonProgress().filter { $0.completedCount > 0 }.map(\.lessonID))
        } catch is CancellationError {} catch { self.error = LearningErrorMessage.message(for: error) }
    }
}

@MainActor
struct CurriculumReviewView: View {
    let services: AppContainer
    @EnvironmentObject private var app: AppModel
    @Environment(\.scenePhase) private var phase
    @State private var plan = ReviewPlan()
    @State private var words: [LookupEntry] = []
    @State private var done: [LookupEntry] = []
    @State private var started = false
    @State private var version = UUID()
    @State private var message: String?
    @State private var route: PracticeDestination?

    var body: some View {
        StudyColumn {
            if let message {
                Text(message)
                Button("読み直す") { Task { await refresh() } }.buttonStyle(StudyActionStyle(primary: false))
            } else if !started {
                ProgressView("復習予定を確認中")
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text("今日の復習").font(.title.bold()).accessibilityAddTraits(.isHeader)
                    Text("\(plan.total)項目").font(.largeTitle.bold()).monospacedDigit()
                    Text("予定日を迎えた教材です。途中で閉じても、前回の位置から再開できます。")
                }
                StudySection("予定に沿って復習") {
                    Button { route = .words(nil) } label: {
                        StudyNavigationLabel(title: "単語 \(plan.vocabulary.due)語" + (plan.vocabulary.hasActiveSession ? " · 続きから" : ""))
                    }.disabled(plan.vocabulary.due == 0 && !plan.vocabulary.hasActiveSession)
                    Divider()
                    Button { route = .grammar(nil) } label: {
                        StudyNavigationLabel(title: "文法 \(plan.grammar.due)項目" + (plan.grammar.hasActiveSession ? " · 続きから" : ""))
                    }.disabled(plan.grammar.due == 0 && !plan.grammar.hasActiveSession)
                    Divider()
                    NavigationLink {
                        ListeningStudyView(services:services,level:nil)
                    } label: {
                        StudyNavigationLabel(title: "リスニング \(plan.listening)項目" + (plan.audioActive ? " · 続きから" : ""))
                    }.disabled(plan.listening == 0 && !plan.audioActive)
                }
                StudySection("単語の予定") {
                    LearningValueRow("今日の確認済み", value: "\(plan.vocabulary.completedToday)語")
                    LearningValueRow("期限を過ぎた単語", value: "\(plan.vocabulary.overdue)語")
                    if let next = plan.next {
                        LearningValueRow("次の予定",value:next.formatted(date:.abbreviated,time:.shortened))
                    }
                    if !words.isEmpty {
                        DisclosureGroup("復習する単語 · \(words.count)語") {
                            reviewEntries(words, status:"予定")
                        }.frame(minHeight:44)
                    } else if plan.vocabulary.due == 0 {
                        Text("今のところ、復習予定の単語はありません。")
                    }
                    if !done.isEmpty {
                        DisclosureGroup("今日確認した単語 · \(done.count)語") {
                            reviewEntries(done,status:"確認済み")
                        }.frame(minHeight:44)
                    }
                    Text("復習時刻の早い順に最大30語を表示します。保留中の教材は学習済みにはなりません。").font(.footnote)
                }
                StudySection("自主練習") {
                    Text("間違えた問題や選んだ教材を練習できます。次の復習日は変わりません。").font(.subheadline)
                    if let s = plan.wordsPractice { resume(s, title:"単語の練習を再開") }
                    if let s = plan.grammarPractice { resume(s, title:"文法の練習を再開") }
                    if plan.audioPractice {
                        NavigationLink("聞き取りの自主練習を再開") {
                            ListeningStudyView(services:services,level:nil,resumeScope:ListeningSession.mistakesScope)
                        }.learningRow()
                    }
                    NavigationLink { SavedContentView(services:services,initial:.difficult,initialKind:.vocabulary) } label: {
                        StudyNavigationLabel(title:"苦手な単語")
                    }
                    NavigationLink { SavedContentView(services:services,initial:.difficult,initialKind:.grammar,errorsOnly:true) } label: {
                        StudyNavigationLabel(title:"文法の間違い · \(plan.missedGrammar.count)項目")
                    }
                    NavigationLink { ListeningErrorsView(services:services) } label: {
                        StudyNavigationLabel(title:"聞き取りの間違い · \(plan.missedListening.count)問")
                    }
                    NavigationLink { SavedContentView(services:services) } label: {
                        StudyNavigationLabel(title:"お気に入り・選んで練習")
                    }
                    NavigationLink { MaintenanceView(services:services) } label: {
                        StudyNavigationLabel(title:"維持学習")
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .navigationTitle("復習").navigationBarTitleDisplayMode(.inline)
        .task { await refresh() }
        .onChange(of:phase) { if $0 == .active { Task { await refresh() } } }
        .onReceive(NotificationCenter.default.publisher(for:.NSCalendarDayChanged)) { _ in Task { await refresh() } }
        .fullScreenCover(item:$route,onDismiss:{Task { await refresh() }}) { target in
            switch target {
            case .words(let id): ReviewSessionView(services:services,practiceID:id)
            case .grammar(let id): GrammarReviewView(services:services,practiceID:id)
            }
        }
    }

    private enum PracticeDestination: Identifiable {
        case words(UUID?), grammar(UUID?)
        var id: String {
            switch self {
            case .words(let id): return "words" + (id?.uuidString ?? "")
            case .grammar(let id): return "grammar" + (id?.uuidString ?? "")
            }
        }
    }

    private func reviewEntries(_ entries:[LookupEntry],status:String) -> some View {
        ForEach(entries) { entry in
            HStack(alignment:.firstTextBaseline,spacing:12) {
                Text(entry.title).font(.title3.weight(.semibold))
                Spacer()
                Text(status).font(.subheadline)
            }.padding(.vertical,6).accessibilityElement(children:.combine)
        }
    }

    private func resume(_ s:ReviewSession,title:String) -> some View {
        Button { route = s.skill == "grammar" ? .grammar(s.id) : .words(s.id) } label: {
            StudyNavigationLabel(title:title+" · \(s.processedCount)/\(s.ids.count)")
        }
    }

    private func refresh() async {
        let token = UUID()
        version = token
        await app.refreshSummary()
        do {
            try await services.progress.configureReviewContentVersion(services.metadata.contentVersion)
            let new = try await services.progress.reviewPlan(now:Date(),timeZoneID:TimeZone.current.identifier)
            let dueRows = try await titles(new.words)
            let reviewed = try await titles(new.completed)
            guard version == token else { return }
            plan = new
            words = dueRows
            done = reviewed
            started = true
            message = nil
        } catch is CancellationError {
        } catch { if version == token { message = LearningErrorMessage.message(for:error) } }
    }

    private func titles(_ ids:[ContentID]) async throws -> [LookupEntry] {
        var result:[LookupEntry] = []
        for id in ids {
            try Task.checkCancellation()
            if let entry = try await services.content.lookupEntry(LookupReference(contentID:id,kind:.vocabulary)) {
                result.append(entry)
            }
        }
        return result
    }
}
