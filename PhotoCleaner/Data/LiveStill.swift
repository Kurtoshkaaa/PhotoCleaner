import AVFoundation
import ImageIO
import Photos
import Synchronization
import UniformTypeIdentifiers

nonisolated enum LiveStill {

    /*
     MARK: - Properties
     */

    struct Preview {
        let movie: URL
        let main: Data
        let frames: [CGImage]
        let indexBest: Int?
        let originalSize: Int64

        func discard() { try? FileManager.default.removeItem(at: movie) }
    }

    struct Copy {
        let id: String
        let version: Date?
        let savings: Int64
    }

    /*
     MARK: - Actions
     */

    @concurrent
    static func load(_ item: PhotoItem) async throws -> Preview {
        let resources = PHAssetResource.assetResources(for: item.asset)
        guard
            let paired = resources.first(where: { $0.type == .fullSizePairedVideo }) ?? resources.first(where: { $0.type == .pairedVideo }),
            let image = await MediaImageRequest<Data>().load({ finish in
                let options = PHImageRequestOptions()
                options.deliveryMode = .highQualityFormat
                options.isNetworkAccessAllowed = false
                return PHImageManager.default().requestImageDataAndOrientation(for: item.asset, options: options) { data, _, _, _ in finish(data) }
            })
        else { throw CompressionError.unavailable }

        let url = URL.temporaryDirectory.appending(path: UUID().uuidString + ".mov")
        do {
            try await PHAssetResourceManager.default().writeData(for: paired, toFile: url, options: nil)
            try Task.checkCancellation()
            let movie = AVURLAsset(url: url)
            let generator = getGenerator(movie)
            generator.maximumSize = CGSize(width: 480, height: 480)
            let duration = try await movie.load(.duration).seconds
            guard
                duration.isFinite,
                duration > 0
            else { throw CompressionError.unavailable }

            var frames = [CGImage]()
            for index in 0..<12 {
                try Task.checkCancellation()
                let time = getTime(index, duration: duration)
                guard
                    let frame = try? await generator.image(at: time).image
                else {
                    frames = []
                    break
                }

                frames.append(frame)
            }
            let scores = frames.map(FrameSharpness.measure)
            let best = scores.indices.filter { scores[$0] > 1 }.max { scores[$0] < scores[$1] }
            let size = try await MediaScan.localSize(of: item) ?? 0
            return Preview(movie: url, main: image, frames: frames, indexBest: best, originalSize: size)
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }

    @concurrent
    static func encode(_ preview: Preview, index: Int?) async throws -> Data {
        if let index {
            let movie = AVURLAsset(url: preview.movie)
            let generator = getGenerator(movie)
            let duration = try await movie.load(.duration).seconds
            let time = getTime(index, duration: duration)
            let frame = try await generator.image(at: time).image
            let output = NSMutableData()
            guard
                let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil)
            else { throw CompressionError.unsupported }

            CGImageDestinationAddImage(destination, frame, [kCGImageDestinationLossyCompressionQuality: 0.95] as CFDictionary)
            guard
                CGImageDestinationFinalize(destination)
            else { throw CompressionError.unsupported }

            return output as Data
        }
        return preview.main
    }

    @concurrent
    static func save(_ preview: Preview, data: Data, item: PhotoItem) async throws -> Copy {
        guard
            let original = PHAsset.fetchAssets(withLocalIdentifiers: [item.id], options: nil).firstObject,
            original.modificationDate == item.asset.modificationDate
        else { throw CompressionError.changed }

        try CompressionError.requireSpace(bytes: Int64(data.count), available: StorageSnapshot.read()?.free)
        let id = Mutex<String?>(nil)
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            request.creationDate = item.asset.creationDate
            request.location = item.asset.location
            request.addResource(with: .photo, data: data, options: nil)
            id.withLock { $0 = request.placeholderForCreatedAsset?.localIdentifier }
        }
        guard
            let identifier = id.withLock({ $0 }),
            let copy = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject,
            copy.mediaType == .image,
            !copy.mediaSubtypes.contains(.photoLive),
            copy.pixelWidth > 0,
            copy.pixelHeight > 0,
            try await MediaScan.localSize(of: PhotoItem(asset: copy, bytes: nil)) == Int64(data.count)
        else { throw CompressionError.verification }

        return Copy(id: identifier, version: copy.modificationDate, savings: max(0, preview.originalSize - Int64(data.count)))
    }

    static func getTime(_ index: Int, duration: Double) -> CMTime {
        CMTime(seconds: duration * (Double(index) + 0.5) / 12, preferredTimescale: 600)
    }

    private static func getGenerator(_ movie: AVAsset) -> AVAssetImageGenerator {
        let generator = AVAssetImageGenerator(asset: movie)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        return generator
    }

    @concurrent
    static func remove(_ original: PhotoItem, keeping copy: Copy) async throws {
        guard
            await PhotoProtection.allowsRemoval([original.id]),
            let asset = PHAsset.fetchAssets(withLocalIdentifiers: [original.id], options: nil).firstObject,
            asset.modificationDate == original.asset.modificationDate,
            asset.mediaSubtypes.contains(.photoLive),
            !asset.isFavorite,
            asset.canPerform(.delete),
            copy.id != original.id,
            let saved = PHAsset.fetchAssets(withLocalIdentifiers: [copy.id], options: nil).firstObject,
            saved.modificationDate == copy.version
        else { throw CompressionError.protected }

        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets([asset] as NSArray)
        }
    }
}
