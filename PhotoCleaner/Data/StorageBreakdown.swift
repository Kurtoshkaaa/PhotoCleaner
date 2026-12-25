import Foundation

nonisolated struct StorageBreakdown {

    /*
     MARK: - Properties
     */

    struct Group: Identifiable {
        let kind: CollectionKind
        let items: [PhotoItem]
        let volume: MediaVolume
        var id: String { kind.rawValue }
    }

    let groups: [Group]
    let years: [MediaSection]
    let volumes: [String: MediaVolume]
    let largest: [PhotoItem]
    let readings: [StorageTrend.Reading]

    /*
     MARK: - Helpers
     */

    static func sizes(in catalog: MediaCatalog) -> [String: Int64] {
        let shots = catalog.volumes[.screenshots]?.bytes ?? 0
        let clips = catalog.volumes[.recordings]?.bytes ?? 0
        return [
            CollectionKind.photos.rawValue: (catalog.volumes[.photos]?.bytes ?? 0) - shots,
            CollectionKind.screenshots.rawValue: shots,
            CollectionKind.videos.rawValue: (catalog.volumes[.videos]?.bytes ?? 0) - clips,
            CollectionKind.recordings.rawValue: clips
        ]
    }

    @concurrent
    static func prepare(_ catalog: MediaCatalog) async -> Self {
        let media = catalog.collections
        var groups: [Group] = []
        for kind in [CollectionKind.photos, .videos, .screenshots, .recordings] {
            let items = media[kind, default: []].filter {
                (kind != .photos || !$0.isScreenshot) && (kind != .videos || !$0.isRecording)
            }
            if !items.isEmpty {
                groups.append(Group(kind: kind, items: items, volume: MediaVolume(items)))
            }
        }
        var largest: [PhotoItem] = []
        for item in catalog.byID.values {
            if Task.isCancelled { break }
            guard
                let bytes = item.bytes,
                bytes > 0,
                largest.count < 10 || bytes > (largest.last?.bytes ?? 0)
            else { continue }

            largest.append(item)
            largest.sort { ($0.bytes ?? 0) > ($1.bytes ?? 0) }
            if largest.count > 10 { largest.removeLast() }
        }

        let volumes = Dictionary(uniqueKeysWithValues: catalog.years.map { ($0.id, MediaVolume($0.items)) })
        let readings = await LibraryTimeline.shared.readings()
        return Self(groups: groups, years: catalog.years, volumes: volumes, largest: largest, readings: readings)
    }
}
