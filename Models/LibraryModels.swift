import Foundation

enum LookupKind: String, Codable, CaseIterable, Sendable { case vocabulary, grammar
    var title: String { self == .vocabulary ? "単語" : "文法" }
}
struct LookupReference: Hashable, Codable, Identifiable, Sendable {
    let contentID: ContentID
    let kind: LookupKind
    var id: String { kind.rawValue + ":" + contentID.rawValue }
}
struct LookupEntry: Identifiable, Sendable {
    let reference: LookupReference
    let title: String
    let meaning: String
    let subtitle: String
    let level: LearningLevel
    var id: String { reference.id }
}
enum SavedList: String, CaseIterable, Sendable { case favorites, difficult, recent
    var title: String { switch self { case .favorites: return "保存した項目"; case .difficult: return "苦手な項目"; case .recent: return "最近見た項目" } }
}
struct DetailConjugation: Identifiable, Sendable {
    let form: ConjugationForm
    let result: ConjugationResult
    var id: String { form.rawValue }
}
struct VocabularyDetail: Sendable {
    let card: VocabularyCard
    let pronunciation: String?
    let conjugations: [DetailConjugation]
    let irregular: Bool
    let examples: [Example]
    var hasProductionPractice: Bool = false
}
struct LookupPractice: Identifiable, Sendable {
    let id: UUID
    let kind: LookupKind
}

/// Retain tap order across pages. An empty selection never implies "all".
struct PracticeSelection {
    private(set) var ids: [ContentID] = []
    init(_ values:[ContentID] = []) {
        for value in values where !ids.contains(value) && ids.count < 20 { ids.append(value) }
    }
    func canToggle(_ id:ContentID) -> Bool { ids.contains(id) || ids.count < 20 }
    mutating func toggle(_ id:ContentID) {
        if let index = ids.firstIndex(of:id) { ids.remove(at:index) }
        else if canToggle(id) { ids.append(id) }
    }
}

enum DictionaryFilter: String, CaseIterable, Identifiable {
    case all = "すべて", words = "単語", grammar = "文法", examples = "例文"
    var id: String { rawValue }
    var kind: String {
        switch self {
        case .words: return "vocabulary"
        case .grammar: return "grammar"
        default: return ""
        }
    }
}

/// Local history stores only explicit searches and example IDs, never question text or drafts.
struct SearchLibrary: Codable, Equatable {
    var searches: [String] = []
    var examples: [String] = []
    mutating func remember(_ query: String) {
        let key = query.precomposedStringWithCanonicalMapping.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !key.isEmpty, key.count <= 100, !key.contains("\0") else { return }
        searches.removeAll { $0.lowercased() == key.lowercased() }
        searches.insert(key,at:0)
        searches = Array(searches.prefix(10))
    }
    mutating func toggle(_ id: String) {
        if examples.contains(id) { examples.removeAll { $0 == id } }
        else { examples.insert(id,at:0) }
    }
}

extension SearchLibrary {
    static func read(_ data: Data) -> SearchLibrary {
        (try? JSONDecoder().decode(Self.self,from:data)) ?? Self()
    }
}
