import Foundation
import Photos

// Only identifiers, modification dates and controls survive a restart. A draft
// can reopen the editor. It cannot authorize an export or remove an original.
nonisolated struct CompressionDraft: Codable, Equatable {

    /*
     MARK: - Properties
     */

    struct Record: Codable, Equatable {
        let id: String
        let version: Date?
    }

    enum Kind: String, Codable, CaseIterable {
        case batch, editor

        fileprivate var key: String { "compression.draft.\(rawValue)" }
    }

    let kind: Kind
    let recipe: CompressionRecipe
    let records: [Record]

    /*
     MARK: - Actions
     */

    static func load(_ kind: Kind) -> Self? {
        guard
            let data = UserDefaults.standard.data(forKey: kind.key),
            let draft = try? JSONDecoder().decode(Self.self, from: data),
            draft.kind == kind,
            CompressionRecipe.allowedMegabytes.contains(draft.recipe.megabytes),
            (0.25...0.95).contains(draft.recipe.qualityCustom)
        else { return nil }

        return draft
    }

    static func discard(_ kind: Kind) {
        UserDefaults.standard.removeObject(forKey: kind.key)
    }

    static func save(_ kind: Kind, items: [PhotoItem], recipe: CompressionRecipe) {
        guard
            !items.isEmpty
        else { discard(kind); return }

        let draft = Self(kind: kind, recipe: recipe, records: items.map { Record(id: $0.id, version: $0.asset.modificationDate) })
        if let data = try? JSONEncoder().encode(draft) {
            UserDefaults.standard.set(data, forKey: kind.key)
        }
    }

    @concurrent
    func validate(_ items: [String: PhotoItem], excluding marked: Set<String>) async -> [PhotoItem] {
        var result: [PhotoItem] = []
        for record in records {
            if Task.isCancelled { return [] }
            guard
                !marked.contains(record.id),
                let item = items[record.id],
                item.asset.modificationDate == record.version,
                CompressionEligibility.allows(item.asset)
            else { continue }

            result.append(item)
        }
        return result
    }
}
