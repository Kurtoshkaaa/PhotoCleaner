import Foundation

nonisolated struct CleanupRoute {

    /*
     MARK: - Properties
     */

    let identifiers: [String]
    private let cumulative: [Int64]
    private let indexUnknownFirst: Int?

    /*
     MARK: - Helpers
     */

    @concurrent
    static func prepare(plan: SmartCleanPlan, catalog: MediaCatalog, session: SwipeSession, shouldProtect: Bool) async -> Self {
        let suggestions = plan.suggestions.flatMap(\.items)
        var reserved = catalog.idsImportant.union(catalog.idsProtected).union(session.later.keys)
        for kind in [CollectionKind.duplicates, .similar] {
            for group in catalog.groups[kind, default: []] {
                reserved.formUnion(group.items.map(\.id))
            }
        }
        reserved.formUnion(suggestions.map(\.id))
        let additional = catalog.byID.values.filter {
            !reserved.contains($0.id) && !session.isReviewed($0.id) && !(shouldProtect && $0.isFavorite)
        }.sorted {
            let first = $0.bytes ?? 0
            let second = $1.bytes ?? 0
            return first == second ? $0.id < $1.id : first > second
        }
        var identifiers: [String] = []
        var cumulative: [Int64] = []
        var indexUnknownFirst: Int?
        for item in suggestions + additional {
            if Task.isCancelled { break }
            if
                item.bytes == nil,
                indexUnknownFirst == nil
            {
                indexUnknownFirst = identifiers.count
            }
            identifiers.append(item.id)
            cumulative.append((cumulative.last ?? 0) + (item.bytes ?? 0))
        }
        return Self(identifiers: identifiers, cumulative: cumulative, indexUnknownFirst: indexUnknownFirst)
    }

    func getVolumeTitle(for count: Int) -> String {
        guard
            cumulative.indices.contains(count - 1)
        else { return Int64(0).fileSizeTitle }

        let bytes = cumulative[count - 1]
        guard
            let indexUnknownFirst,
            indexUnknownFirst < count
        else { return bytes.fileSizeTitle }

        return bytes > 0 ? "\(bytes.fileSizeTitle)+" : String(localized: "Size unavailable")
    }

    func countNeeded(for bytes: Int64) -> Int {
        if bytes <= 0 { return 0 }
        var lower = 0
        var upper = cumulative.count
        while lower < upper {
            let index = (upper + lower) / 2
            if cumulative[index] < bytes {
                lower = index + 1
            } else {
                upper = index
            }
        }
        return min(cumulative.count, lower + 1)
    }
}
