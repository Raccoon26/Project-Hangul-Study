import SwiftUI

@MainActor
struct VocabularyStudySetsView: View {
    let services: AppContainer
    var level: LearningLevel = .intro
    @EnvironmentObject private var app: AppModel
    @AppStorage(StudyDisplay.newSet) private var requested = VocabularySetCatalog.chapterSize
    private var capacity: Int { VocabularySetCatalog.size(requested) }
    @State private var sets: [VocabularyStudySet] = []
    @State private var total = 0
    @State private var resumeSet: VocabularyStudySet?
    @State private var hasMore = false
    @State private var busy = false
    @State private var errorMessage: String?
    @State private var selection: VocabularyStudySet?
    private var chapters: [StudyChapter] {
        var result: [StudyChapter] = []
        var used = 0, allocated = 0
        for set in sets {
            let count = set.vocabularyIDs.count
            let fill = VocabularySetCatalog.nextFill(used,adding:count,capacity:capacity)
            if result.isEmpty || fill == count {
                result.append(StudyChapter(id:result.count+1,offset:allocated))
            }
            result[result.count - 1].sets.append(set)
            used = fill
            allocated += count
        }
        return result
    }

    private struct StudyChapter: Identifiable {
        let id: Int
        let offset: Int
        var sets: [VocabularyStudySet] = []
        var completed: Int {
            sets.filter { $0.completedCount > 0 }.reduce(0) { $0 + $1.vocabularyIDs.count }
        }
    }

    var body: some View {
        List {
            Section {
                Text("\(total)語").font(.title2).monospacedDigit()
                if sets.isEmpty && total > 0 {
                    Text("第1章").font(.headline)
                    StudyProgress(completed: 0, total: min(total, capacity))
                }
                Text("1章は最大\(capacity)語。新しいセットは最大\(min(capacity,VocabularySetCatalog.partSize))語です。まだ覚えていない単語だけを次の周で繰り返します。")
                    .foregroundStyle(.secondary)
                Text("完了したセットはいつでも学び直せます。").font(.footnote).foregroundStyle(.secondary)
            }
            if let resume = resumeSet {
                Section {
                    Button { selection = resume } label: {
                        Label("続きから · \(resume.title)", systemImage: "arrow.right.circle")
                            .frame(minHeight: 44)
                    }.disabled(busy)
                }
            }
            ForEach(chapters) { chapter in
                Section {
                    let assigned = chapter.sets.reduce(0) { $0 + $1.vocabularyIDs.count }
                        let size = chapter.id < chapters.count ? assigned : max(assigned,min(capacity,total-chapter.offset))
                    LabeledContent("確認済み", value: "\(chapter.completed) / \(size)語")
                    StudyProgress(completed: chapter.completed, total: size)
                    ForEach(chapter.sets) { set in
                        Button { selection = set } label: {
                            HStack(spacing: 16) {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("第\(set.number)セット").foregroundStyle(.primary)
                                    Text("\(set.vocabularyIDs.count)語 · " + (set.hasActiveSession ? "続きから" : set.completedCount > 0 ? "完了・もう一度見る" : "始める"))
                                        .font(.subheadline).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: set.completedCount > 0 ? "checkmark" : "chevron.right").accessibilityHidden(true)
                            }.padding(.vertical, 8).frame(minHeight: 44)
                        }.disabled(busy)
                    }
                } header: {
                    Text("第\(chapter.id)章").font(.headline).foregroundStyle(StudyTheme.ink)
                }
            }
            Section {
                if hasMore {
                    Button("次のセットをさらに表示") { Task { await load(more: true) } }.frame(minHeight: 44).disabled(busy)
                }
                Button { Task { await create() } } label: {
                    Label("次のセットを始める", systemImage: "plus").frame(minHeight: 44)
                }.disabled(busy || total == 0 || hasMore || sets.reduce(0) { $0 + $1.vocabularyIDs.count } >= total)
            }
            if busy { ProgressView("読み込み中") }
            if let error = errorMessage {
                Section { Text(error).foregroundStyle(.secondary)
                    Button("読み直す") { Task { await load() } }.disabled(busy)
                }
            }
        }.navigationTitle(level.japaneseName + "単語")
            .task { await load() }
            .fullScreenCover(item: $selection, onDismiss: {
                Task { await load(); await app.refreshSummary() }
            }) { set in VocabularyStudySessionView(services: services, set: set) }
    }
    private func load(more: Bool = false) async {
        guard !busy else { return }
        busy = true; errorMessage = nil
        defer { busy = false }
        do {
            total = try await services.content.vocabularyCount(level: level)
            resumeSet = try await services.progress.resumableVocabularySet(level: level)
            let page = try await services.progress.vocabularySets(level: level, after: more ? sets.last?.number ?? 0 : 0, limit: 50)
            if more { sets.append(contentsOf: page) } else { sets = page }
            hasMore = page.count == 50
        } catch { errorMessage = LearningErrorMessage.message(for: error) }
    }
    private func create() async {
        guard !busy else { return }
        busy = true; errorMessage = nil
        defer { busy = false }
        do { selection = try await VocabularySetCatalog(content: services.content, progress: services.progress).createChapterPart(level:level,chapter:capacity) }
        catch { errorMessage = LearningErrorMessage.message(for: error) }
    }
}
