import SwiftUI

@MainActor
struct MaintenanceView: View {
    let services: AppContainer
    @State private var active: ReviewSession?
    @State private var entries: [LookupEntry] = []
    @State private var candidates: [ContentID] = []
    @State private var practice: LookupPractice?
    @State private var busy = false
    @State private var message: String?
    var body: some View {
        StudyColumn {
            StudySection("学習を続ける") {
                Text("これまで学んだことを、無理なく使い続けましょう。途中で閉じても、回答した分は残ります。")
                NavigationLink("予定された復習をする") { CurriculumReviewView(services:services) }
            }
            StudySection("使い方を確かめる") {
                NavigationLink("苦手な単語・文法") { SavedContentView(services:services,initial:.difficult) }
                NavigationLink("聞き取りの間違い") { ListeningErrorsView(services:services) }.learningRow()
                NavigationLink("お気に入りから選ぶ") { SavedContentView(services:services) }.learningRow()
                NavigationLink("活用・文を入力する") { ProductionCatalogView(services:services) }
                NavigationLink("聞いて理解する・書き取る") { ListeningCatalogView(services:services) }
            }
            StudySection("久しぶりの単語") {
                if let active {
                    Button("単語の自主練習を再開") {
                        practice = LookupPractice(id:active.id,kind:.vocabulary)
                    }.buttonStyle(StudyActionStyle())
                }
                else if candidates.isEmpty && !busy { Text("今は追加の練習候補がありません。予定された復習から続けられます。").foregroundStyle(.secondary) }
                else if !candidates.isEmpty { Button("\(candidates.count)語を短く確認") { Task { await start() } }.buttonStyle(StudyActionStyle()).disabled(busy) }
                Text("30日以上確認しておらず、復習予定も進行中の回読もない単語が対象です。練習によって既存の復習予定を前倒ししません。").font(.footnote).foregroundStyle(.secondary)
            }
            if !entries.isEmpty && active == nil {
                StudySection("練習候補") {
                    ForEach(entries) { entry in
                        NavigationLink { LookupDetailView(services:services,reference:entry.reference) } label: {
                            StudyNavigationLabel(title:entry.title)
                        }.buttonStyle(.plain)
                    }
                }
            }
            if busy { ProgressView() }
            if let message = message { Text(message); Button("読み直す") { Task { await load() } }.disabled(busy) }
        }.buttonStyle(.plain).navigationTitle("維持学習").task { await load() }
            .fullScreenCover(item:$practice,onDismiss:{ Task { await load() } }) { p in ReviewSessionView(services:services,practiceID:p.id) }
    }
    private func load() async {
        guard !busy else { return }; busy = true; defer { busy = false }
        do {
            let ids = try await services.progress.maintenanceWords(now:Date(),limit:10)
            self.active = try await services.progress.activePractice(kind:.vocabulary)
            var active: [ContentID] = []
            var cards: [LookupEntry] = []
            for id in ids {
                if let entry = try await services.content.lookupEntry(LookupReference(contentID:id,kind:.vocabulary)) {
                    active.append(id)
                    cards.append(entry)
                }
            }
            candidates = active; entries = cards; message = nil
        } catch { message = "練習候補を読み込めませんでした。記録は変更していません。" }
    }
    private func start() async {
        guard !busy, !candidates.isEmpty else { return }; busy = true; defer { busy = false }
        do {
            let session = try await services.progress.beginLookupPractice(ids:candidates,kind:.vocabulary,now:Date())
            practice = LookupPractice(id:session.id,kind:.vocabulary); message = nil
        } catch { message = "練習を開始できませんでした。もう一度お試しください。" }
    }
}
