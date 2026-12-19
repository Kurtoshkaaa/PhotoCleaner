import Foundation

nonisolated struct StorageSnapshot {

    /*
     MARK: - Properties
     */

    let total: Int64
    let free: Int64

    var used: Int64 { total - free }
    var fraction: Double { Double(used) / Double(total) }

    /*
     MARK: - Helpers
     */

    static func read() -> Self? {
        let values = try? URL.documentsDirectory.resourceValues(forKeys: [
            .volumeTotalCapacityKey, .volumeAvailableCapacityKey
        ])
        guard
            let total = values?.volumeTotalCapacity,
            let free = values?.volumeAvailableCapacity,
            total > 0,
            free >= 0,
            free <= total
        else { return nil }

        return Self(total: Int64(total), free: Int64(free))
    }
}

extension Int64 {
    nonisolated var fileSizeTitle: String {
        formatted(.byteCount(style: .file, allowedUnits: [.kb, .mb, .gb, .tb], spellsOutZero: false))
    }
}

nonisolated struct MediaVolume {

    /*
     MARK: - Properties
     */

    var bytes: Int64 = 0
    var countUnknown = 0

    var title: String {
        if countUnknown == 0 { return bytes.fileSizeTitle }
        return bytes > 0 ? "\(bytes.fileSizeTitle)+" : String(localized: "Size unavailable")
    }

    /*
     MARK: - Init
     */

    init(_ items: [PhotoItem]) {
        for item in items {
            if let size = item.bytes {
                bytes += size
            } else {
                countUnknown += 1
            }
        }
    }
}
