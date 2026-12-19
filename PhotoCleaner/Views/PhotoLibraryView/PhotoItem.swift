import Photos

nonisolated struct PhotoItem: Identifiable {

    /*
     MARK: - Properties
     */

    let asset: PHAsset

    var id: String {
        asset.localIdentifier
    }

    var dateTitle: String {
        asset.creationDate?.formatted(date: .abbreviated, time: .omitted) ?? String(localized: "Unknown date")
    }

    var resolutionTitle: String {
        "\(asset.pixelWidth) × \(asset.pixelHeight)"
    }
}
