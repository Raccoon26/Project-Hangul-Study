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
                            Text("活用・入力練習").learningRow().frame(minHeight: 44)
                        }
                    }
                    if count("listening") > 0 {
                        NavigationLink { ListeningBatchView(services:services,level:level) } label: {
                            Text("リスニング・書き取り").learningRow().frame(minHeight: 44)
                        }
                    }
                    NavigationLink { CurriculumReviewView(services:services) } label: {
                        Text("今日の復習 · 全段階").learningRow().frame(minHeight: 44)
                    }
                }
                if let next = nextLesson {
                    StudySection("次のレッスン") {
                        Button { launch = next } label: {
                            Text(next.course.lessons[next.index].title).learningRow().frame(minHeight: 44)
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
                    Text("この段階の教材はまだ収録されていません。開始位置は保存でき、収録済みのコースと復習をいつでも利用できます。").foregroundStyle(Color.primary).fixedSize(horizontal:false,vertical:true)
                    NavigationLink("収録済みの初級コース") { CurriculumLevelView(services:services,level:.beginner) }.learningRow()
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
    @State private var showWords = false
    @State private var showGrammar = false
    var body: some View {
        List {
            Text("開始位置に関係なく、これまでの復習を続けます。1回最大20項目。残りは次の回に取り組めます。").foregroundStyle(Color.primary).fixedSize(horizontal:false,vertical:true)
            Button("単語 \(app.reviews.due)語" + (app.reviews.hasActiveSession ? " · 続きから" : "")) { showWords = true }.frame(minHeight:44).disabled(app.reviews.due == 0 && !app.reviews.hasActiveSession)
            Button("文法 \(app.grammarReviews.due)項目" + (app.grammarReviews.hasActiveSession ? " · 続きから" : "")) { showGrammar = true }.frame(minHeight:44).disabled(app.grammarReviews.due == 0 && !app.grammarReviews.hasActiveSession)
            NavigationLink("リスニング \(app.listeningDue)項目" + (app.listeningReviewActive ? " · 続きから" : "")) { ListeningStudyView(services:services,level:nil) }.learningRow().disabled(app.listeningDue == 0 && !app.listeningReviewActive)
            Text("復習を待つ間も、新しい内容を学べます。").font(.footnote)
        }.navigationTitle("復習").navigationBarTitleDisplayMode(.inline).task { await app.refreshSummary() }
            .onChange(of:phase) { if $0 == .active { Task { await app.refreshSummary() } } }
            .onReceive(NotificationCenter.default.publisher(for:.NSCalendarDayChanged)) { _ in Task { await app.refreshSummary() } }
            .fullScreenCover(isPresented:$showWords,onDismiss:{Task { await app.refreshSummary() }}) { ReviewSessionView(services:services) }
            .fullScreenCover(isPresented:$showGrammar,onDismiss:{Task { await app.refreshSummary() }}) { GrammarReviewView(services:services) }
    }
}
