import Foundation
import Photos

nonisolated enum CollectionKind: String, CaseIterable, Identifiable, Codable {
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
    case pets = "Animals"
    case dogs = "Dogs"
    case food = "Food"
    case cars = "Cars"
    case outdoors = "Nature"
    case chat = "Chats"
    case shopping = "Shopping"
    case finance = "Banking"
    case booking = "Bookings"
    case places = "Maps and addresses"
    case social = "Social media"
    case past = "Past dates"
    case otherScreens = "Other screenshots"
    case documents = "Documents"
    case receipts = "Receipts"
    case memes = "Memes & captions"
    case codes = "QR codes"
    case tickets = "Tickets"
    case bursts = "Bursts"
    case dark = "Dark photos"
    case bright = "Overexposed photos"
    case oldScreenshots = "Old screenshots"
    case shortVideos = "Short videos"
    case largePhotos = "Large photos"

    var id: String { rawValue }
    var title: String { String(localized: String.LocalizationValue(rawValue)) }
    static let screens: [Self] = [.chat, .shopping, .finance, .booking, .places, .social, .past, .otherScreens]
    static let subjects: [Self] = [.pets, .dogs, .food, .cars, .outdoors]
    static let insights: [Self] = [.documents, .receipts, .memes, .codes, .tickets, .dark, .bright] + subjects + screens
    var needsScan: Bool { isGrouped || self == .blurry || Self.insights.contains(self) }
    var isGrouped: Bool { self == .similar || self == .duplicates }

    var symbol: String {
        switch self {
        case .pets: "pawprint.fill"
        case .dogs: "dog.fill"
        case .food: "fork.knife"
        case .cars: "car.fill"
        case .outdoors: "leaf.fill"
        case .chat: "message.fill"
        case .shopping: "bag.fill"
        case .finance: "creditcard.fill"
        case .booking: "calendar.badge.clock"
        case .places: "map.fill"
        case .social: "at"
        case .past: "calendar.badge.exclamationmark"
        case .otherScreens: "rectangle.on.rectangle"
        case .documents: "doc.text.viewfinder"
        case .receipts: "receipt"
        case .memes: "text.bubble"
        case .codes: "qrcode"
        case .tickets: "ticket"
        case .bursts: "square.stack.3d.down.right"
        case .dark: "moon.stars"
        case .bright: "sun.max"
        case .oldScreenshots: "clock.arrow.circlepath"
        case .shortVideos: "film"
        case .largePhotos: "photo.artframe"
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

    private(set) var idsRecent: [String] = []
    private(set) var idsProtected = Set<String>()
    private(set) var palette = [PhotoHue: Set<String>]()
    private(set) var idsImportant = Set<String>()
    private(set) var byID: [String: PhotoItem] = [:]
    private(set) var volumes: [CollectionKind: MediaVolume] = [:]
    private(set) var groups: [CollectionKind: [MediaSection]] = [:]
    private(set) var positionsSimilar: [String: Int] = [:]
    private(set) var positions: [String: Int] = [:]
    private(set) var collections: [CollectionKind: [PhotoItem]] = [:]
    private(set) var months: [MediaSection] = []
    private(set) var years: [MediaSection] = []
    private(set) var albums: [MediaSection] = []
    var photoFraction: Double? {
        let photos = volumes[.photos]?.bytes ?? 0
        let total = photos + (volumes[.videos]?.bytes ?? 0)
        return total > 0 ? Double(photos) / Double(total) : nil
    }

    private(set) var day = Calendar.current.startOfDay(for: Date())

    /*
     MARK: - Init
     */

    init() {}

    init(items: [PhotoItem], albums: [MediaSection], scan: ScanResult?, now: Date = .now) {
        let calendar = Calendar.current
        let today = calendar.dateComponents([.year, .month, .day], from: now)
        day = calendar.startOfDay(for: now)
        let weekStart = calendar.date(byAdding: .day, value: -6, to: day) ?? day
        let screenshotCutoff = calendar.date(byAdding: .day, value: -90, to: now) ?? now
        let cutoff = calendar.date(byAdding: .year, value: -1, to: now) ?? now
        self.albums = albums
        let rules = PhotoProtection.load()
        let cutoffRecent = calendar.date(byAdding: .day, value: -7, to: now) ?? now
        for album in albums where rules.albumIDs.contains(album.id) {
            idsProtected.formUnion(album.items.map(\.id))
        }
        byID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        var monthsMap: [Date: [PhotoItem]] = [:]
        var yearsMap: [Date: [PhotoItem]] = [:]
        var undated: [PhotoItem] = []

        for (index, item) in items.enumerated() {
            positions[item.id] = index
            if rules.protects(item.asset, since: cutoffRecent) { idsProtected.insert(item.id) }
            if
                let date = item.asset.addedDate ?? item.asset.creationDate,
                date >= weekStart
            {
                idsRecent.append(item.id)
            }
            if item.isVideo {
                collections[.videos, default: []].append(item)
                if item.asset.duration < 10 { collections[.shortVideos, default: []].append(item) }
                if item.isRecording { collections[.recordings, default: []].append(item) }
                if
                    let bytes = item.bytes,
                    bytes >= 50_000_000
                {
                    collections[.large, default: []].append(item)
                }
            } else {
                collections[.photos, default: []].append(item)
                if item.isScreenshot {
                    collections[.screenshots, default: []].append(item)
                    if
                        let date = item.asset.creationDate,
                        date < screenshotCutoff
                    {
                        collections[.oldScreenshots, default: []].append(item)
                    }
                }
                if item.asset.burstIdentifier != nil { collections[.bursts, default: []].append(item) }
                if (item.bytes ?? 0) >= 10_000_000 { collections[.largePhotos, default: []].append(item) }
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
        applyCategoryProtection(rules)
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
        result.collections[.largePhotos] = collections[.photos, default: []]
            .compactMap { result.byID[$0.id] }
            .filter { ($0.bytes ?? 0) >= 10_000_000 }
        for kind in [CollectionKind.similar, .duplicates, .blurry, .large, .largePhotos] + CollectionKind.insights {
            result.volumes[kind] = MediaVolume(result.collections[kind, default: []])
        }
        result.applyCategoryProtection(PhotoProtection.load())
        return result
    }

    private mutating func applyCategoryProtection(_ rules: PhotoProtection) {
        for name in rules.categories ?? [] {
            if let kind = CollectionKind(rawValue: name) {
                idsProtected.formUnion(collections[kind, default: []].map(\.id))
            }
        }
    }

    private mutating func applyMatches(_ scan: ScanResult) {
        idsImportant = scan.idsImportant
        for hue in PhotoHue.allCases {
            palette[hue] = Set(scan.categories?[hue.key] ?? [])
        }
        if PhotoProtection.load().isDocumentEnabled { idsProtected.formUnion(idsImportant) }
        for kind in CollectionKind.insights {
            let ids = scan.categories?[kind.rawValue] ?? []
            collections[kind] = ids.compactMap { byID[$0] }
        }
        groups[.duplicates] = getGroups(scan.duplicates)
        let similar = getGroups(scan.similar)
        groups[.similar] = similar
        positionsSimilar.removeAll(keepingCapacity: true)
        for (position, group) in similar.enumerated() {
            for item in group.items { positionsSimilar[item.id] = position }
        }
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
