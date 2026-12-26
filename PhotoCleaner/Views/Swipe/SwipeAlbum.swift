import Foundation
import Photos
import Synchronization

nonisolated struct SwipeAlbum: Identifiable, Sendable {

    /*
     MARK: - Properties
     */

    let id: String
    let title: String
    let isMember: Bool

    enum Destination: Sendable {
        case existing(String)
        case new(String)
    }

    private enum Failure: LocalizedError {
        case unavailable

        var errorDescription: String? {
            String(localized: "Couldn’t update this album. Check access in Photos and try again.")
        }
    }

    /*
     MARK: - Actions
     */

    @concurrent
    static func loadAlbums(for identifier: String) async throws -> [Self] {
        guard
            let asset = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject
        else { throw Failure.unavailable }

        let memberships = PHAssetCollection.fetchAssetCollectionsContaining(asset, with: .album, options: nil)
        let existing = Set((0..<memberships.count).map { memberships.object(at: $0).localIdentifier })
        let albums = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: nil)
        var result: [Self] = []
        for index in 0..<albums.count {
            try Task.checkCancellation()
            let album = albums.object(at: index)
            guard
                album.canPerform(.addContent),
                album.canPerform(.removeContent)
            else { continue }

            result.append(Self(id: album.localIdentifier, title: album.localizedTitle ?? String(localized: "Album"),
                               isMember: existing.contains(album.localIdentifier)))
        }
        return result.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    // Returning nil means the photo was in this album before this action.
    @concurrent
    static func add(_ item: PhotoItem, to destination: Destination) async throws -> String? {
        guard
            let asset = PHAsset.fetchAssets(withLocalIdentifiers: [item.id], options: nil).firstObject,
            asset.modificationDate == item.asset.modificationDate
        else { throw Failure.unavailable }

        let target: PHAssetCollection?
        let title: String
        switch destination {
        case .new(let name):
            target = nil
            title = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard
                !title.isEmpty
            else { throw Failure.unavailable }

        case .existing(let identifier):
            guard
                let album = getAlbum(identifier),
                album.canPerform(.addContent),
                album.canPerform(.removeContent)
            else { throw Failure.unavailable }

            if contains(asset, in: identifier) { return nil }
            target = album
            title = ""
        }
        let inserted = Mutex<String?>(nil)
        try Task.checkCancellation()
        try await PHPhotoLibrary.shared().performChanges {
            if let target {
                guard
                    let request = PHAssetCollectionChangeRequest(for: target)
                else { return }

                request.addAssets([asset] as NSArray)
                inserted.withLock { $0 = target.localIdentifier }
            } else {
                let request = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: title)
                request.addAssets([asset] as NSArray)
                inserted.withLock { $0 = request.placeholderForCreatedAssetCollection.localIdentifier }
            }
        }
        guard
            let identifier = inserted.withLock({ $0 }),
            contains(asset, in: identifier)
        else { throw Failure.unavailable }

        return identifier
    }

    // Even for a newly created album, undo only removes this one membership.
    @concurrent
    static func removeLink(for identifier: String, in albumID: String) async throws {
        guard
            let asset = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject,
            contains(asset, in: albumID)
        else { return }

        guard
            let album = getAlbum(albumID),
            album.canPerform(.removeContent)
        else { throw Failure.unavailable }

        let members = PHAsset.fetchAssets(in: album, options: nil)
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCollectionChangeRequest(for: album, assets: members)
            request?.removeAssets([asset] as NSArray)
        }
        if contains(asset, in: albumID) { throw Failure.unavailable }
    }

    /*
     MARK: - Helpers
     */

    private static func getAlbum(_ identifier: String) -> PHAssetCollection? {
        guard
            let album = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [identifier], options: nil).firstObject,
            album.assetCollectionType == .album,
            album.assetCollectionSubtype == .albumRegular
        else { return nil }

        return album
    }

    private static func contains(_ asset: PHAsset, in albumID: String) -> Bool {
        let albums = PHAssetCollection.fetchAssetCollectionsContaining(asset, with: .album, options: nil)
        return (0..<albums.count).contains { albums.object(at: $0).localIdentifier == albumID }
    }
}
