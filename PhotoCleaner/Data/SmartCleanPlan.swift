import Foundation

nonisolated enum DuplicateSelection {

    /*
     MARK: - Helpers
     */

    static func extraCopies(
        in groups: [MediaSection], keeping: Set<String>, marked: Set<String>, protectFavorites: Bool
    ) -> [PhotoItem] {
        let favorites = Set(groups.lazy.flatMap(\.items).filter(\.isFavorite).map(\.id))
        var selection = SmartCleanSelection(
            keeping: keeping, marked: marked, favorites: favorites, protectFavorites: protectFavorites
        )
        return groups.flatMap { group in
            let copies = Set(selection.extraCopies(in: group.items.map(\.id)))
            return group.items.filter { copies.contains($0.id) }
        }
    }
}

nonisolated struct SmartCleanPlan: Identifiable {

    /*
     MARK: - Properties
     */

    struct Suggestion: Identifiable {
        let kind: CollectionKind
        let items: [PhotoItem]
        let volume: MediaVolume

        var id: CollectionKind { kind }
    }

    let id = UUID()
    let suggestions: [Suggestion]
    let volume: MediaVolume
    let count: Int
    let idsSuggested: Set<String>

    /*
     MARK: - Init
     */

    init(suggestions: [Suggestion] = []) {
        self.suggestions = suggestions
        idsSuggested = Set(suggestions.first(where: { $0.kind == .duplicates })?.items.map(\.id) ?? [])
        count = suggestions.reduce(0) { $0 + $1.items.count }
        volume = MediaVolume(suggestions.flatMap(\.items))
    }

    /*
     MARK: - Actions
     */

    @concurrent
    static func prepare(
        catalog: MediaCatalog, keeping: Set<String>, marked: Set<String>, protectFavorites: Bool
    ) async -> Self {
        var selection = SmartCleanSelection(
            keeping: keeping.union(catalog.idsImportant).union(catalog.idsProtected), marked: marked,
            favorites: Set(catalog.collections[.favorites, default: []].map(\.id)),
            protectFavorites: protectFavorites
        )
        var suggestions: [Suggestion] = []
        for kind in [CollectionKind.duplicates, .similar, .screenshots, .large, .recordings, .blurry] {
            if Task.isCancelled { return Self() }
            let identifiers: [String]
            if kind.isGrouped {
                identifiers = catalog.groups[kind, default: []].flatMap {
                    selection.extraCopies(in: $0.items.map(\.id))
                }
            } else {
                identifiers = selection.collect(catalog.collections[kind, default: []].map(\.id))
            }
            let items = identifiers.compactMap { catalog.byID[$0] }
            if !items.isEmpty {
                suggestions.append(Suggestion(kind: kind, items: items, volume: MediaVolume(items)))
            }
        }
        return Self(suggestions: suggestions.sorted { first, second in
            if first.kind == .duplicates { return second.kind != .duplicates }
            if second.kind == .duplicates { return false }
            return first.volume.bytes > second.volume.bytes
        })
    }
}
