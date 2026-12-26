import CoreTransferable
import ImageIO
import Photos
import Synchronization
import UniformTypeIdentifiers

nonisolated enum ScreenshotStudio {

    /*
     MARK: - Properties
     */

    struct Export: Transferable {
        let data: Data
        let width: Int
        let height: Int

        static var transferRepresentation: some TransferRepresentation {
            DataRepresentation(exportedContentType: .png) { $0.data }
        }
    }

    /*
     MARK: - Actions
     */

    @concurrent
    static func prepare(_ items: [PhotoItem]) async throws -> ScreenshotLayout {
        var images = [CGImage]()
        // Limit decoded pixels across the entire selection before allocating
        // the export buffer. Never read the whole library into memory.
        let total = items.reduce(0.0) { $0 + Double($1.asset.pixelWidth) * Double($1.asset.pixelHeight) }
        let ratio = min(1, sqrt(18_000_000 / max(1, total)))
        for item in items {
            try Task.checkCancellation()
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = false
            options.version = .current
            let data = await MediaImageRequest<Data>().load { finishAction in
                PHImageManager.default().requestImageDataAndOrientation(for: item.asset, options: options) { data, _, _, _ in
                    finishAction(data)
                }
            }
            let size = min(4096, Int(Double(max(item.asset.pixelWidth, item.asset.pixelHeight)) * ratio))
            let parameters: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: size
            ]
            guard
                let data,
                let source = CGImageSourceCreateWithData(data as CFData, nil),
                let image = CGImageSourceCreateThumbnailAtIndex(source, 0, parameters as CFDictionary)
            else { throw CompressionError.unavailable }

            images.append(image)
        }
        return try ScreenshotLayout.suggest(images)
    }

    @concurrent
    static func export(_ pages: [ScreenshotLayout.Page]) async throws -> Export {
        let image = try await ScreenshotLayout.render(pages)
        let bytes = NSMutableData()
        guard
            let writer = CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil)
        else { throw ScreenshotLayout.Failure.invalid }

        CGImageDestinationAddImage(writer, image, nil)
        guard
            CGImageDestinationFinalize(writer)
        else { throw ScreenshotLayout.Failure.invalid }

        return Export(data: bytes as Data, width: image.width, height: image.height)
    }

    @concurrent
    static func save(_ export: Export) async throws -> PhotoItem {
        try Task.checkCancellation()
        try CompressionError.requireSpace(bytes: Int64(export.data.count), available: StorageSnapshot.read()?.free)
        let identifier = Mutex<String?>(nil)
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            request.addResource(with: .photo, data: export.data, options: nil)
            identifier.withLock { $0 = request.placeholderForCreatedAsset?.localIdentifier }
        }
        guard
            let saved = identifier.withLock({ $0 }),
            let copy = PHAsset.fetchAssets(withLocalIdentifiers: [saved], options: nil).firstObject,
            copy.mediaType == .image,
            copy.pixelWidth == export.width,
            copy.pixelHeight == export.height,
            try await MediaScan.localSize(of: PhotoItem(asset: copy, bytes: nil)) == Int64(export.data.count)
        else { throw CompressionError.verification }

        return PhotoItem(asset: copy, bytes: Int64(export.data.count))
    }
}
