import AVFoundation
import Foundation
import Photos
import Synchronization

nonisolated struct CompressionReceipt: Sendable {

    /*
     MARK: - Properties
     */

    let identifier: String
    let version: Date?
    let isVerified: Bool
}

nonisolated enum CompressionLibrary {

    /*
     MARK: - Local preview
     */

    @concurrent
    static func canCompress(_ item: PhotoItem) async -> Bool {
        !Task.isCancelled && CompressionEligibility.allows(item.asset)
    }

    @concurrent
    static func preview(
        item: PhotoItem, recipe: CompressionRecipe, progressAction: @Sendable @escaping (Double) async -> Void
    ) async throws -> CompressionOutput {
        let original = try original(for: item)
        let manager = PHImageManager.default()
        if original.mediaType == .video {
            let options = PHVideoRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = false
            options.version = .current
            let video = await MediaImageRequest<(AVAsset, AVAudioMix?)>().load { finishAction in
                manager.requestAVAsset(forVideo: original, options: options) { asset, mix, _ in
                    finishAction(asset.map { ($0, mix) })
                }
            }
            try Task.checkCancellation()
            guard
                let (asset, mix) = video
            else { throw CompressionError.unavailable }

            var bytes = item.bytes
            if let movie = asset as? AVURLAsset {
                if let size = try? movie.url.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                    bytes = Int64(size)
                }
            }
            if bytes == nil { bytes = try await MediaScan.localSize(of: item) }
            guard
                let bytes,
                bytes > 0
            else { throw CompressionError.unavailable }

            return try await CompressionEncoder.video(
                asset: asset, audioMix: mix, bytesOriginal: bytes, recipe: recipe, progressAction: progressAction
            )
        }

        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.version = .current
        options.isNetworkAccessAllowed = false
        let data = await MediaImageRequest<Data>().load { finishAction in
            manager.requestImageDataAndOrientation(for: original, options: options) { data, _, _, _ in
                finishAction(data)
            }
        }
        try Task.checkCancellation()
        guard
            let data
        else { throw CompressionError.unavailable }

        return try CompressionEncoder.photo(data: data, recipe: recipe)
    }

    /*
     MARK: - Save and verify
     */

    @concurrent
    static func save(_ output: CompressionOutput, for item: PhotoItem) async throws -> CompressionReceipt {
        let source = try original(for: item)
        guard
            output.savings > 0
        else { throw CompressionError.unsupported }

        let identifier = Mutex<String?>(nil)
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            request.creationDate = source.creationDate
            request.location = source.location
            request.addResource(with: item.isVideo ? .video : .photo, fileURL: output.file, options: nil)
            identifier.withLock { $0 = request.placeholderForCreatedAsset?.localIdentifier }
        }

        let saved = identifier.withLock { $0 }
        guard
            let saved,
            let copy = asset(saved),
            copy.localIdentifier != item.id,
            copy.mediaType == source.mediaType,
            copy.pixelWidth > 0,
            copy.pixelHeight > 0,
            !item.isVideo || abs(copy.duration - source.duration) < 0.5
        else { return CompressionReceipt(identifier: saved ?? "", version: nil, isVerified: false) }

        let bytes = try? await MediaScan.localSize(of: PhotoItem(asset: copy, bytes: nil))
        return CompressionReceipt(
            identifier: saved, version: copy.modificationDate,
            isVerified: bytes == output.bytesCompressed
        )
    }

    // A separate transaction, only following explicit confirmation. Check both
    // identities again in case Photos changed while the user was comparing.
    @concurrent
    static func removeOriginal(_ item: PhotoItem, after receipt: CompressionReceipt) async throws {
        guard
            await PhotoProtection.allowsRemoval([item.id])
        else { throw CompressionError.protected }

        let source = try original(for: item)
        guard
            source.canPerform(.delete)
        else { throw CompressionError.protected }

        guard
            receipt.isVerified,
            receipt.identifier != item.id,
            let copy = asset(receipt.identifier),
            copy.modificationDate == receipt.version,
            copy.mediaType == source.mediaType
        else { throw CompressionError.verification }

        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets([source] as NSArray)
        }
    }

    /*
     MARK: - Helpers
     */

    private static func original(for item: PhotoItem) throws -> PHAsset {
        guard
            let original = asset(item.id),
            original.modificationDate == item.asset.modificationDate,
            original.mediaType == item.asset.mediaType
        else { throw CompressionError.changed }

        guard
            CompressionEligibility.allows(original)
        else { throw CompressionError.protected }

        return original
    }

    private static func asset(_ identifier: String) -> PHAsset? {
        PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject
    }
}
