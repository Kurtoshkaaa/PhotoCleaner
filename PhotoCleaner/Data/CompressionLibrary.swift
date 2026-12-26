import AVFoundation
import CoreLocation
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
    let shouldKeepLocation: Bool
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
        try CompressionError.requireSpace(bytes: 1, available: StorageSnapshot.read()?.free)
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
    static func save(_ output: CompressionOutput, for item: PhotoItem, shouldKeepLocation: Bool) async throws -> CompressionReceipt {
        let source = try original(for: item)
        guard
            output.savings > 0
        else { throw CompressionError.unsupported }

        try CompressionError.requireSpace(bytes: output.bytesCompressed, available: StorageSnapshot.read()?.free)
        let albums = getAlbums(for: source)
        let identifier = Mutex<String?>(nil)
        try Task.checkCancellation()
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            request.creationDate = source.creationDate
            request.location = shouldKeepLocation ? source.location : nil
            request.isFavorite = source.isFavorite
            request.addResource(with: item.isVideo ? .video : .photo, fileURL: output.file, options: nil)
            guard
                let placeholder = request.placeholderForCreatedAsset
            else { return }

            identifier.withLock { $0 = placeholder.localIdentifier }
            for album in albums {
                PHAssetCollectionChangeRequest(for: album)?.addAssets([placeholder] as NSArray)
            }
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
        else {
            return CompressionReceipt(identifier: saved ?? "", version: nil, isVerified: false, shouldKeepLocation: shouldKeepLocation)
        }

        let bytes = try? await MediaScan.localSize(of: PhotoItem(asset: copy, bytes: nil))
        return CompressionReceipt(
            identifier: saved, version: copy.modificationDate,
            isVerified: bytes == output.bytesCompressed && verifyMetadata(source, copy: copy, shouldKeepLocation: shouldKeepLocation),
            shouldKeepLocation: shouldKeepLocation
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
            !source.isFavorite,
            source.canPerform(.delete)
        else { throw CompressionError.protected }

        guard
            receipt.isVerified,
            receipt.identifier != item.id,
            let copy = asset(receipt.identifier),
            copy.modificationDate == receipt.version,
            copy.mediaType == source.mediaType,
            verifyMetadata(source, copy: copy, shouldKeepLocation: receipt.shouldKeepLocation)
        else { throw CompressionError.verification }

        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets([source] as NSArray)
        }
    }

    /*
     MARK: - Helpers
     */

    private static func getAlbums(for asset: PHAsset) -> [PHAssetCollection] {
        let memberships = PHAssetCollection.fetchAssetCollectionsContaining(asset, with: .album, options: nil)
        return (0..<memberships.count).map { memberships.object(at: $0) }.filter {
            $0.assetCollectionSubtype == .albumRegular && $0.canPerform(.addContent)
        }
    }

    private static func verifyMetadata(_ source: PHAsset, copy: PHAsset, shouldKeepLocation: Bool) -> Bool {
        // Limited access can hide album membership. Keep both in that case.
        guard
            PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized,
            source.isFavorite == copy.isFavorite,
            Set(getAlbums(for: source).map(\.localIdentifier)).isSubset(of: getAlbums(for: copy).map(\.localIdentifier))
        else { return false }

        if let date = source.creationDate {
            guard
                let dateCopy = copy.creationDate,
                abs(dateCopy.timeIntervalSince(date)) <= 1
            else { return false }

        }
        if
            shouldKeepLocation,
            let location = source.location
        {
            guard
                let locationCopy = copy.location
            else { return false }

            return location.distance(from: locationCopy) <= 5
        }
        return copy.location == nil
    }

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
