import Photos
import UniformTypeIdentifiers

nonisolated enum CompressionEligibility {

    /*
     MARK: - Helpers
     */

    static func allows(_ asset: PHAsset) -> Bool {
        guard
            !asset.isFavorite,
            asset.burstIdentifier == nil
        else { return false }

        let resources = PHAssetResource.assetResources(for: asset)
        return allows(
            asset.mediaType,
            subtypes: asset.mediaSubtypes,
            resources: resources.map(\.type),
            hasRawImage: resources.contains { $0.contentType.conforms(to: .rawImage) }
        )
    }

    // A flattened JPEG or MP4 must never replace a pair, an edit stack or
    // a capture with depth, motion or other data the encoder cannot retain.
    static func allows(
        _ type: PHAssetMediaType, subtypes: PHAssetMediaSubtype,
        resources: [PHAssetResourceType], hasRawImage: Bool
    ) -> Bool {
        let protected: PHAssetMediaSubtype = [
            .photoLive, .photoDepthEffect, .photoAnimation, .spatialMedia, .videoCinematic, .videoHighFrameRate
        ]
        guard
            subtypes.isDisjoint(with: protected),
            !hasRawImage
        else { return false }

        switch type {
        case .image: return resources == [.photo]
        case .video: return resources == [.video]
        default: return false
        }
    }

    static func markedIdentifiers(original: String, copy: String, in marked: Set<String>) -> Set<String> {
        marked.intersection([original, copy])
    }
}
