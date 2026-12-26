import Foundation

// Run with MediaScanCache, ScanResult, MediaSample, PhotoHue, PhotoItem and StorageSnapshot.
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
        let first = MediaScanRecord(version: version, bytes: 800, digest: "sample", categories: ["Receipts", "Documents"])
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
        precondition(entries["first"]?.categories == ["Receipts", "Documents"] && entries["second"]?.categories == nil)
        var modified = current
        modified["second"] = version.addingTimeInterval(1)
        let unchanged = try await restored.read(versions: modified)
        precondition(unchanged.count == 1 && unchanged["first"]?.digest == "sample")
        let newPass = UUID()
        _ = try await restored.begin(newPass, versions: modified)
        await restored.checkpoint(["first": next], for: resumed)
        let afterStaleWrite = try await restored.read(versions: modified)
        precondition(afterStaleWrite["first"]?.bytes == 800)
        let sizeDuringScan = await restored.clearCompleted()
        precondition(sizeDuringScan > 0)
        await restored.finish(unchanged, for: newPass)
        let compacted = try await restored.read(versions: current)
        precondition(compacted.count == 1 && compacted["second"] == nil)
        let sizeAfterClearing = await restored.clearCompleted()
        precondition(sizeAfterClearing == 0)
        precondition(!FileManager.default.fileExists(atPath: file.path))
        var summary = try JSONDecoder().decode(ScanResult.self, from: Data(
            #"{"duplicates":[],"similar":[],"blurry":[],"sizes":{},"versions":{},"unavailable":0,"isPartial":false}"#.utf8
        ))
        precondition(summary.refreshed(for: [])?.isPartial == true)
        precondition(summary.recommendations.isEmpty && summary.categories == nil)
        summary.categories = ["Documents": ["a"], "Tickets": ["b", "a"], "Memes & captions": ["c"], "QR codes": ["d"]]
        precondition(summary.idsImportant == ["a", "b", "d"])

        let data = Data(#"{"id":"a","score":1,"sharpness":100,"exposure":1,"pixels":800,"isBlurry":false,"signature":1,"tones":[],"aspect":1}"#.utf8)
        var firstShot = try JSONDecoder().decode(MediaSample.self, from: data)
        var secondShot = try JSONDecoder().decode(MediaSample.self, from: Data(
            #"{"id":"b","score":1,"sharpness":100,"exposure":1,"pixels":800,"isBlurry":false,"signature":2,"tones":[],"aspect":1.5}"#.utf8
        ))
        precondition(firstShot.recommendation(comparedTo: [secondShot]) == nil)
        firstShot.burstID = "burst"
        secondShot.burstID = "burst"
        firstShot.clipping = 0.01
        secondShot.clipping = 0.4
        precondition(firstShot.scoreAdjusted > secondShot.scoreAdjusted)
        precondition(firstShot.recommendation(comparedTo: [secondShot]) == "More detail in shadows and highlights")
        precondition(MediaSample.group([firstShot, secondShot]).map { $0.map(\.id) } == [["a", "b"]])
        let red: [UInt8] = [240, 30, 20, 255]
        let blue: [UInt8] = [0, 50, 240, 255]
        let gray: [UInt8] = [230, 230, 230, 255]
        precondition(PhotoHue.detect(in: red + blue + red + gray) == .red)
        precondition(PhotoHue.detect(in: gray + blue + gray) == .blue)
        precondition(PhotoHue.detect(in: gray + [20, 20, 19, 255]) == .neutral)
        precondition(PhotoHue.detect(in: [255, 0, 0, 0]) == nil)
        precondition(PhotoHue.detect(in: []) == nil)
        precondition(PhotoHue.dark.key == "Dark photos")
        print("Media scan cache and palette checks passed")
    }
}
