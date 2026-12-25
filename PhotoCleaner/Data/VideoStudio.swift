import AVFoundation
import Photos
import ImageIO
import UniformTypeIdentifiers

nonisolated enum VideoStudio {

    /*
     MARK: - Actions
     */

    @concurrent
    static func load(_ item: PhotoItem, allowsCloud: Bool = false) async -> AVAsset? {
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = allowsCloud
        options.deliveryMode = .highQualityFormat
        return await MediaImageRequest<AVAsset>().load { finishAction in
            PHImageManager.default().requestAVAsset(forVideo: item.asset, options: options) { asset, _, _ in
                finishAction(asset)
            }
        }
    }

    @concurrent
    static func trim(_ asset: AVAsset, start: Double, end: Double, source: PhotoItem) async throws {
        guard
            start < end
        else { throw CompressionError.unsupported }

        try await saveClips(asset, ranges: [start..<end], source: source)
    }

    @concurrent
    static func saveClips(_ asset: AVAsset, ranges: [Range<Double>], source: PhotoItem) async throws {
        guard
            !ranges.isEmpty
        else { throw CompressionError.unsupported }

        var files = [URL]()
        defer { for file in files { try? FileManager.default.removeItem(at: file) } }
        for range in ranges {
            try Task.checkCancellation()
            guard
                !range.isEmpty,
                range.lowerBound >= 0,
                range.upperBound <= source.asset.duration,
                let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality)
            else { throw CompressionError.unsupported }

            let url = URL.temporaryDirectory.appending(path: UUID().uuidString + ".mov")
            files.append(url)
            export.timeRange = CMTimeRange(start: CMTime(seconds: range.lowerBound, preferredTimescale: 600),
                                           end: CMTime(seconds: range.upperBound, preferredTimescale: 600))
            try await export.export(to: url, as: .mov)
        }

        // Saving all files in one Photos transaction also handles a cancelled system prompt.
        let outputs = files
        try checkCurrent(source)
        try await PHPhotoLibrary.shared().performChanges {
            for url in outputs {
                let request = PHAssetCreationRequest.forAsset()
                request.creationDate = source.asset.creationDate
                request.addResource(with: .video, fileURL: url, options: nil)
            }
        }
    }

    @concurrent
    static func saveFrame(_ asset: AVAsset, time: Double, source: PhotoItem) async throws {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = CMTime(seconds: 1.0 / 12, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = .zero
        let position = min(max(time, 0), max(0, source.asset.duration - 0.001))
        let image = try await generator.image(at: CMTime(seconds: position, preferredTimescale: 600)).image
        let output = NSMutableData()
        guard
            let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw CompressionError.unsupported }

        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.96] as CFDictionary)
        guard
            CGImageDestinationFinalize(destination)
        else { throw CompressionError.unsupported }

        let data = output as Data
        try checkCurrent(source)
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            request.creationDate = source.asset.creationDate
            request.addResource(with: .photo, data: data, options: nil)
        }
    }

    private static func checkCurrent(_ item: PhotoItem) throws {
        try Task.checkCancellation()
        guard
            let current = PHAsset.fetchAssets(withLocalIdentifiers: [item.id], options: nil).firstObject,
            current.modificationDate == item.asset.modificationDate
        else { throw CompressionError.changed }
    }

    @concurrent
    static func inspect(_ asset: AVAsset, duration: Double) async -> VideoHighlights? {
        guard
            duration > 0,
            duration.isFinite,
            let context = CGContext(data: nil, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 16,
                                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
            let data = context.data
        else { return nil }

        let count = Int(max(8, min(90, duration * 2)))
        let generator = AVAssetImageGenerator(asset: asset)
        generator.maximumSize = CGSize(width: 96, height: 96)
        generator.requestedTimeToleranceAfter = CMTime(seconds: duration / Double(count) * 0.25, preferredTimescale: 600)
        generator.requestedTimeToleranceBefore = generator.requestedTimeToleranceAfter
        var samples = [[UInt8]]()
        for index in 0..<count {
            if Task.isCancelled { return nil }
            let seconds = duration * (Double(index) + 0.5) / Double(count)
            let time = CMTime(seconds: seconds, preferredTimescale: 600)
            if let frame = try? await generator.image(at: time).image {
                context.draw(frame, in: CGRect(x: 0, y: 0, width: 16, height: 16))
                samples.append(Array(UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: 256)))
            } else {
                samples.append([])
            }
        }
        guard
            samples.contains(where: { !$0.isEmpty })
        else { return nil }

        return VideoHighlights(samples: samples, duration: duration)
    }

    @concurrent
    static func frames(_ asset: AVAsset, count: Int, width: CGFloat = 120) async -> [CGImage] {
        guard
            let duration = try? await asset.load(.duration).seconds,
            duration.isFinite,
            duration > 0
        else { return [] }

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: width, height: width)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.12, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = generator.requestedTimeToleranceBefore
        var frames: [CGImage] = []
        for index in 0..<count {
            if Task.isCancelled { break }
            let time = duration * (Double(index) + 0.5) / Double(count)
            if let image = try? await generator.image(at: CMTime(seconds: time, preferredTimescale: 600)).image {
                frames.append(image)
            }
        }
        return frames
    }
}
