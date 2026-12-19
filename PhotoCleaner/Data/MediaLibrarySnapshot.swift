import Foundation
import Photos

nonisolated struct MediaLibrarySnapshot {

    /*
     MARK: - Properties
     */

    let items: [PhotoItem]
    let catalog: MediaCatalog
    let scan: ScanResult?
    let storage: StorageSnapshot?

    private static let file = URL.cachesDirectory.appending(path: "CollectionScan.json")

    /*
     MARK: - Actions
     */

    @concurrent
    static func fetch() async -> Self {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let assets = PHAsset.fetchAssets(with: options)
        var items: [PhotoItem] = []
        items.reserveCapacity(assets.count)
        for index in 0..<assets.count {
            if Task.isCancelled { break }
            let asset = assets.object(at: index)
            if asset.mediaType == .image || asset.mediaType == .video {
                items.append(PhotoItem(asset: asset, bytes: PhotoItem.getSize(asset)))
            }
        }

        let saved = try? JSONDecoder().decode(ScanResult.self, from: Data(contentsOf: file))
        return make(items: items, scan: saved?.refreshed(for: items))
    }

    @concurrent
    static func apply(scan: ScanResult, to items: [PhotoItem]) async throws -> Self {
        let snapshot = make(items: items, scan: scan)
        try Task.checkCancellation()
        try? JSONEncoder().encode(scan).write(to: file, options: .atomic)
        return snapshot
    }

    private static func make(items: [PhotoItem], scan: ScanResult?) -> Self {
        let sized = items.map { item in
            PhotoItem(asset: item.asset, bytes: item.bytes ?? scan?.sizes[item.id])
        }
        let albums = Task.isCancelled ? [] : MediaCatalog.fetchAlbums(sized)
        return Self(
            items: sized,
            catalog: MediaCatalog(items: sized, albums: albums, scan: scan),
            scan: scan,
            storage: StorageSnapshot.read()
        )
    }
}
