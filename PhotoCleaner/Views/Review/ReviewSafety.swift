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
    var idsImportant: Set<String> { groups.values.reduce(into: Set<String>()) { $0.formUnion($1) } }

    /*
     MARK: - Actions
     */

    @concurrent
    static func check(_ request: Request, ids: Set<String>, catalog: MediaCatalog, scan: ScanResult?) async -> Self? {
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
        for album in catalog.albums {
            if Task.isCancelled { return nil }
            for item in album.items where ids.contains(item.id) {
                groups[.albums, default: []].insert(item.id)
            }
        }

        // Evaluate the exact subset the user is about to delete.
        for (kind, reason) in [(CollectionKind.duplicates, Reason.copies), (.similar, .series)] {
            for group in catalog.groups[kind, default: []] {
                if Task.isCancelled { return nil }
                if group.items.allSatisfy({ ids.contains($0.id) }) {
                    groups[reason, default: []].formUnion(group.items.map(\.id))
                }
            }
        }
        groups[.copies, default: []].formUnion(ids.intersection(scan?.idsLastCopies ?? []))
        groups[.series, default: []].formUnion(ids.intersection(scan?.idsLastSeries ?? []))
        return Self(request: request, ids: ids, groups: groups.filter { !$0.value.isEmpty })
    }
}
