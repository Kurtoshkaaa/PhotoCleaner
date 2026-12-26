import Foundation
import OSLog

nonisolated struct MediaScanRecord: Codable {

    /*
     MARK: - Properties
     */

    let version: Date
    var bytes: Int64?
    var digest: String?
    var sample: MediaSample?
    var categories: [String]?
    var analysisVersion: Int?
    var isUnavailable = false
}

// Each checkpoint appends only new measurements. A completed pass atomically
// replaces the journal, dropping deleted assets and obsolete versions.
actor MediaScanCache {

    /*
     MARK: - Properties
     */

    static let shared = MediaScanCache()

    private let file: URL
    private let logger = Logger(subsystem: "PhotoCleaner", category: "MediaScan")
    private var active: UUID?

    /*
     MARK: - Init
     */

    init(file: URL = URL.cachesDirectory.appending(path: "MediaAnalysis-v1.jsonl")) {
        self.file = file
    }

    /*
     MARK: - Actions
     */

    func begin(_ identifier: UUID, versions: [String: Date]) throws -> [String: MediaScanRecord] {
        try Task.checkCancellation()
        active = identifier
        return try read(versions: versions)
    }

    func read(versions: [String: Date]) throws -> [String: MediaScanRecord] {
        guard
            let data = try? Data(contentsOf: file, options: .mappedIfSafe)
        else { return [:] }

        let decoder = JSONDecoder()
        var records = [String: MediaScanRecord]()
        // A truncated final checkpoint must not invalidate earlier work.
        for line in data.split(separator: 10) {
            try Task.checkCancellation()
            guard
                let changes = try? decoder.decode([String: MediaScanRecord].self, from: line)
            else { continue }

            for (key, record) in changes {
                records[key] = versions[key] == record.version ? record : nil
            }
        }
        return records
    }

    func checkpoint(_ changes: [String: MediaScanRecord], for identifier: UUID) {
        guard
            active == identifier,
            !changes.isEmpty
        else { return }

        do {
            let data = try JSONEncoder().encode(changes)
            if !FileManager.default.fileExists(atPath: file.path) {
                try data.write(to: file, options: .atomic)
                return
            }

            let handle = try FileHandle(forWritingTo: file)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: Data([10]))
            try handle.write(contentsOf: data)
        } catch {
            logger.error("Unable to save scan progress: \(error.localizedDescription)")
        }
    }

    func finish(_ records: [String: MediaScanRecord], for identifier: UUID) {
        guard
            active == identifier
        else { return }

        active = nil
        do {
            try JSONEncoder().encode(records).write(to: file, options: .atomic)
        } catch {
            logger.error("Unable to compact scan cache: \(error.localizedDescription)")
        }
    }

    func getSize() -> Int64 {
        let attributes = try? FileManager.default.attributesOfItem(atPath: file.path)
        return (attributes?[.size] as? NSNumber)?.int64Value ?? 0
    }

    func clearCompleted() -> Int64 {
        if active == nil { clear() }
        return getSize()
    }

    func clear() {
        active = nil
        try? FileManager.default.removeItem(at: file)
    }
}
