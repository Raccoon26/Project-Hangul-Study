import SwiftUI

@MainActor
struct ListeningCatalogView: View {
    let services: AppContainer
    @Environment(\.scenePhase) private var scenePhase
    @State private var due = 0
    @State private var activeReview = false
    @State private var error: String?
    var body: some View {
        StudyColumn {
            StudySection("今日の復習") {
                NavigationLink("\(due)項目 · \(activeReview ? "続きから" : "復習する")") {
                    ListeningStudyView(services:services,level:nil)
                }.disabled(due == 0 && !activeReview)
            }
            StudySection("音声を聞いて練習") {
                ForEach([LearningLevel.intro,.beginner,.lowerIntermediate],id:\.rawValue) { level in
                    NavigationLink {
                        ListeningBatchView(services:services,level:level)
                    } label: {
                        StudyNavigationLabel(title: level.japaneseName)
                    }
                }
                Text("再生ボタンを押すと音声が流れます。1回最大20問。途中で閉じても続きから再開できます。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if let error = error { Text(error) }
            StudySection("自主練習") {
                NavigationLink { ListeningErrorsView(services:services) } label: {
                    StudyNavigationLabel(title:"間違えた問題を練習")
                }
            }
        }.buttonStyle(.plain).navigationTitle("リスニング").task { await refresh() }
            .onChange(of:scenePhase) { if $0 == .active { Task { await refresh() } } }
            .onReceive(NotificationCenter.default.publisher(for:.NSCalendarDayChanged)) { _ in Task { await refresh() } }
    }
    private func refresh() async {
        do {
            due = try await services.progress.listeningDue(now:Date()).0
            activeReview = try await services.progress.activeListening(scope:"review") != nil
            error = nil
        } catch {
            self.error = LearningErrorMessage.message(for: error)
        }
    }
}
@MainActor
struct ListeningBatchView: View {
    let services: AppContainer
    let level: LearningLevel
    @State private var batches: [Batch] = []
    @State private var courses: [Course] = []
    @State private var busy = false
    @State private var more = true
    @State private var error: String?
    private struct Batch: Identifiable { let id: Int; let count: Int }
    var body: some View {
        List {
            if !courses.isEmpty {
                Section("短いレッスン") {
                    ForEach(courses) { course in
                        NavigationLink(course.title) { ListeningCourseView(services:services,course:course,level:level) }
                    }
                }
            }
            ForEach(batches) { batch in
                NavigationLink("練習 \(batch.id+1) · \(batch.count)問") {
                    ListeningStudyView(services:services,level:level,batch:batch.id)
                }
            }
            if more { Button("続きを表示") { Task { await load() } }.disabled(busy) }
            if let error = error { Text(error) }
        }.navigationTitle(level.japaneseName + "リスニング")
            .task { if batches.isEmpty { await load() } }
    }
    private func load() async {
        guard !busy else { return }; busy = true; error = nil
        defer { busy = false }
        do {
            if batches.isEmpty { courses = try await services.content.listeningCourses(level:level) }
            let rows = try await services.content.listeningBatches(level:level,after:batches.last?.id ?? -1)
            batches += rows.map { Batch(id:$0.0,count:$0.1) }; more = rows.count == 30
        } catch { self.error = LearningErrorMessage.message(for: error) }
    }
}
@MainActor
struct ListeningCourseView: View {
    let services: AppContainer
    let course: Course
    let level: LearningLevel
    @State private var completed: Set<ContentID> = []
    @State private var error: String?
    var body: some View {
        List {
            Text(course.description)
            Text("まず内容理解、別の機会に書き取り等へ。1回5問でも途中で止められます。文法・単語の説明は解答後に確認できます。3〜10分を目安に、無理なく区切ってください。")
                .font(.footnote).foregroundStyle(.secondary)
            NavigationLink("先に文法を復習する") { GrammarCatalogView(services:services,level:level) }
            ForEach(course.lessons) { lesson in
                NavigationLink {
                    ListeningStudyView(services:services,level:level,lessonID:lesson.id)
                } label: {
                    HStack {
                        Text(lesson.title + " · \(lesson.itemCount)問")
                        Spacer()
                        if completed.contains(lesson.id) { Text("確認済み").font(.caption) }
                    }.frame(minHeight:44)
                }
            }
            if let error = error { Text(error) }
        }.navigationTitle(course.title).task {
            do {
                var done: Set<ContentID> = []
                for lesson in course.lessons {
                    let ids = try await services.content.listeningLessonIDs(lesson:lesson.id)
                    let counts = try await services.progress.curriculumCounts(ids:ids,kind:"listening")
                    if counts.0 == ids.count { done.insert(lesson.id) }
                }
                completed = done; error = nil
            } catch { self.error = LearningErrorMessage.message(for:error) }
        }
    }
}
@MainActor
private struct ListeningFeedbackContextView: View {
    let services: AppContainer
    let source: ContentID
    @State private var context: ListeningContext?
    @State private var error: String?
    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            if let context = context {
                if let point = context.learningPoint { Text(point).foregroundStyle(.secondary) }
                ForEach(context.references) { entry in
                    NavigationLink(entry.title + " · " + entry.meaning) { LookupDetailView(services:services,reference:entry.reference) }
                }
            }
            if let error = error { Text(error) }
        }.task {
            do { context = try await services.content.listeningContext(source:source); error = nil }
            catch { self.error = LearningErrorMessage.message(for:error) }
        }
    }
}
@MainActor
struct ListeningStudyView: View {
    let services: AppContainer
    let level: LearningLevel?
    var batch = 0
    var resumeScope: String? = nil
    var correctionIDs: [ContentID] = []
    var lessonID: ContentID? = nil
    @EnvironmentObject private var audio: KoreanAudioService
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var focused: Bool
    @State private var session: ListeningSession?
    @State private var input = ""
    @State private var draftSequence = 0
    @State private var busy = false
    @State private var error: String?
    @State private var empty = false
    @State private var playback: Playback?
    private struct Playback { let token: UUID; let question: ContentID; let speed: AudioSpeed; let revision: Int }
    private var scope: String { resumeScope ?? (lessonID.map { "lesson:"+(level?.rawValue ?? LearningLevel.lowerIntermediate.rawValue)+":"+$0.rawValue } ?? (level.map { "practice:"+$0.rawValue+":\(batch)" } ?? "review")) }
    private var drilling: Bool { scope == ListeningSession.mistakesScope }

    var body: some View {
        ScrollViewReader { proxy in
          ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let s = session {
                    if s.completed {
                        StudyResult(title: "練習完了", detail: s.independent ? "間違えた問題の自主練習" : "リスニングの結果",
                                    rows: [("確認した問題", "\(s.questions.count)問"),
                                           ("初回の正解", "\(s.correct) / \(s.questions.count) 正解"),
                                           ("再確認での正解", "\(s.retrySuccess) / \(s.wrong)問")])
                        Text(s.independent ? "復習予定や元の正答率は変更していません。" :
                            "結果を保存しました。再確認の正解は、初回の正答率には含みません。")
                        if s.wrong > s.retrySuccess {
                            Text("もう一度確認したい問題：\(s.wrong - s.retrySuccess)問").font(.headline)
                        }
                        if !s.independent && s.wrong > 0 {
                            NavigationLink("聞き取りの間違いを練習") { ListeningErrorsView(services: services) }
                                .learningRow().frame(minHeight: 44)
                        }
                        Button(s.independent ? "同じ問題をもう一度" : level == nil ? "残りの復習を確認" : "もう一度練習") {
                            Task { await open() }
                        }.buttonStyle(StudyActionStyle()).disabled(busy)
                    } else if let q = s.current {
                        LearningTurnHeader(title: s.retrying ? "間違えた問題をもう一度" : s.independent ? "オーディオ自主練習" : s.isReview ? "予定された復習" : "聞き取り練習",
                                           progress: s.progressTitle, completed: s.roundIndex, total: s.roundTotal)
                        Text(q.task == .dictation ? "書き取り" : "選択問題")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(StudyTheme.accent)
                        Text(q.prompt).font(.headline).fixedSize(horizontal:false,vertical:true)
                            .accessibilityAddTraits(.isHeader)
                        audioControls(q,s:s)
                        if s.result == nil {
                            if q.task == .dictation {
                                TextField("韓国語で入力",text:$input,axis:.vertical)
                                    .lineLimit(1...5)
                                    .padding(12)
                                    .background(StudyTheme.pale, in: RoundedRectangle(cornerRadius: 6))
                                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(focused ? StudyTheme.primary : StudyTheme.secondary))
                                    .id("listening-answer")
                                    .textFieldStyle(.plain).font(.title2).focused($focused)
                                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                                    .submitLabel(.done).onSubmit { submit(input) }
                                    .accessibilityLabel("聞こえた韓国語を入力")
                                    .disabled(busy)
                                Text("文中の句読点は入力してください。文末の「.」「!」「?」は省略できます。単語の間の空白も確認してください。")
                                    .font(.footnote).foregroundStyle(.secondary)
                                if input.count > 500 { Text("500文字以内で入力してください。") }
                            } else if s.revealsChoices {
                                ForEach(q.choices) { choice in
                                    Button { submit(choice.id) } label: {
                                        Text(choice.text).multilineTextAlignment(.leading)
                                            .padding(.horizontal, 14).padding(.vertical, 10)
                                            .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                                            .background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 7))
                                            .overlay(RoundedRectangle(cornerRadius: 7).stroke(StudyTheme.secondary))
                                            .contentShape(Rectangle())
                                    }.buttonStyle(.plain).disabled(!s.heard || audio.isPlaying || busy || error != nil)
                                }
                            }
                            if !s.heard {
                                Text("まず音声を最後まで聞いてください。")
                                    .font(.footnote).foregroundStyle(Color.primary)
                            }
                        } else if let result = s.result {
                            StudyFeedback(correct: result == .correct,
                                title: result == .correct ? "✓ 正解" : result == .spacing ? "ほぼ正解です。分かち書きを確認しましょう" : "もう一度確認しましょう") {
                                // Transcript is conditionally created, never hidden with opacity/accessibility alone.
                                Text(q.transcript).font(.largeTitle).accessibilityLabel("韓国語の原文："+q.transcript)
                                Text(q.translation).font(.title3)
                                if q.task == .dictation { Text("入力した答え："+(s.answer ?? "")).foregroundStyle(StudyTheme.ink) }
                                else if let correct = q.choices.first(where: { $0.id == q.correctID }) { Text("正解："+correct.text) }
                                Text(q.explanation).foregroundStyle(.secondary)
                            }.id("listening-result")
                            ListeningFeedbackContextView(services:services,source:q.sourceID).id(q.id)
                        }
                    }
                } else if empty {
                    Text("今のところ、出題できる項目はありません。記録はそのまま保存されています。")
                    if level == nil && !drilling { Text("利用できない教材は保留し、復習予定を残しています。教材更新後に再確認します。").font(.footnote) }
                }
                if busy { ProgressView() }
                if let error = error { Text(error); Button("記録を読み直す") { Task { await open() } }.frame(minHeight:44) }
            }.frame(maxWidth:600,alignment:.leading).padding(20).frame(maxWidth:.infinity)
                .id("listening-top")
          }
          .onChange(of: session?.result) { value in
              if value != nil { proxy.scrollTo("listening-result", anchor: .top) }
          }
          .onChange(of: session?.revision) { _ in
              if session?.result == nil && session?.heard != true { proxy.scrollTo("listening-top", anchor: .top) }
          }
          .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
              if focused { proxy.scrollTo("listening-answer", anchor: .center) }
          }
        }.safeAreaInset(edge:.bottom) {
            if let s = session, let q = s.current {
                if s.result != nil {
                    Button("次へ") { Task { await change(.next, expectedRevision:s.revision) } }
                        .buttonStyle(StudyActionStyle()).frame(maxWidth:600)
                        .padding().background(.regularMaterial).disabled(busy || error != nil)
                } else if q.task == .dictation {
                    Button("答える") { submit(input) }
                        .buttonStyle(StudyActionStyle()).frame(maxWidth:600)
                        .padding().background(.regularMaterial)
                        .disabled(!s.heard || busy || audio.isPlaying || error != nil || ProductionAnswer.normalize(input).isEmpty || input.count > 500)
                }
            }
        }.navigationTitle(drilling ? "聞き取りの間違い" : level?.japaneseName ?? "今日の復習").navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden,for:.tabBar).scrollDismissesKeyboard(.interactively)
            .toolbar { ToolbarItemGroup(placement:.keyboard) { Spacer(); Button("閉じる") { focused = false } } }
            .task { if session == nil { await open() } }
            .onChange(of:input) { saveDraft($0) }
            .onDisappear { saveDraft(input); playback = nil; audio.stop() }
            .onChange(of:scenePhase) { if $0 != .active { playback = nil; audio.stop() } }
            .onChange(of:audio.completedPlaybackCount) { _ in
                guard let play = playback, audio.completedRequest == play.token, let s = session, s.current?.id == play.question, s.revision == play.revision else { return }
                playback = nil
                Task { await change(.played(play.speed), expectedRevision:play.revision) }
            }
    }
    @ViewBuilder private func audioControls(_ q: ListeningQuestion,s: ListeningSession) -> some View {
        let availability = audio.availability(for:q.audio)
        if availability == .available {
            VStack(spacing:12) {
                Button { play(q,s:s,speed:.normal) } label: {
                    Label(s.heard ? "もう一度" : "聞く",systemImage:"speaker.wave.2.fill")
                        .font(.headline).fixedSize(horizontal:false,vertical:true).frame(maxWidth:.infinity,minHeight:60)
                }.buttonStyle(StudyActionStyle()).disabled(busy)
                LearningAudioControlRow {
                    Button { play(q,s:s,speed:.slow) } label: { Text("ゆっくり").fixedSize(horizontal:false,vertical:true).frame(maxWidth:.infinity,minHeight:44) }.disabled(busy)
                    Button { playback = nil; audio.stop() } label: { Text("停止").frame(maxWidth:.infinity,minHeight:44) }.disabled(!audio.isPlaying)
                }
                if audio.isPlaying {
                    Text(audio.speed == .slow ? "ゆっくり再生中" : "再生中").font(.subheadline)
                } else if s.heard {
                    Label("再生が終わりました",systemImage:"checkmark").font(.subheadline)
                }
                Text(q.audio.source == .systemTTS ? "システム音声" : "確認用の録音音声").font(.caption).foregroundStyle(.secondary)
            }.frame(maxWidth:600)
        } else if let message = audio.availability(for:q.audio).message {
            Text(message)
            Text("音声が使える状態になってから再開してください。途中の記録は保存されています。").font(.footnote)
        }
        if let message = audio.message { Text(message).font(.footnote) }
        if audio.message != nil || availability != .available {
            Button("再生をやり直す") { play(q, s:s, speed:.normal) }
                .buttonStyle(StudyActionStyle(primary:false)).disabled(busy)
        }
    }
    private func play(_ q: ListeningQuestion,s: ListeningSession,speed: AudioSpeed) {
        guard !busy else { return }
        focused = false
        playback = nil
        if audio.play(q.audio,speed:speed) {
            playback = Playback(token: audio.currentRequest, question:q.id, speed:speed, revision:s.revision)
        }
    }
    private func submit(_ answer: String) {
        guard !busy, !audio.isPlaying, error == nil, session?.mayAnswer == true, session?.result == nil,
              !ProductionAnswer.normalize(answer).isEmpty, answer.count <= 500 else { return }
        let revision = session?.revision
        focused = false; Task { await change(.submit(answer), expectedRevision:revision) }
    }
    private func open() async {
        guard !busy else { return }; busy = true; error = nil; empty = false
        defer { busy = false }
        do {
            try await services.progress.configureReviewContentVersion(services.metadata.contentVersion)
            let saved = try await services.progress.activeListening(scope:scope)
            if let saved {
                if drilling && !correctionIDs.isEmpty && saved.questions.map(\.itemID) != correctionIDs {
                    throw VocabularyStudyError.staleState
                }
                session = saved
            } else {
                var questions: [ListeningQuestion] = []
                if drilling {
                    let ids = correctionIDs.isEmpty ? try await services.progress.recentMistakes(for: .listening) : correctionIDs
                    if !ids.isEmpty {
                        let available = try await services.content.listeningQuestions(level:nil,ids:ids)
                        let byID = Dictionary(uniqueKeysWithValues:available.map { ($0.itemID,$0) })
                        questions = try ids.map { id in
                            guard let q = byID[id] else { throw GrammarError.changedContent }
                            return q
                        }
                    }
                } else if let lessonID = lessonID {
                    let ids = try await services.content.listeningLessonIDs(lesson:lessonID)
                    let rows = try await services.content.listeningQuestions(level:level,ids:ids)
                    let byID = Dictionary(uniqueKeysWithValues:rows.map { ($0.itemID,$0) })
                    guard ids.count == rows.count else { throw GrammarError.changedContent }
                    questions = try ids.map { id in
                        guard let question = byID[id] else { throw GrammarError.changedContent }
                        return question
                    }
                } else if let level = level {
                    let ids = try await services.content.listeningBatchIDs(level:level,batch:batch)
                    questions = try await services.content.listeningQuestions(level:level,ids:ids)
                } else {
                    // Content and progress are separate DBs. Resolve bounded due pages
                    // before snapshot creation; retired IDs must not starve later items.
                    while true {
                        try Task.checkCancellation()
                        let ids = try await services.progress.listeningDue(now:Date()).1
                        if ids.isEmpty { break }
                        questions = try await services.content.listeningQuestions(level:nil,ids:ids)
                        let available = Set(questions.map(\.itemID))
                        let missing = ids.filter { !available.contains($0) }
                        if !missing.isEmpty {
                            try await services.progress.deferUnavailableListening(ids:missing,contentVersion:services.metadata.contentVersion)
                        }
                        if !questions.isEmpty || missing.isEmpty { break }
                        await Task.yield()
                    }
                }
                if questions.isEmpty { session = nil; empty = true; return }
                session = try await services.progress.beginListening(scope:scope,questions:questions,version:services.metadata.contentVersion,review:level == nil && !drilling)
            }
            draftSequence = max(draftSequence,session?.draftSequence ?? 0)
            input = session?.answer ?? session?.draft ?? ""
        } catch { self.error = LearningErrorMessage.message(for: error) }
    }
    private func saveDraft(_ value: String) {
        guard let s = session, s.current?.task == .dictation, s.result == nil, value.count <= 500 else { return }
        draftSequence += 1
        let sequence = draftSequence
        Task {
            do { try await services.progress.saveListeningDraft(s,text:value,sequence:sequence) }
            catch { self.error = LearningErrorMessage.message(for:error) }
        }
    }
    private func change(_ action: ListeningAction, expectedRevision: Int? = nil) async {
        guard !busy, error == nil, let s = session,
              expectedRevision == nil || expectedRevision == s.revision else { return }
        busy = true
        defer { busy = false }
        do {
            session = try await services.progress.updateListening(s,action:action,now:Date())
            if case .next = action { playback = nil; audio.stop(); input = ""; focused = false }
        } catch { self.error = LearningErrorMessage.message(for: error) }
    }
}

/// Only the ordinal and task are shown here. Opening a correction still
/// requires a fresh successful playback before any choice is constructed.
@MainActor
struct ListeningErrorsView: View {
    let services: AppContainer
    @State private var questions: [ListeningQuestion] = []
    @State private var selected: Set<ContentID> = []
    @State private var resumed = false
    @State private var loading = true
    @State private var message: String?

    var body: some View {
        StudyColumn {
            Text("最近の間違い（最大20問）")
            if resumed {
                NavigationLink {
                    ListeningStudyView(services:services,level:nil,resumeScope:ListeningSession.mistakesScope)
                } label: { Text("聞き取りの自主練習を再開") }.buttonStyle(StudyActionStyle())
            } else if loading {
                ProgressView("記録を確認中")
            } else if questions.isEmpty && message == nil {
                Text("今は間違えた問題がありません。").font(.headline)
            } else if !questions.isEmpty {
                Button(selected.count == questions.count ? "選択を解除" : "すべて選ぶ") {
                    if selected.count == questions.count { selected.removeAll() }
                    else { selected = Set(questions.map(\.itemID)) }
                }.frame(minHeight:44)
                StudySection {
                    ForEach(Array(questions.enumerated()),id:\.element.id) { index,q in
                        PracticeCheck(title:"\(index+1) · \(q.level.japaneseName) · " + (q.task == .dictation ? "書き取り" : "選択問題"),
                                      selected:selected.contains(q.itemID)) {
                            if !selected.insert(q.itemID).inserted { selected.remove(q.itemID) }
                        }
                    }
                }
            }
            Text("最後の初回解答で間違えた問題を表示します。再確認や自主練習で復習日は変わりません。")
                .font(.footnote).foregroundStyle(.secondary)
            if let message { Text(message); Button("読み直す") { Task { await load() } } }
        }
        .safeAreaInset(edge:.bottom) {
            if !resumed && !questions.isEmpty {
                NavigationLink {
                    ListeningStudyView(services:services,level:nil,resumeScope:ListeningSession.mistakesScope,
                        correctionIDs:questions.map(\.itemID).filter { selected.contains($0) })
                } label: { Text("選んだ\(selected.count)問を練習") }
                .buttonStyle(StudyActionStyle()).disabled(selected.isEmpty || loading)
                .padding(16).background(Color(uiColor:.systemBackground))
            }
        }
        .navigationTitle("聞き取りの間違い").navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }
    private func load() async {
        loading = true
        defer { loading = false }
        do {
            let list = try await services.progress.recentMistakes(for:.listening)
            let active = try await services.progress.activeListening(scope:ListeningSession.mistakesScope)
            let rows = list.isEmpty ? [] : try await services.content.listeningQuestions(level:nil,ids:list)
            let byID = Dictionary(uniqueKeysWithValues:rows.map { ($0.itemID,$0) })
            questions = list.compactMap { byID[$0] }
            selected.formIntersection(byID.keys)
            resumed = active != nil
            message = nil
        } catch { self.message = LearningErrorMessage.message(for:error) }
    }
}
