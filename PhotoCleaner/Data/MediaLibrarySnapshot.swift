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
    static func fetch(restoreInterruptedScan: Bool = false, includeAlbums: Bool = true) async -> Self {
        let options = PHFetchOptions()
        options.includeAllBurstAssets = true
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let assets = PHAsset.fetchAssets(with: options)
        var items: [PhotoItem] = []
        items.reserveCapacity(assets.count)
        for index in 0..<assets.count {
            if Task.isCancelled { break }
            autoreleasepool {
                let asset = assets.object(at: index)
                if asset.mediaType == .image || asset.mediaType == .video {
                    items.append(PhotoItem(asset: asset, bytes: PhotoItem.getSize(asset)))
                }
            }
        }

        if restoreInterruptedScan {
            let versions = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0.asset.modificationDate ?? .distantPast) })
            if
                let records = try? await MediaScanCache.shared.read(versions: versions),
                !records.isEmpty
            {
                return make(items: items, scan: ScanResult(items: items, records: records, isPartial: true))
            }
        }
        return make(items: items, scan: loadSavedScan(for: items), includeAlbums: includeAlbums)
    }

    // Reuse the compact scan summary. A preview doesn't need the raw analysis
    // journal, which can contain image samples for the entire photo library.
    static func loadSavedScan(for items: [PhotoItem]) -> ScanResult? {
        guard
            !Task.isCancelled,
            let data = try? Data(contentsOf: file, options: .mappedIfSafe),
            let saved = try? JSONDecoder().decode(ScanResult.self, from: data),
            !Task.isCancelled
        else { return nil }

        return saved.refreshed(for: items)
    }

    @concurrent
    static func clearScan() async {
        try? FileManager.default.removeItem(at: file)
        await MediaScanCache.shared.clear()
    }

    @concurrent
    static func apply(scan: ScanResult, to items: [PhotoItem]) async throws -> Self {
        let snapshot = make(items: items, scan: scan)
        try Task.checkCancellation()
        try? JSONEncoder().encode(scan).write(to: file, options: .atomic)
        return snapshot
    }

    private static func make(items: [PhotoItem], scan: ScanResult?, includeAlbums: Bool = true) -> Self {
        let sized = items.map { item in
            PhotoItem(asset: item.asset, bytes: item.bytes ?? scan?.sizes[item.id])
        }
        let albums = Task.isCancelled || (!includeAlbums && PhotoProtection.load().albumIDs.isEmpty) ? [] : MediaCatalog.fetchAlbums(sized)
        return Self(
            items: sized,
            catalog: MediaCatalog(items: sized, albums: albums, scan: scan),
            scan: scan,
            storage: StorageSnapshot.read()
        )
    }
}
