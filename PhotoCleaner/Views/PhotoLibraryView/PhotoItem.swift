import Foundation
import Photos

nonisolated struct PhotoItem: Identifiable {

    /*
     MARK: - Properties
     */

    let asset: PHAsset
    var bytes: Int64?

    var id: String { asset.localIdentifier }
    var isVideo: Bool { asset.mediaType == .video }
    var isScreenshot: Bool { asset.mediaSubtypes.contains(.photoScreenshot) }
    var isLive: Bool { asset.mediaSubtypes.contains(.photoLive) }
    var isRecording: Bool { asset.mediaSubtypes.contains(.videoScreenRecording) }
    var isFavorite: Bool { asset.isFavorite }

    var dateTitle: String {
        asset.creationDate?.formatted(date: .abbreviated, time: .omitted) ?? String(localized: "Unknown date")
    }

    var resolutionTitle: String {
        "\(asset.pixelWidth) × \(asset.pixelHeight)"
    }

    var durationTitle: String {
        Duration.seconds(asset.duration.rounded()).formatted(.time(pattern: .minuteSecond))
    }

    var detailTitle: String {
        [resolutionTitle, bytes?.fileSizeTitle, isVideo ? durationTitle : nil].compactMap { $0 }.joined(separator: " · ")
    }

    /*
     MARK: - Helpers
     */

    static func getSize(_ asset: PHAsset) -> Int64? {
        if #available(iOS 27, *) {
            let resources = PHAssetResource.assetResources(for: asset)
            let sizes = resources.compactMap(\.dataSize)
            if
                !sizes.isEmpty,
                sizes.count == resources.count
            {
                return Int64(sizes.reduce(0, +))
            }
        }
        return nil
    }
}
