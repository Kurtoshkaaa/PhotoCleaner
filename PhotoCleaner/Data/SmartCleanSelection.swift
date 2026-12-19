import Foundation

/// Assign each asset to at most one suggestion. A survivor of a comparison
/// stays reserved even if another category (such as screenshots) matches it.
nonisolated struct SmartCleanSelection {

    /*
     MARK: - Properties
     */

    let keeping: Set<String>
    let marked: Set<String>
    let favorites: Set<String>
    let protectFavorites: Bool
    private var reserved = Set<String>()

    /*
     MARK: - Init
     */

    init(keeping: Set<String>, marked: Set<String>, favorites: Set<String>, protectFavorites: Bool) {
        self.keeping = keeping
        self.marked = marked
        self.favorites = favorites
        self.protectFavorites = protectFavorites
    }

    /*
     MARK: - Actions
     */

    mutating func extraCopies(in group: [String]) -> [String] {
        let available = group.filter { !marked.contains($0) }
        let survivor = available.first(where: keeping.contains)
            ?? available.first(where: favorites.contains)
            ?? available.first
        if let survivor {
            reserved.insert(survivor)
        }
        return collect(group)
    }

    mutating func collect(_ identifiers: [String]) -> [String] {
        identifiers.filter { identifier in
            guard
                !keeping.contains(identifier),
                !marked.contains(identifier),
                !protectFavorites || !favorites.contains(identifier)
            else { return false }

            return reserved.insert(identifier).inserted
        }
    }
}
