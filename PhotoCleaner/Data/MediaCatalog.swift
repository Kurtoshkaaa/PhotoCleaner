import Foundation
import Photos

nonisolated enum CollectionKind: String, CaseIterable, Identifiable {
    case similar = "Similar photos"
    case duplicates = "Duplicates"
    case screenshots = "Screenshots"
    case large = "Large videos"
    case blurry = "Blurry photos"
    case live = "Live Photos"
    case recordings = "Screen recordings"
    case older = "Older photos"
    case memories = "On this day"
    case videos = "All videos"
    case favorites = "Favorites"
    case photos = "All photos"

    var id: String { rawValue }
    var title: String { String(localized: String.LocalizationValue(rawValue)) }
    var needsScan: Bool { self == .similar || self == .duplicates || self == .blurry }
    var isGrouped: Bool { self == .similar || self == .duplicates }

    var symbol: String {
        switch self {
        case .similar: "square.stack.3d.up.fill"
        case .duplicates: "square.on.square"
        case .screenshots: "camera.viewfinder"
        case .large: "video.fill"
        case .blurry: "camera.filters"
        case .live: "livephoto"
        case .recordings: "record.circle"
        case .older: "clock.arrow.circlepath"
        case .memories: "calendar"
        case .videos: "play.rectangle.fill"
        case .favorites: "heart.fill"
        case .photos: "photo.stack"
        }
    }
}

nonisolated struct MediaSection: Identifiable {
    let id: String
    let title: String
    let items: [PhotoItem]
}

nonisolated struct MediaCatalog {

    /*
     MARK: - Properties
     */

    private(set) var byID: [String: PhotoItem] = [:]
    private(set) var volumes: [CollectionKind: MediaVolume] = [:]
    private(set) var groups: [CollectionKind: [MediaSection]] = [:]
    private(set) var positions: [String: Int] = [:]
    private(set) var collections: [CollectionKind: [PhotoItem]] = [:]
    private(set) var months: [MediaSection] = []
    private(set) var years: [MediaSection] = []
    private(set) var albums: [MediaSection] = []
    private(set) var day = Calendar.current.startOfDay(for: Date())

    /*
     MARK: - Init
     */

    init() {}

    init(items: [PhotoItem], albums: [MediaSection], scan: ScanResult?, now: Date = .now) {
        let calendar = Calendar.current
        let today = calendar.dateComponents([.year, .month, .day], from: now)
        let cutoff = calendar.date(byAdding: .year, value: -1, to: now) ?? now
        day = calendar.startOfDay(for: now)
        self.albums = albums
        byID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        var monthsMap: [Date: [PhotoItem]] = [:]
        var yearsMap: [Date: [PhotoItem]] = [:]
        var undated: [PhotoItem] = []

        for (index, item) in items.enumerated() {
            positions[item.id] = index
            if item.isVideo {
                collections[.videos, default: []].append(item)
                if item.isRecording { collections[.recordings, default: []].append(item) }
                if
                    let bytes = item.bytes,
                    bytes >= 50_000_000
                {
                    collections[.large, default: []].append(item)
                }
            } else {
                collections[.photos, default: []].append(item)
                if item.isScreenshot { collections[.screenshots, default: []].append(item) }
                if item.isLive { collections[.live, default: []].append(item) }
            }
            if item.isFavorite { collections[.favorites, default: []].append(item) }
            if let date = item.asset.creationDate {
                let parts = calendar.dateComponents([.year, .month, .day], from: date)
                if
                    date < now,
                    parts.year != today.year,
                    parts.month == today.month,
                    parts.day == today.day
                {
                    collections[.memories, default: []].append(item)
                }
                if
                    !item.isVideo,
                    date < cutoff
                {
                    collections[.older, default: []].append(item)
                }
                if let month = calendar.dateInterval(of: .month, for: date)?.start {
                    monthsMap[month, default: []].append(item)
                }
                if let year = calendar.dateInterval(of: .year, for: date)?.start {
                    yearsMap[year, default: []].append(item)
                }
            } else {
                undated.append(item)
            }
        }

        collections[.large]?.sort { ($0.bytes ?? 0) > ($1.bytes ?? 0) }
        months = monthsMap.keys.sorted(by: >).map { date in
            MediaSection(id: "m\(date.timeIntervalSince1970)", title: date.formatted(.dateTime.month(.wide).year()), items: monthsMap[date] ?? [])
        }
        years = yearsMap.keys.sorted(by: >).map { date in
            MediaSection(id: "y\(date.timeIntervalSince1970)", title: date.formatted(.dateTime.year()), items: yearsMap[date] ?? [])
        }
        if !undated.isEmpty {
            let other = MediaSection(id: "undated", title: String(localized: "Unknown date"), items: undated)
            months.append(other)
            years.append(other)
        }
        if let scan { applyMatches(scan) }
        volumes = collections.mapValues(MediaVolume.init)
    }

    /*
     MARK: - Helpers
     */

    // Grouping and the size index change while scanning. Reuse the date indexes
    // and albums instead of fetching the entire Photos library for every preview.
    @concurrent
    func applyingPreview(_ scan: ScanResult) async -> Self {
        var result = self
        for (identifier, bytes) in scan.sizes {
            result.byID[identifier]?.bytes = bytes
        }
        result.applyMatches(scan)
        result.collections[.large] = collections[.videos, default: []]
            .compactMap { result.byID[$0.id] }
            .filter { ($0.bytes ?? 0) >= 50_000_000 }
            .sorted { ($0.bytes ?? 0) > ($1.bytes ?? 0) }
        for kind in [CollectionKind.similar, .duplicates, .blurry, .large] {
            result.volumes[kind] = MediaVolume(result.collections[kind, default: []])
        }
        return result
    }

    private mutating func applyMatches(_ scan: ScanResult) {
        groups[.duplicates] = getGroups(scan.duplicates)
        groups[.similar] = getGroups(scan.similar)
        collections[.duplicates] = groups[.duplicates]?.flatMap(\.items)
        collections[.similar] = groups[.similar]?.flatMap(\.items)
        collections[.blurry] = scan.blurry.compactMap { byID[$0] }
    }

    func getGroups(_ groups: [[String]]) -> [MediaSection] {
        groups.compactMap { identifiers in
            let items = identifiers.compactMap { byID[$0] }
            guard
                items.count > 1,
                let first = items.first
            else { return nil }

            return MediaSection(id: first.id, title: first.dateTitle, items: items)
        }
    }

    static func fetchAlbums(_ items: [PhotoItem]) -> [MediaSection] {
        let index = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        let folders = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
        var result: [MediaSection] = []
        for position in 0..<folders.count {
            if Task.isCancelled { break }
            let collection = folders.object(at: position)
            let assets = PHAsset.fetchAssets(in: collection, options: nil)
            let members = (0..<assets.count).compactMap { index[assets.object(at: $0).localIdentifier] }
            if !members.isEmpty {
                result.append(MediaSection(id: collection.localIdentifier, title: collection.localizedTitle ?? String(localized: "Album"), items: members))
            }
        }
        return result
    }
}
