import Foundation
import Photos
import UniformTypeIdentifiers

nonisolated struct PhotoProtection: Codable, Equatable {

    /*
     MARK: - Properties
     */

    var albumIDs = Set<String>()
    var categories: Set<String>?
    var isLiveEnabled = false
    var isRawEnabled = false
    var isRecentEnabled = false
    var isDocumentEnabled = false

    static let key = "photoProtection"

    /*
     MARK: - Helpers
     */

    static func load() -> Self {
        guard
            let data = UserDefaults.standard.data(forKey: key),
            let rules = try? JSONDecoder().decode(Self.self, from: data)
        else { return Self() }

        return rules
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }

    func protects(_ asset: PHAsset, since cutoff: Date) -> Bool {
        if isLiveEnabled && asset.mediaSubtypes.contains(.photoLive) { return true }
        if isRecentEnabled && (asset.creationDate ?? .distantPast) >= cutoff { return true }
        return isRawEnabled && asset.mediaType == .image &&
            PHAssetResource.assetResources(for: asset).contains { $0.contentType.conforms(to: .rawImage) }
    }

    // Refresh membership immediately before a destructive Photos transaction.
    @concurrent
    static func allowsRemoval(_ ids: Set<String>) async -> Bool {
        let rules = load()
        let cutoff = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? .now
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: Array(ids), options: nil)
        guard
            assets.count == ids.count
        else { return false }

        for index in 0..<assets.count {
            let asset = assets.object(at: index)
            if rules.protects(asset, since: cutoff) { return false }
            if !rules.albumIDs.isEmpty {
                let albums = PHAssetCollection.fetchAssetCollectionsContaining(asset, with: .album, options: nil)
                for position in 0..<albums.count where rules.albumIDs.contains(albums.object(at: position).localIdentifier) {
                    return false
                }
            }
        }
        return !Task.isCancelled && rules == load()
    }
}
