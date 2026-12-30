import SwiftUI

@MainActor
final class LookupViewModel: ObservableObject {
    @Published var term = ""
    @Published private(set) var entries: [LookupEntry] = []
    @Published private(set) var busy = false
    @Published private(set) var more = false
    @Published private(set) var error: String?
    private var generation = UUID()
    private var loadedTerm = ""
    private var offset = 0
    @Published var filter = DictionaryFilter.all
    @Published private(set) var examples: [Example] = []
    private var loadedFilter = DictionaryFilter.all

    func search(services: AppContainer) async {
        await page(services, reset:true)
    }
    func next(services: AppContainer) async {
        guard !busy, more, loadedTerm == term, loadedFilter == filter else { return }
        await page(services, reset:false)
    }
    private func page(_ services: AppContainer, reset: Bool) async {
        let token = UUID(), requested = term, category = filter
        generation = token
        if reset {
            entries = []; examples = []; offset = 0; more = false
        }
        busy = true; error = nil
        defer { if token == generation { busy = false } }
        let text = requested.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        guard text.count <= 100, !text.contains("\0") else {
            error = "検索語は100文字以内で入力してください。"
            return
        }
        do {
            if reset { try await Task.sleep(nanoseconds:300_000_000) }
            let rows = try await services.content.dictionaryPage(text,filter:category,offset:offset)
            let samples = category == .examples || category == .all
                ? try await services.content.examples(matching:text,ids:[],offset:offset) : []
            try Task.checkCancellation()
            guard generation == token, requested == term, category == filter else { return }
            entries += rows
            examples += samples
            loadedTerm = requested; loadedFilter = category
            offset += 30; more = rows.count == 30 || samples.count == 30
        } catch is CancellationError {} catch {
            if generation == token { self.error = LearningErrorMessage.message(for:error) }
        }
    }
}
