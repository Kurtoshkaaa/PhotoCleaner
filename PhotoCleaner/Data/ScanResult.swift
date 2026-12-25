import Foundation
import Photos

nonisolated struct MediaScanUpdate {

    /*
     MARK: - Properties
     */

    let countProcessed: Int
    let fraction: Double
    let secondsRemaining: Int?
    var preview: ScanResult?
}

nonisolated struct ScanResult: Codable {

    /*
     MARK: - Properties
     */

    var duplicates: [[String]] = []
    var similar: [[String]] = []
    var blurry: [String] = []
    var categories: [String: [String]]?
    var sizes: [String: Int64] = [:]
    var versions: [String: Date] = [:]
    var unavailable = 0
    static let analysisVersionCurrent = 3
    private var analysisVersion: Int?
    var isPartial = false

    // Optional on disk so previous CollectionScan.json snapshots remain readable.
    private var reasons: [String: String]?
    private var unavailableIDs: Set<String>?
    private(set) var idsLastCopies: Set<String>?
    private(set) var idsLastSeries: Set<String>?
    var recommendations: [String: String] { reasons ?? [:] }

    var idsImportant: Set<String> {
        Set(["Documents", "Receipts", "QR codes", "Tickets", "Banking", "Bookings"].flatMap { categories?[$0] ?? [] })
    }

    /*
     MARK: - Init
     */

    init() {}

    init(items: [PhotoItem], records: [String: MediaScanRecord], isPartial: Bool) {
        self.isPartial = isPartial
        analysisVersion = Self.analysisVersionCurrent
        unavailableIDs = []
        categories = [:]
        var copies: [String: [String]] = [:]
        var samples: [MediaSample] = []
        for item in items {
            guard
                let record = records[item.id]
            else { continue }

            versions[item.id] = record.version
            sizes[item.id] = record.bytes
            if record.isUnavailable { unavailableIDs?.insert(item.id) }
            if let digest = record.digest {
                copies[digest, default: []].append(item.id)
            }
            for category in record.categories ?? [] {
                categories?[category, default: []].append(item.id)
            }
            if let sample = record.sample {
                if
                    let light = sample.luminance,
                    light < 45 || light > 220
                {
                    categories?[light < 45 ? "Dark photos" : "Overexposed photos", default: []].append(item.id)
                }
                if sample.isBlurry { blurry.append(item.id) }
                samples.append(sample)
            }
        }

        unavailable = unavailableIDs?.count ?? 0
        duplicates = copies.values.filter { $0.count > 1 }.sorted { $0[0] < $1[0] }
        let extraCopies = Set(duplicates.flatMap { $0.dropFirst() })
        // Two tickets can share the same design and still refer to different trips.
        let excluded = extraCopies.union(idsImportant)
        let candidates = samples.filter { !excluded.contains($0.id) }
        for group in MediaSample.group(candidates) {
            rank(group)
        }
    }

    /*
     MARK: - Actions
     */

    mutating func updateRanking(records: [String: MediaScanRecord]) {
        let previous = similar
        similar.removeAll(keepingCapacity: true)
        reasons = nil
        for identifiers in previous {
            rank(identifiers.compactMap { records[$0]?.sample })
        }
    }

    private mutating func rank(_ group: [MediaSample]) {
        let sorted = group.sorted { $0.scoreAdjusted > $1.scoreAdjusted }
        similar.append(sorted.map(\.id))
        if
            let first = sorted.first,
            let reason = first.recommendation(comparedTo: sorted.dropFirst())
        {
            if reasons == nil { reasons = [:] }
            reasons?[first.id] = reason
        }
    }

    // Edits can change the match or the best shot. Only retain unchanged, accessible members.
    func refreshed(for items: [PhotoItem]) -> Self? {
        if isCurrent(for: items) {
            var result = self
            result.isPartial = isPartial || analysisVersion != Self.analysisVersionCurrent
            return result
        }
        let unchanged = Set(items.compactMap { item -> String? in
            versions[item.id] == (item.asset.modificationDate ?? .distantPast) ? item.id : nil
        })
        guard
            !unchanged.isEmpty
        else { return nil }

        var result = self
        result.isPartial = isPartial || analysisVersion != Self.analysisVersionCurrent || unchanged.count != items.count
        let copies = duplicates.map { $0.filter(unchanged.contains) }
        let series = similar.map { $0.filter(unchanged.contains) }
        // Keep the last accessible member visible to Review even after the group disappears.
        result.idsLastCopies = (idsLastCopies ?? []).intersection(unchanged).union(copies.filter { $0.count == 1 }.compactMap(\.first))
        result.idsLastSeries = (idsLastSeries ?? []).intersection(unchanged).union(series.filter { $0.count == 1 }.compactMap(\.first))
        result.duplicates = copies.filter { $0.count > 1 }
        result.similar = series.filter { $0.count > 1 }
        // A comparison explanation needs the same reference shots.
        let comparable = Set(similar.filter { $0.allSatisfy(unchanged.contains) }.compactMap(\.first))
        result.reasons = reasons?.filter { comparable.contains($0.key) }
        result.unavailableIDs = unavailableIDs?.intersection(unchanged)
        result.unavailable = result.unavailableIDs?.count ?? min(unavailable, unchanged.count)
        result.blurry = blurry.filter(unchanged.contains)
        result.categories = categories?.mapValues { $0.filter(unchanged.contains) }
        result.sizes = sizes.filter { unchanged.contains($0.key) }
        result.versions = versions.filter { unchanged.contains($0.key) }
        return result
    }

    func isCurrent(for items: [PhotoItem]) -> Bool {
        items.count == versions.count && items.allSatisfy {
            versions[$0.id] == ($0.asset.modificationDate ?? .distantPast)
        }
    }
}
