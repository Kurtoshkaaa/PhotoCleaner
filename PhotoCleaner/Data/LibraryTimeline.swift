import Foundation
import OSLog

actor LibraryTimeline {

    /*
     MARK: - Properties
     */

    static let shared = LibraryTimeline()
    private let file = URL.applicationSupportDirectory.appending(path: "LibraryBaseline.json")
    private let logger = Logger(subsystem: "PhotoCleaner", category: "LibraryTimeline")
    private var baseline: Set<String>?
    private var identifiersNew: [String] = []
    private var hasSavedBaseline = false
    private let keyReadings = "libraryStorageReadings"

    /*
     MARK: - Actions
     */

    func observe(_ catalog: MediaCatalog) {
        recordSizes(catalog)
        // Use stable identifiers, including items added later with older or missing capture dates.
        if baseline == nil {
            if
                let data = try? Data(contentsOf: file),
                let stored = try? JSONDecoder().decode(Set<String>.self, from: data)
            {
                baseline = stored
                hasSavedBaseline = true
            } else {
                baseline = Set(catalog.byID.keys)
            }
        }
        guard
            let baseline
        else { return }

        if !hasSavedBaseline {
            do {
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                let data = try JSONEncoder().encode(baseline)
                try data.write(to: file, options: [.atomic, .completeFileProtection])
                hasSavedBaseline = true
            } catch {
                logger.error("Could not save the library checkpoint: \(error.localizedDescription)")
            }
        }
        identifiersNew = catalog.byID.keys.filter { !baseline.contains($0) }
        identifiersNew.sort { catalog.positions[$0, default: 0] < catalog.positions[$1, default: 0] }
    }

    func pending(catalog: MediaCatalog, session: SwipeSession, shouldProtect: Bool) -> NewMediaBatch {
        if baseline == nil { observe(catalog) }
        var result = NewMediaBatch()
        for identifier in identifiersNew {
            if Task.isCancelled { return NewMediaBatch() }
            guard
                let item = catalog.byID[identifier],
                !session.isReviewed(identifier),
                session.later[identifier] == nil,
                !catalog.idsProtected.contains(identifier),
                !shouldProtect || !item.isFavorite
            else { continue }

            result.items.append(item)
            if item.isVideo {
                result.videos += 1
            } else if item.isScreenshot {
                result.screenshots += 1
            } else {
                result.photos += 1
            }
        }
        if !result.items.isEmpty {
            let ids = Set(result.items.map(\.id))
            for group in catalog.groups[.duplicates, default: []] where group.items.contains(where: { ids.contains($0.id) }) {
                result.duplicates += 1
            }
        }
        result.volume = MediaVolume(result.items)
        return result
    }

    func readings() -> [StorageTrend.Reading] {
        guard
            let data = UserDefaults.standard.data(forKey: keyReadings),
            let saved = try? JSONDecoder().decode([StorageTrend.Reading].self, from: data)
        else { return [] }

        return saved
    }

    private func recordSizes(_ catalog: MediaCatalog) {
        let sample = StorageTrend.Reading(id: catalog.day, sizes: StorageBreakdown.sizes(in: catalog))
        var previous = readings()
        if previous.last == sample { return }
        previous.removeAll { $0.id >= sample.id }
        previous.append(sample)
        if let data = try? JSONEncoder().encode(previous.suffix(366)) {
            UserDefaults.standard.set(data, forKey: keyReadings)
        }
    }

    func clear() async {
        UserDefaults.standard.removeObject(forKey: keyReadings)
        baseline = nil
        identifiersNew = []
        hasSavedBaseline = false
        try? FileManager.default.removeItem(at: file)
        await NewMediaBatch.cancelReminder()
    }
}
