import Foundation
import Photos

nonisolated struct MediaQuery: Equatable, Codable {

    /*
     MARK: - Properties
     */

    enum Source: String, CaseIterable, Codable { case all = "All", camera = "Camera", screenshots = "Screenshots", recordings = "Screen recordings", synced = "Synced media", saved = "Saved images" }
    enum Resolution: String, CaseIterable, Codable { case all = "All", low = "Below HD", hd = "HD", ultra = "4K+" }
    enum Status: String, CaseIterable, Codable { case all = "All", new = "Not reviewed", kept = "Kept", trash = "In trash", later = "Later", protected = "Protected" }

    var text = ""
    var hue: PhotoHue?
    var category: CollectionKind?
    var megabytes = 0
    var seconds = 0
    var daysOlder = 0
    var excludesFavorites = false
    var source = Source.all
    var resolution = Resolution.all
    var status = Status.all
    var hasDates = false
    var start = Calendar.current.date(byAdding: .month, value: -1, to: Date()) ?? .now
    var end = Date.now

    var hasFilters: Bool {
        hue != nil || category != nil || megabytes > 0 || seconds > 0 || source != .all || resolution != .all || status != .all || hasDates || daysOlder > 0 || excludesFavorites
    }

    /*
     MARK: - Actions
     */

    func applying(_ phrase: SearchPhrase) -> Self {
        var value = self
        value.text = phrase.remainder
        if let topic = phrase.topic {
            switch topic {
            case .screenshots: value.category = .screenshots
            case .recordings: value.category = .recordings
            case .tickets: value.category = .tickets
            case .receipts: value.category = .receipts
            case .videos: value.category = .videos
            case .dogs: value.category = .dogs
            case .pets: value.category = .pets
            case .photos: value.category = .photos
            case .documents: value.category = .documents
            case .food: value.category = .food
            case .cars: value.category = .cars
            case .outdoors: value.category = .outdoors
            }
        }
        if let size = phrase.megabytes { value.megabytes = size }
        if let age = phrase.days { value.daysOlder = age }
        if let time = phrase.duration { value.seconds = time }
        if let interval = phrase.interval {
            value.hasDates = true
            value.start = interval.start
            value.end = interval.end.addingTimeInterval(-1)
        }
        return value
    }

    @concurrent
    func find(items: [PhotoItem], catalog: MediaCatalog, session: SwipeSession, shouldProtect: Bool) async -> [PhotoItem] {
        let phrase = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var matches = phrase.isEmpty ? Set<String>() : await PhotoTextIndex.shared.matches(phrase, in: items)
        if !phrase.isEmpty {
            for (kind, media) in catalog.collections where kind.title.localizedStandardContains(phrase) {
                matches.formUnion(media.map(\.id))
            }
            for group in catalog.albums + catalog.months where group.title.localizedStandardContains(phrase) {
                matches.formUnion(group.items.map(\.id))
            }
        }
        let candidates = category.map { catalog.collections[$0, default: []] } ?? items
        let lower = Calendar.current.startOfDay(for: start)
        let upper = Calendar.current.dateInterval(of: .day, for: end)?.end ?? end
        let later = Set(session.later.keys)
        let cutoff = daysOlder == 0 ? nil : Calendar.current.date(byAdding: .day, value: -daysOlder, to: .now)
        var results: [PhotoItem] = []
        for item in candidates {
            if Task.isCancelled { return [] }
            if
                let hue,
                catalog.palette[hue]?.contains(item.id) != true
            { continue }
            if !phrase.isEmpty && !matches.contains(item.id) { continue }
            if megabytes > 0 && (item.bytes ?? 0) < Int64(min(megabytes, 1_000_000)) * 1_000_000 { continue }
            if seconds > 0 && item.asset.duration < Double(seconds) { continue }
            if excludesFavorites && item.isFavorite { continue }
            if
                let cutoff,
                (item.asset.creationDate ?? .distantFuture) >= cutoff
            { continue }
            if hasDates {
                guard
                    let date = item.asset.creationDate,
                    date >= lower,
                    date < upper
                else { continue }
            }
            let edge = min(item.asset.pixelWidth, item.asset.pixelHeight)
            switch resolution {
            case .low where edge >= 720, .hd where edge < 720 || edge >= 2160, .ultra where edge < 2160: continue
            default: break
            }
            switch source {
            case .screenshots where !item.isScreenshot, .recordings where !item.isRecording: continue
            case .synced where !item.asset.sourceType.contains(.typeiTunesSynced): continue
            case .camera, .saved:
                let name = PHAssetResource.assetResources(for: item.asset).first?.originalFilename.lowercased() ?? ""
                let isCamera = name.hasPrefix("img_") || name.hasPrefix("dsc_")
                let isSaved = ["download", "saved", "image", "safari", "whatsapp"].contains { name.hasPrefix($0) }
                if item.isScreenshot || item.isRecording || !(source == .camera ? isCamera : isSaved) { continue }
            default: break
            }
            switch status {
            case .new where session.isReviewed(item.id) || later.contains(item.id): continue
            case .kept where !session.idsKept.contains(item.id): continue
            case .trash where !session.idsMarked.contains(item.id): continue
            case .later where !later.contains(item.id): continue
            case .protected where !(catalog.idsProtected.contains(item.id) || (shouldProtect && item.isFavorite)): continue
            default: break
            }
            results.append(item)
        }
        return results
    }
}
