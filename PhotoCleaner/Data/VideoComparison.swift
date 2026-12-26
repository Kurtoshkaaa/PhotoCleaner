import AVFoundation
import Photos

nonisolated struct VideoComparison: Identifiable {

    /*
     MARK: - Properties
     */

    struct Clip {
        let item: PhotoItem
        let digest: String
        let timeline: VideoAlignment
        let fps: Double
        var quality: Double {
            Double(item.asset.pixelWidth * item.asset.pixelHeight) * (1 + min(60, fps) / 240)
        }
    }

    enum Match: String {
        case exact = "Identical videos"
        case similar = "Similar videos"
        case excerpt = "Possible excerpt"
        case take = "Possible takes"
    }
    let first: Clip
    let second: Clip
    let kind: Match
    let score: Double
    let offset: Double
    var id: String { first.item.id + "|" + second.item.id }
    var scoreTitle: String { score.formatted(.percent.precision(.fractionLength(0))) }

    /*
     MARK: - Actions
     */

    @concurrent
    static func find(_ videos: [PhotoItem], updateAction: @MainActor @Sendable (Int, Int) async -> Void) async -> [Self] {
        var results: [Self] = []
        var unique: [String: Clip] = [:]
        var buckets: [Int: [Clip]] = [:]
        var anchors: [Int: [Clip]] = [:]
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
                results.append(Self(first: exact, second: current, kind: .exact, score: 1, offset: 0))
            } else {
                unique[current.digest] = current
                let duration = video.asset.duration
                let key = Int(duration.rounded())
                let keys = Set(current.timeline.samples.map(\.key)).sorted()
                let nearby = (key - 1...key + 1).flatMap { buckets[$0, default: []].suffix(12) }
                let related = keys.flatMap { anchors[$0, default: []].suffix(6) }
                var seen = Set<String>()
                var best: Self?
                for candidate in (nearby + related).prefix(96) {
                    if Task.isCancelled { return [] }
                    guard
                        seen.insert(candidate.item.id).inserted,
                        let match = candidate.timeline.align(to: current.timeline),
                        match.difference <= 16,
                        match.score > (best?.score ?? 0)
                    else { continue }

                    let isTrimmed = abs(duration - candidate.item.asset.duration) > 0.75
                    best = pair(candidate, current, kind: isTrimmed ? .excerpt : .similar, match: match)
                }
                if let best {
                    results.append(best)
                } else if
                    let previous,
                    let date = video.asset.creationDate,
                    let earlier = previous.item.asset.creationDate,
                    abs(date.timeIntervalSince(earlier)) < max(90, duration + 30),
                    let match = previous.timeline.align(to: current.timeline)
                {
                    results.append(pair(previous, current, kind: .take, match: match))
                }
                for key in keys {
                    anchors[key, default: []].append(current)
                    if anchors[key, default: []].count > 6 { anchors[key]?.removeFirst() }
                }
                buckets[key, default: []].append(current)
                previous = current
            }
            await updateAction(position + 1, skipped)
        }
        return results
    }

    private static func pair(_ first: Clip, _ second: Clip, kind: Match, match: VideoAlignment.Match) -> Self {
        if first.quality >= second.quality {
            return Self(first: first, second: second, kind: kind, score: match.score, offset: match.offset)
        }
        return Self(first: second, second: first, kind: kind, score: match.score, offset: -match.offset)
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
        let count = Int(min(36, max(10, ceil(video.asset.duration * 1.5))))
        let images = await VideoStudio.frames(asset, count: count, width: 96)
        var samples = [VideoAlignment.Sample]()
        for image in images {
            if
                let context = CGContext(data: nil, width: 12, height: 12, bitsPerComponent: 8, bytesPerRow: 12,
                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
                let data = context.data
            {
                context.draw(image, in: CGRect(x: 0, y: 0, width: 12, height: 12))
                samples.append(.init(Array(UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: 144))))
            }
        }
        var item = video
        item.bytes = bytes
        let timeline = VideoAlignment(samples: samples.count == count ? samples : [], duration: video.asset.duration)
        return Clip(item: item, digest: digests.sorted().joined(separator: "."), timeline: timeline, fps: Double(rate))
    }
}
