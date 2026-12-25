import Foundation
import Observation

nonisolated struct SavedRule: Identifiable, Codable {

    /*
     MARK: - Properties
     */

    var id = UUID()
    var name = ""
    var query = MediaQuery()
    var isPinned = false
}

@MainActor
@Observable
final class RuleBook {

    /*
     MARK: - Properties
     */

    static let shared = RuleBook()
    private static let key = "cleaner.savedRules"
    private(set) var rules: [SavedRule] = []

    /*
     MARK: - Init
     */

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key) {
            rules = (try? JSONDecoder().decode([SavedRule].self, from: data)) ?? []
        }
    }

    /*
     MARK: - Actions
     */

    func save(_ rule: SavedRule) {
        var value = rule
        value.name = rule.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard
            !value.name.isEmpty
        else { return }

        if let index = rules.firstIndex(where: { $0.id == rule.id }) {
            rules[index] = value
        } else {
            rules.insert(value, at: 0)
        }
        persist()
    }

    func remove(_ rule: SavedRule) {
        rules.removeAll { $0.id == rule.id }
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(rules) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
}
