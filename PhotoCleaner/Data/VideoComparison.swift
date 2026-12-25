import AVFoundation
import Photos

nonisolated struct VideoComparison: Identifiable {

    /*
     MARK: - Properties
     */

    struct Clip {
        let item: PhotoItem
        let digest: String
        let fingerprint: [UInt8]
        let fps: Double
        var quality: Double {
            Double(item.asset.pixelWidth * item.asset.pixelHeight) * (1 + min(60, fps) / 240)
        }
    }

    enum Match: String { case exact = "Identical videos", similar = "Similar videos", take = "Possible takes" }
    let first: Clip
    let second: Clip
    let kind: Match
    var id: String { second.item.id }

    /*
     MARK: - Actions
     */

    @concurrent
    static func find(_ videos: [PhotoItem], updateAction: @MainActor @Sendable (Int, Int) -> Void) async -> [Self] {
        var results: [Self] = []
        var unique: [String: Clip] = [:]
        var buckets: [Int: [Clip]] = [:]
        var previous: Clip?
        var skipped = 0
        for (position, video) in videos.enumerated() {
            if Task.isCancelled { return [] }
            guard
                let current = try? await analyze(video)
            else {
                skipped += 1
                await updateAction(position + 1, skipped)
                continue
            }

            if let exact = unique[current.digest] {
                results.append(Self(first: exact, second: current, kind: .exact))
            } else {
                unique[current.digest] = current
                let duration = video.asset.duration
                let key = Int(duration.rounded())
                let candidates = (key - 1...key + 1).flatMap { buckets[$0, default: []].suffix(48) }
                if let similar = candidates.first(where: { matches($0, current) }) {
                    results.append(pair(similar, current, kind: .similar))
                } else if
                    let previous,
                    let date = video.asset.creationDate,
                    let earlier = previous.item.asset.creationDate,
                    abs(date.timeIntervalSince(earlier)) < max(90, duration + 30),
                    matches(previous, current, threshold: 37)
                {
                    results.append(pair(previous, current, kind: .take))
                }
                buckets[key, default: []].append(current)
                previous = current
            }
            await updateAction(position + 1, skipped)
        }
        return results
    }

    private static func pair(_ first: Clip, _ second: Clip, kind: Match) -> Self {
        first.quality >= second.quality ? Self(first: first, second: second, kind: kind) :
            Self(first: second, second: first, kind: kind)
    }

    private static func matches(_ first: Clip, _ second: Clip, threshold: Int = 16) -> Bool {
        guard
            first.fingerprint.count == 432,
            second.fingerprint.count == 432
        else { return false }

        var difference = 0
        for index in first.fingerprint.indices {
            difference += abs(Int(first.fingerprint[index]) - Int(second.fingerprint[index]))
            if difference > threshold * 432 { return false }
        }
        return true
    }

    private static func analyze(_ video: PhotoItem) async throws -> Clip {
        let resources = PHAssetResource.assetResources(for: video.asset)
        guard
            !resources.isEmpty,
            let asset = await VideoStudio.load(video)
        else { throw CompressionError.unavailable }

        var digests: [String] = []
        var bytes: Int64 = 0
        for resource in resources {
            try Task.checkCancellation()
            let value = try await MediaScan.measure(resource, shouldHash: true)
            bytes += value.bytes
            digests.append("\(resource.type.rawValue)-\(value.digest)")
        }
        guard
            bytes > 0
        else { throw CompressionError.unavailable }

        let track = try await asset.loadTracks(withMediaType: .video).first
        let rate = try await track?.load(.nominalFrameRate) ?? 0
        let images = await VideoStudio.frames(asset, count: 3)
        var fingerprint: [UInt8] = []
        for image in images {
            if
                let context = CGContext(data: nil, width: 12, height: 12, bitsPerComponent: 8, bytesPerRow: 12,
                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
                let data = context.data
            {
                context.draw(image, in: CGRect(x: 0, y: 0, width: 12, height: 12))
                fingerprint.append(contentsOf: UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: 144))
            }
        }
        var item = video
        item.bytes = bytes
        return Clip(item: item, digest: digests.sorted().joined(separator: "."), fingerprint: fingerprint, fps: Double(rate))
    }
}
