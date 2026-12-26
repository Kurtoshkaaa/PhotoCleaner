import Foundation
import Photos

nonisolated struct ReviewSafety {

    /*
     MARK: - Properties
     */

    struct Request: Equatable {
        let revision: UUID
        let isSessionOnly: Bool
    }

    enum Reason: String, CaseIterable {
        case favorites = "Favorites"
        case documents = "Documents, bookings and codes"
        case copies = "No known copy would remain"
        case series = "Last shots in a series"
        case days = "Last photos from a day"
        case edits = "Edited photos and videos"
        case albums = "Saved in albums"

        var symbol: String {
            switch self {
            case .favorites: "heart.fill"
            case .documents: "doc.text.viewfinder"
            case .copies: "square.on.square"
            case .series: "square.stack.3d.up"
            case .days: "calendar"
            case .edits: "slider.horizontal.3"
            case .albums: "rectangle.stack"
            }
        }
    }

    let request: Request
    let ids: Set<String>
    let groups: [Reason: Set<String>]
    let originals: [String]
    let idsRemainingPreview: [String]
    let idsRemoving: [String]
    let countProtected: Int
    let albums: [MediaSection]
    let countRemaining: Int
    var idsImportant: Set<String> { groups.values.reduce(into: Set<String>()) { $0.formUnion($1) } }

    /*
     MARK: - Actions
     */

    @concurrent
    static func check(_ request: Request, ids: Set<String>, catalog: MediaCatalog, scan: ScanResult?,
                      kept: Set<String>, shouldProtect: Bool) async -> Self? {
        let calendar = Calendar.current
        var days = Set<Date>()
        var bursts = Set<String>()
        var groups: [Reason: Set<String>] = [:]
        for item in catalog.collections[.photos, default: []] where !item.isScreenshot && !ids.contains(item.id) {
            if Task.isCancelled { return nil }
            if let date = item.asset.creationDate { days.insert(calendar.startOfDay(for: date)) }
            if let burst = item.asset.burstIdentifier { bursts.insert(burst) }
        }
        for id in ids {
            if Task.isCancelled { return nil }
            guard
                let item = catalog.byID[id]
            else { return nil }

            if item.isFavorite { groups[.favorites, default: []].insert(id) }
            if catalog.idsImportant.contains(id) { groups[.documents, default: []].insert(id) }
            if
                !item.isVideo,
                !item.isScreenshot,
                let date = item.asset.creationDate,
                !days.contains(calendar.startOfDay(for: date))
            {
                groups[.days, default: []].insert(id)
            }
            if
                let burst = item.asset.burstIdentifier,
                !bursts.contains(burst)
            {
                groups[.series, default: []].insert(id)
            }
            let isEdited = autoreleasepool {
                PHAssetResource.assetResources(for: item.asset).contains { $0.type == .adjustmentData }
            }
            if isEdited { groups[.edits, default: []].insert(id) }
        }
        var affected = [MediaSection]()
        var retained = Set<String>()
        var protected = catalog.idsProtected
        if shouldProtect { protected.formUnion(catalog.collections[.favorites, default: []].map(\.id)) }
        protected.subtract(ids)
        for album in catalog.albums {
            if Task.isCancelled { return nil }
            let removed = album.items.filter { ids.contains($0.id) }
            if !removed.isEmpty {
                groups[.albums, default: []].formUnion(removed.map(\.id))
                affected.append(MediaSection(id: album.id, title: album.title, items: removed))
            }
        }

        // Evaluate the exact subset the user is about to delete.
        for (kind, reason) in [(CollectionKind.duplicates, Reason.copies), (.similar, .series)] {
            for group in catalog.groups[kind, default: []] {
                if Task.isCancelled { return nil }
                if group.items.contains(where: { ids.contains($0.id) }) {
                    retained.formUnion(group.items.lazy.map(\.id).filter { !ids.contains($0) })
                }
                if group.items.allSatisfy({ ids.contains($0.id) }) {
                    groups[reason, default: []].formUnion(group.items.map(\.id))
                }
            }
        }
        groups[.copies, default: []].formUnion(ids.intersection(scan?.idsLastCopies ?? []))
        groups[.series, default: []].formUnion(ids.intersection(scan?.idsLastSeries ?? []))
        let originals = retained.sorted { first, second in
            if kept.contains(first) != kept.contains(second) { return kept.contains(first) }
            return catalog.positions[first, default: 0] < catalog.positions[second, default: 0]
        }
        let sample = catalog.months.lazy.flatMap(\.items).lazy.map(\.id).filter { !ids.contains($0) }.prefix(10)
        let removing = ids.sorted { catalog.positions[$0, default: 0] < catalog.positions[$1, default: 0] }
        return Self(request: request, ids: ids, groups: groups.filter { !$0.value.isEmpty },
                    originals: originals, idsRemainingPreview: originals.isEmpty ? Array(sample) : [], idsRemoving: removing,
                    countProtected: protected.count, albums: affected,
                    countRemaining: catalog.byID.count - ids.count)
    }
}
