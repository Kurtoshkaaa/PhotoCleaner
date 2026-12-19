import Foundation

// Run with MediaScanCache, ScanResult, MediaSample, PhotoItem and StorageSnapshot.
@main
struct MediaScanChecks {

    /*
     MARK: - Checks
     */

    static func main() async throws {
        let file = URL.temporaryDirectory.appending(path: "PhotoCleaner-\(UUID().uuidString).jsonl")
        defer { try? FileManager.default.removeItem(at: file) }
        let version = Date(timeIntervalSinceReferenceDate: 12345.987654)
        let current = ["first": version, "second": version]
        let first = MediaScanRecord(version: version, bytes: 800, digest: "sample")
        let next = MediaScanRecord(version: version, bytes: 900, digest: "another")
        let original = MediaScanCache(file: file)
        let pass = UUID()
        let initial = try await original.begin(pass, versions: current)
        precondition(initial.isEmpty)
        await original.checkpoint(["first": first], for: pass)
        await original.checkpoint(["second": next], for: pass)

        // Kill the writer partway through the final record.
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("\n{\"torn\":".utf8))
        try handle.close()
        let restored = MediaScanCache(file: file)
        let resumed = UUID()
        let entries = try await restored.begin(resumed, versions: current)
        precondition(entries.count == 2 && entries["second"]?.bytes == 900)
        var modified = current
        modified["second"] = version.addingTimeInterval(1)
        let unchanged = try await restored.read(versions: modified)
        precondition(unchanged.count == 1 && unchanged["first"]?.digest == "sample")
        let newPass = UUID()
        _ = try await restored.begin(newPass, versions: modified)
        await restored.checkpoint(["first": next], for: resumed)
        let afterStaleWrite = try await restored.read(versions: modified)
        precondition(afterStaleWrite["first"]?.bytes == 800)
        await restored.finish(unchanged, for: newPass)
        let compacted = try await restored.read(versions: current)
        precondition(compacted.count == 1 && compacted["second"] == nil)
        await restored.clear()
        precondition(!FileManager.default.fileExists(atPath: file.path))
        let summary = try JSONDecoder().decode(ScanResult.self, from: Data(
            #"{"duplicates":[],"similar":[],"blurry":[],"sizes":{},"versions":{},"unavailable":0,"isPartial":false}"#.utf8
        ))
        precondition(summary.recommendations.isEmpty)
        print("Media scan cache checks passed")
    }
}
