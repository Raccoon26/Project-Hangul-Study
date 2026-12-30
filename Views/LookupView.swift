import SwiftUI

@MainActor
struct LookupView: View {
    @EnvironmentObject private var app: AppModel
    @StateObject private var model = LookupViewModel()
    @AppStorage("dictionary.local.v1") private var library = Data()
    private var history: SearchLibrary { SearchLibrary.read(library) }
    private func remember() {
        var next = history
        next.remember(model.term)
        if let data = try? JSONEncoder().encode(next) { library = data }
    }
    @FocusState private var searchFocused: Bool
    @Environment(\.dynamicTypeSize) private var textSize
    private var categoryButtons: some View {
        ForEach(DictionaryFilter.allCases) { type in
            Button {
                searchFocused = false
                model.filter = type
            } label: {
                StudyLabel(text:type.rawValue,style:.headline)
                    .fixedSize(horizontal:false,vertical:true)
                    .frame(maxWidth:.infinity,minHeight:44,alignment:.center)
                    .contentShape(Rectangle())
                    .overlay(alignment:.bottom) {
                        if model.filter == type { Rectangle().fill(StudyTheme.primary).frame(height:3) }
                    }
            }.buttonStyle(.plain)
                .accessibilityLabel(type.rawValue)
                .accessibilityAddTraits(type == model.filter ? .isSelected : [])
        }
    }
    private var searchText: Binding<String> {
        Binding(get:{ model.term },set:{ value in
            // A multiline field wraps large text, but Return still submits the
            // search just as the former single-line search bar did.
            if value.rangeOfCharacter(from:.newlines) != nil {
                model.term = value.components(separatedBy:.newlines).joined(separator:" ")
                    .trimmingCharacters(in:.whitespacesAndNewlines)
                searchFocused = false; remember()
            } else { model.term = value }
        })
    }
    var body: some View {
        Group {
            if let services = app.container {
                results(services)
                    .scrollDismissesKeyboard(.interactively)
                    .task(id:model.filter.rawValue + ":" + model.term) { await model.search(services:services) }
            }
        }.navigationTitle("検索").navigationBarTitleDisplayMode(.inline)
    }
    private func results(_ services: AppContainer) -> some View {
        List {
            Section {
                // A growing field keeps search readable at every text size.
                // Search and cancellation still use the shared query model.
                TextField("検索",text:searchText,prompt:Text("検索").foregroundColor(.primary),axis:.vertical)
                    .textFieldStyle(.roundedBorder).font(.body).focused($searchFocused)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                    .onTapGesture { searchFocused = true }
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .submitLabel(.search).onSubmit { searchFocused = false; remember() }
                    .accessibilityIdentifier("dictionary-search")
                    .accessibilityLabel("韓国語・日本語で検索")
                if !model.term.isEmpty {
                    Button("検索語を消す") { model.term = "" }.tint(.primary)
                }
            }
            Section {
                if textSize >= .xxLarge {
                    LazyVGrid(columns:[GridItem(.adaptive(minimum:120),spacing:12)],spacing:8) { categoryButtons }
                } else {
                    HStack(spacing:12) { categoryButtons }
                }
            }
            if model.term.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
                if !history.searches.isEmpty {
                    Section {
                        StudyLabel(text:"最近の検索",style:.headline).accessibilityAddTraits(.isHeader)
                        ForEach(history.searches,id:\.self) { query in
                            Button { model.term = query; searchFocused = false } label: {
                                HStack(alignment:.firstTextBaseline,spacing:10) {
                                    Image(systemName:"clock").foregroundStyle(StudyTheme.dark).accessibilityHidden(true)
                                    StudyLabel(text:query)
                                }.frame(maxWidth:.infinity,minHeight:44,alignment:.leading)
                                .contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityLabel(query)
                        }
                        Button {
                            var copy = history
                            copy.searches = []
                            if let data = try? JSONEncoder().encode(copy) { library = data }
                        } label: {
                            StudyLabel(text:"検索履歴を消去").frame(maxWidth:.infinity,minHeight:44,alignment:.leading)
                        }.buttonStyle(.plain)
                    }
                }
                NavigationLink { SavedContentView(services:services) } label: { StudyLabel(text:"保存した項目・苦手な項目") }.learningRow()
                NavigationLink { ExampleBookmarks(services:services) } label: { StudyLabel(text:"保存した例文") }.learningRow()
                NavigationLink { SavedContentView(services:services,initial:.recent) } label: { StudyLabel(text:"最近見た項目") }.learningRow()
            } else {
                if model.busy { ProgressView("検索中") }
                if !model.busy && model.entries.isEmpty && model.examples.isEmpty && model.error == nil { Text("見つかりませんでした。基本形や短い言葉でも検索できます。").foregroundStyle(Color.primary) }
                ForEach(LookupKind.allCases,id:\.self) { kind in
                    let rows = model.entries.filter { $0.reference.kind == kind }
                    if !rows.isEmpty {
                        Section(kind.title) {
                            ForEach(rows) { entry in
                                NavigationLink { LookupDetailView(services:services,reference:entry.reference).onAppear { remember() } } label: {
                                    LookupRow(entry:entry)
                                }
                            }
                        }
                    }
                }
                if !model.examples.isEmpty {
                    Section("例文") {
                        ForEach(model.examples) { example in
                            NavigationLink { SentenceDetail(example:example).onAppear { remember() } } label: {
                                SentenceLabel(example:example)
                            }
                        }
                    }
                }
                if model.more { Button("さらに表示") { Task { await model.next(services:services) } }.tint(.primary).disabled(model.busy).frame(minHeight:44) }
            }
            if let error = model.error { Text(error); Button("もう一度検索") { Task { await model.search(services:services) } }.tint(.primary) }
        }
    }
}
@MainActor
struct LookupRow: View {
    let entry: LookupEntry
    var body: some View {
        VStack(alignment:.leading,spacing:8) {
            Text(entry.title).font(.title2)
            Text(entry.meaning).foregroundStyle(Color.primary)
            Text(entry.subtitle + " · " + entry.level.japaneseName).font(.caption).foregroundStyle(Color.primary)
        }.padding(.vertical,8)
    }
}
@MainActor
struct SavedContentView: View {
    let services: AppContainer
    @State private var list: SavedList
    @State private var kind: LookupKind
    @State private var mistakes: Bool
    @State private var rows: [LookupEntry] = []
    @State private var page = 0
    @State private var generation = UUID()
    @State private var more = false
    @State private var busy = false
    @State private var preparing = false
    @State private var missing: [LookupReference] = []
    @State private var selected = PracticeSelection()
    @State private var error: String?
    @State private var practice: LookupPractice?
    @State private var active: ReviewSession?

    init(services: AppContainer, initial: SavedList = .favorites, initialKind: LookupKind = .vocabulary, errorsOnly: Bool = false) {
        self.services = services
        _list = State(initialValue:initial)
        _kind = State(initialValue:initialKind)
        _mistakes = State(initialValue: errorsOnly)
    }
    private var filter: String { list.rawValue + kind.rawValue + String(mistakes) }

    var body: some View {
        StudyColumn {
            if mistakes {
                Text("最後に間違えた文法を新しい順に最大20項目表示します。正答した文法は次回の一覧から外れます。")
                    .font(.subheadline)
            } else {
                HStack {
                    Picker("一覧",selection:$list) {
                        ForEach(SavedList.allCases,id:\.self) { Text($0.title).tag($0) }
                    }.tint(StudyTheme.dark).frame(minHeight:44)
                    Spacer()
                    Picker("教材",selection:$kind) {
                        ForEach(LookupKind.allCases,id:\.self) { Text($0.title).tag($0) }
                    }.tint(StudyTheme.dark).frame(minHeight:44)
                }.disabled(preparing)
                if list == .difficult {
                    Text("過去30日以内に繰り返し難しかった復習項目です。最近の正誤と復習段階に応じて変わります。").font(.footnote)
                }
            }

            if !mistakes && kind == .grammar {
                NavigationLink("間違えた文法だけを確認") {
                    SavedContentView(services:services,initial:.difficult,initialKind:.grammar,errorsOnly:true)
                }.learningRow()
            }
            if let active {
                Button("途中の自主練習を再開 · \(active.processedCount)/\(active.ids.count)") {
                    practice = LookupPractice(id: active.id,kind:kind)
                }.buttonStyle(StudyActionStyle()).disabled(busy || preparing)
                Text("今の自主練習を終えると、新しい項目を選べます。").font(.subheadline)
            } else if !rows.isEmpty {
                Button(selected.ids.isEmpty ? "先頭から選ぶ · 最大20項目" : "選択を解除") {
                    if selected.ids.isEmpty { selected = PracticeSelection(Array(rows.prefix(20).map(\.reference.contentID))) }
                    else { selected = PracticeSelection() }
                }.frame(minHeight:44)
            }

            if rows.isEmpty && !busy && error == nil {
                Text(mistakes ? "今は文法の間違いがありません。" : "まだ項目がありません。").font(.headline)
            }
            if !rows.isEmpty {
                StudySection {
                    ForEach(rows) { entry in
                        let key = entry.reference.contentID
                        HStack(alignment:.top, spacing:10) {
                            if active == nil {
                                PracticeCheck(title:entry.title,selected:selected.ids.contains(key),iconOnly:true) {
                                    selected.toggle(key)
                                }
                                .disabled(!selected.canToggle(key) || preparing)
                            }
                            NavigationLink { LookupDetailView(services:services,reference:entry.reference) } label: {
                                LookupRow(entry:entry).frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                        if entry.id != rows.last?.id { Divider() }
                    }
                }
            }
            ForEach(missing) { ref in
                Text("この教材は現在利用できません。")
                if list == .favorites && !mistakes {
                    Button("保存から外す") { Task { await remove(ref) } }
                        .disabled(preparing || busy).frame(minHeight:44)
                }
            }
            if busy { ProgressView() }
            if more { Button("さらに表示") { Task { await load(reset:false) } }.frame(minHeight:44).disabled(busy || preparing) }
            if let error { Text(error); Button("読み直す") { Task { await load(reset:true) } } }
        }
        .navigationTitle(mistakes ? "文法の間違い" : "学習管理")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge:.bottom) {
            if active == nil && !rows.isEmpty {
                VStack(spacing:8) {
                    Text("自主練習 · 復習予定は変更しません").font(.footnote)
                    Button("選んだ\(kind.title)を練習 · \(selected.ids.count) / 20") { Task { await start() } }
                        .buttonStyle(StudyActionStyle()).disabled(selected.ids.isEmpty || preparing || busy)
                }.padding(14).background(Color(uiColor:.systemBackground))
            }
        }
        .task(id:filter) { await load(reset:true) }
        .fullScreenCover(item:$practice,onDismiss:{ Task { await load(reset:true) } }) { p in
            if p.kind == .vocabulary { ReviewSessionView(services:services,practiceID:p.id) }
            else { GrammarReviewView(services:services,practiceID:p.id) }
        }
    }

    private func load(reset: Bool) async {
        if !reset && busy { return }
        let token = UUID(), requested = filter, mode = list, type = kind, errorsOnly = mistakes
        generation = token
        busy = true
        error = nil
        if reset { rows = []; missing = []; page = 0; more = false; selected = PracticeSelection(); active = nil }
        defer { if generation == token { busy = false } }
        do {
            let offset = page
            let refs: [LookupReference]
            if errorsOnly {
                refs = try await services.progress.recentMistakes(for:.grammar).map { LookupReference(contentID:$0,kind:.grammar) }
            } else {
                refs = try await services.progress.savedReferences(list:mode,kind:type,offset:offset,now:Date())
            }
            let previous = try await services.progress.activePractice(kind:type)
            var loaded: [LookupEntry] = []
            var unavailable: [LookupReference] = []
            for ref in refs {
                try Task.checkCancellation()
                if let entry = try await services.content.lookupEntry(ref) { loaded.append(entry) }
                else { unavailable.append(ref) }
            }
            try Task.checkCancellation()
            guard token == generation, requested == filter else { return }
            active = previous
            let seen = Set(rows.map(\.id))
            rows += loaded.filter { !seen.contains($0.id) }
            missing += unavailable
            page += refs.count
            more = !errorsOnly && refs.count == 30
        } catch is CancellationError {} catch {
            if generation == token { self.error = LearningErrorMessage.message(for:error) }
        }
    }

    private func remove(_ ref:LookupReference) async {
        guard !preparing else { return }
        preparing = true
        defer { preparing = false }
        do {
            try await services.progress.setFavorite(ref,enabled:false)
            await load(reset:true)
        } catch { self.error = LearningErrorMessage.message(for:error) }
    }

    private func start() async {
        guard !preparing, !busy, active == nil, !selected.ids.isEmpty else { return }
        let type = kind, ids = selected.ids
        preparing = true
        defer { preparing = false }
        do {
            for id in ids {
                if type == .vocabulary { _ = try await services.content.vocabularyCard(id:id) }
                else { _ = try await services.content.grammarCard(id:id) }
            }
            let snapshot = try await services.progress.beginLookupPractice(ids:ids,kind:type,now:Date())
            practice = LookupPractice(id:snapshot.id,kind:type)
        } catch { self.error = LearningErrorMessage.message(for:error) }
    }
}

struct PracticeCheck: View {
    let title: String
    let selected: Bool
    var iconOnly = false
    let toggle: () -> Void

    var body: some View {
        Button(action:toggle) {
            HStack(spacing:12) {
                Image(systemName:selected ? "checkmark.square.fill":"square")
                    .font(.title2).foregroundStyle(StudyTheme.primary).accessibilityHidden(true)
                if !iconOnly { Text(title).multilineTextAlignment(.leading).frame(maxWidth:.infinity,alignment:.leading) }
            }
            .frame(minWidth:44,minHeight:44).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(iconOnly ? "自主練習の選択" : title)
            .accessibilityValue(iconOnly ? title : "")
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

@MainActor
struct LookupPracticeResumeView: View {
    let services: AppContainer
    let id: UUID
    @State private var session: ReviewSession?
    @State private var error: String?
    var body: some View {
        Group {
            if let session = session {
                if session.skill == "grammar" { GrammarReviewView(services:services,practiceID:id) }
                else { ReviewSessionView(services:services,practiceID:id) }
            } else if let error = error { Text(error).padding(24) }
            else { ProgressView() }
        }.task {
            do { let s = try await services.progress.reviewSession(id); guard s.isPractice else { throw ReviewError.invalidState }; session = s }
            catch { self.error = LearningErrorMessage.message(for: error) }
        }
    }
}
