import Foundation
import Photos
import CoreLocation

nonisolated struct MediaMoment: Identifiable {

    /*
     MARK: - Properties
     */

    let id: String
    let date: Date
    let items: [PhotoItem]
    let album: String?
    let volume: MediaVolume
    let hasLocation: Bool

    var title: String {
        album ?? date.formatted(.dateTime.weekday(.wide).day().month(.wide).year())
    }

    /*
     MARK: - Actions
     */

    @concurrent
    static func best(of month: Date, catalog: MediaCatalog, kept: Set<String>) async -> Self? {
        guard
            let interval = Calendar.current.dateInterval(of: .month, for: month)
        else { return nil }

        var photos: [PhotoItem] = []
        for identifier in kept {
            if Task.isCancelled { return nil }
            guard
                let item = catalog.byID[identifier],
                !item.isVideo,
                !item.isScreenshot,
                let date = item.asset.creationDate,
                date >= interval.start,
                date < interval.end
            else { continue }

            photos.append(item)
        }
        photos.sort { (catalog.positions[$0.id] ?? 0) < (catalog.positions[$1.id] ?? 0) }
        guard
            let first = photos.first
        else { return nil }

        let title = String(localized: "Best of the month") + " · " + month.formatted(.dateTime.month(.wide).year())
        return Self(id: first.id, date: month, items: photos, album: title,
                    volume: MediaVolume(photos), hasLocation: false)
    }

    @concurrent
    static func group(_ items: [PhotoItem], albums: [MediaSection]) async -> [Self] {
        var names: [String: String] = [:]
        for album in albums {
            for item in album.items { names[item.id] = album.title }
        }
        var results: [Self] = []
        var group: [PhotoItem] = []
        var location: CLLocation?
        var previous: Date?
        let calendar = Calendar.current
        func appendGroup() {
            guard
                group.count >= 2,
                let first = group.first,
                let date = first.asset.creationDate
            else { return }

            let album = names[first.id].flatMap { title in
                group.allSatisfy { names[$0.id] == title } ? title : nil
            }
            results.append(Self(id: first.id, date: date, items: group, album: album,
                                volume: MediaVolume(group), hasLocation: location != nil))
        }

        for item in items {
            if Task.isCancelled { return [] }
            guard
                !item.isVideo,
                !item.isScreenshot,
                let date = item.asset.creationDate
            else { continue }

            let point = item.asset.location
            let distance = point.flatMap { next in location.map { next.distance(from: $0) } } ?? 0
            if
                let previous,
                previous.timeIntervalSince(date) > 14_400 || !calendar.isDate(previous, inSameDayAs: date) || distance > 8_000
            {
                appendGroup()
                group.removeAll(keepingCapacity: true)
                location = nil
            }
            group.append(item)
            location = location ?? point
            previous = date
        }
        appendGroup()
        return results
    }

    @concurrent
    static func createAlbum(title: String, ids: Set<String>) async throws {
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: Array(ids), options: nil)
        guard
            assets.count == ids.count,
            !ids.isEmpty
        else { throw CompressionError.changed }

        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: title)
            request.addAssets(assets)
        }
    }
}
