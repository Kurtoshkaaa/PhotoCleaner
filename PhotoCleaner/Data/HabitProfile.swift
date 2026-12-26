import Foundation

nonisolated struct HabitProfile: Identifiable {

    /*
     MARK: - Properties
     */

    static let key = "rememberCleanupCategories"
    static let totalsKey = "removedCategoryTotals"
    static let categories: [CollectionKind] = [.screenshots, .pets, .food, .cars, .outdoors, .memes, .recordings, .shortVideos, .chat, .social]

    let kind: CollectionKind
    let kept: Int
    let marked: Int
    var id: CollectionKind { kind }
    var total: Int { kept + marked }
    var shouldProtect: Bool { kept > marked }
    var fraction: Double { Double(max(kept, marked)) / Double(max(1, total)) }
    var isConsistent: Bool { total >= 5 && fraction >= 0.8 }

    /*
     MARK: - Actions
     */

    @concurrent
    static func getSuggestions(_ catalog: MediaCatalog, session: SwipeSession, includePrevious: Bool) async -> [Self] {
        let totals = includePrevious ? UserDefaults.standard.dictionary(forKey: totalsKey) as? [String: Int] : nil
        return categories.compactMap { kind in
            let photos = catalog.collections[kind, default: []]
            let ids = Set(photos.map(\.id))
            let kept = session.idsKept.intersection(ids).count
            let marked = session.idsMarked.intersection(ids).count + (totals?[kind.rawValue] ?? 0)
            let insight = Self(kind: kind, kept: kept, marked: marked)
            return insight.isConsistent ? insight : nil
        }
        .sorted { $0.total > $1.total }
    }

    @concurrent
    static func rememberRemoved(_ ids: Set<String>, catalog: MediaCatalog) async {
        var changes: [String: Int] = [:]
        for kind in categories {
            let count = catalog.collections[kind, default: []].count { ids.contains($0.id) }
            if count > 0 { changes[kind.rawValue] = count }
        }
        await add(changes)
    }

    @MainActor
    private static func add(_ changes: [String: Int]) {
        let defaults = UserDefaults.standard
        guard
            defaults.bool(forKey: key)
        else { return }

        var totals = defaults.dictionary(forKey: totalsKey) as? [String: Int] ?? [:]
        totals.merge(changes, uniquingKeysWith: +)
        defaults.set(totals, forKey: totalsKey)
    }
}
