import Photos
import Combine
import Foundation
import WidgetKit

struct CleanupResult {
    let count: Int
    let kept: Int
    let volume: MediaVolume
    let before: StorageSnapshot?
    let after: StorageSnapshot?
}

@MainActor
final class PhotosLibraryViewModel: NSObject, ObservableObject {

    /*
     MARK: - Properties
     */

    @Published private(set) var photos: [PhotoItem] = []
    @Published private(set) var session = SwipeSession() {
        didSet {
            if session.idsMarked != oldValue.idsMarked {
                volumeMarked = MediaVolume(session.idsMarked.compactMap(getItem))
            }
            saveProgress()
        }
    }
    @Published private(set) var status: PHAuthorizationStatus = .notDetermined
    @Published private(set) var isLoading = true
    @Published private(set) var isDeleting = false
    @Published private(set) var isFavoriting = false
    @Published private(set) var storage: StorageSnapshot?
    @Published private(set) var catalog = MediaCatalog()
    @Published private(set) var scan: ScanResult?
    @Published private(set) var scanProgress: Double?
    @Published var messageError: String?
    @Published var isProtectingFavorites = UserDefaults.standard.object(forKey: "protectFavorites") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(isProtectingFavorites, forKey: "protectFavorites")
            rebuildSession()
        }
    }

    private var sizesMeasured: [String: (date: Date?, bytes: Int64)] = [:]
    private let store = SwipeSessionStore()
    private var taskRefresh: Task<Void, Never>?
    private var taskSave: Task<Void, Never>?
    private var taskScan: Task<Void, Never>?
    private var hasLoadedSession = false

    var photosVisible: [PhotoItem] {
        session.idsVisible.compactMap(getItem)
    }

    var photosMarked: [PhotoItem] {
        session.idsMarked.compactMap(getItem).sorted {
            catalog.positions[$0.id, default: 0] < catalog.positions[$1.id, default: 0]
        }
    }

    private(set) var volumeMarked = MediaVolume([])

    /*
     MARK: - Init
     */

    override init() {
        super.init()
        PHPhotoLibrary.shared().register(self)
    }

    deinit {
        PHPhotoLibrary.shared().unregisterChangeObserver(self)
    }

    /*
     MARK: - Actions
     */

    func refresh() {
        guard
            !isDeleting,
            !isFavoriting
        else { return }

        taskRefresh?.cancel()
        taskRefresh = Task { [weak self] in
            let current = PHPhotoLibrary.authorizationStatus(for: .readWrite)
            let status = current == .notDetermined
                ? await PHPhotoLibrary.requestAuthorization(for: .readWrite)
                : current
            let hasAccess = status == .authorized || status == .limited
            let saved = self?.hasLoadedSession == false && hasAccess ? await self?.store.load() : nil
            let snapshot = hasAccess ? await MediaLibrarySnapshot.fetch() : nil
            guard
                !Task.isCancelled,
                let self
            else { return }

            self.status = status
            if let snapshot {
                if !hasLoadedSession {
                    if let saved { session = saved }
                    hasLoadedSession = true
                }
                apply(snapshot)
            } else {
                stopScan()
                photos = []
                catalog = MediaCatalog()
                scan = nil
            }
            isLoading = false
            saveProgress()
        }
    }

    func saveProgress(shouldDelay: Bool = true) {
        guard
            !isLoading,
            hasLoadedSession
        else { return }

        taskSave?.cancel()
        taskSave = Task { [weak self] in
            if shouldDelay {
                try? await Task.sleep(for: .milliseconds(400))
            }
            guard
                !Task.isCancelled,
                let self
            else { return }

            let snapshot = session
            await store.save(snapshot)
            guard
                !Task.isCancelled
            else { return }

            publishWidget(snapshot.progress.today)
        }
    }

    func startQuick() {
        let ids = session.nextQuick
        guard
            !ids.isEmpty
        else { return }

        if
            session.isQuick,
            ids == session.batch?.ids
        {
            return
        }
        session.start(.init(title: "Quick Clean", ids: ids, isQuick: true))
    }

    func startCollection(_ title: String, items: [PhotoItem]) {
        let ids = items.filter { !isProtected($0) }.map(\.id)
        session.start(.init(title: title, ids: ids, isQuick: false))
    }

    func showAll() {
        session.start(nil)
    }

    func isProtected(_ item: PhotoItem) -> Bool {
        isProtectingFavorites && item.isFavorite
    }

    func swipe(_ id: String, decision: SwipeSession.Decision) {
        session.swipe(id, decision: decision)
    }

    func skip(_ id: String) {
        session.skip(id)
    }

    func review(_ selection: Set<String>, decision: SwipeSession.Decision) {
        session.review(selection, decision: decision)
    }

    func undo() { session.undo() }
    func startOver() { session.startOver() }

    func favorite(_ item: PhotoItem) {
        guard
            !isFavoriting,
            !isDeleting
        else { return }

        if item.isFavorite {
            swipe(item.id, decision: .keep)
            return
        }
        taskRefresh?.cancel()
        isFavoriting = true
        Task {
            defer {
                isFavoriting = false
                refresh()
            }
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest(for: item.asset).isFavorite = true
                }
                session.review([item.id], decision: .keep)
            } catch let error as PHPhotosError where error.code == .userCancelled {
                return
            } catch {
                messageError = error.localizedDescription
            }
        }
    }

    func getItem(_ identifier: String) -> PhotoItem? {
        guard
            var item = catalog.byID[identifier]
        else { return nil }

        item.bytes = item.bytes ?? sizesMeasured[identifier]?.bytes
        return item
    }

    func measureIfNeeded(_ item: PhotoItem) async {
        guard
            item.bytes == nil,
            sizesMeasured[item.id] == nil,
            !item.isVideo,
            scanProgress == nil,
            let bytes = try? await MediaScan.localSize(of: item),
            !Task.isCancelled,
            let current = catalog.byID[item.id],
            current.asset.modificationDate == item.asset.modificationDate
        else { return }

        objectWillChange.send()
        sizesMeasured[item.id] = (item.asset.modificationDate, bytes)
        if session.idsMarked.contains(item.id) {
            volumeMarked = MediaVolume(session.idsMarked.compactMap(getItem))
        }
    }

    func startScan() {
        guard
            !photos.isEmpty,
            scanProgress == nil
        else { return }

        let source = photos
        scanProgress = 0
        taskScan = Task { [weak self] in
            do {
                let result = try await MediaScan.analyze(source) { [weak self] progress in
                    if !Task.isCancelled { self?.scanProgress = progress }
                }
                let snapshot = try await MediaLibrarySnapshot.apply(scan: result, to: source)
                try Task.checkCancellation()
                guard
                    let self
                else { return }

                scanProgress = nil
                if result.isCurrent(for: photos) {
                    apply(snapshot)
                } else {
                    messageError = "Your library changed during the scan. Scan again for updated groups."
                }
            } catch {
                if !Task.isCancelled {
                    self?.scanProgress = nil
                    self?.messageError = error.localizedDescription
                }
            }
        }
    }

    func stopScan() {
        taskScan?.cancel()
        scanProgress = nil
    }

    func deleteMarkedPhotos(ids: Set<String>) async -> CleanupResult? {
        guard
            !isDeleting,
            !ids.isEmpty,
            ids == session.idsMarked
        else { return nil }

        let current = PHAsset.fetchAssets(withLocalIdentifiers: Array(ids), options: nil)
        let assets = (0..<current.count).map { current.object(at: $0) }
        guard
            assets.count == ids.count,
            !isProtectingFavorites || !assets.contains(where: \.isFavorite)
        else {
            messageError = "Your library changed. Please check the review list again."
            refresh()
            return nil
        }

        stopScan()
        taskRefresh?.cancel()
        let before = StorageSnapshot.read()
        let volume = volumeMarked
        let kept = session.idsKept.count
        isDeleting = true
        defer { isDeleting = false }

        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(assets as NSArray)
            }
            let snapshot = await MediaLibrarySnapshot.fetch()
            apply(snapshot)
            return CleanupResult(count: assets.count, kept: kept, volume: volume, before: before, after: storage)
        } catch let error as PHPhotosError where error.code == .userCancelled {
            return nil
        } catch {
            messageError = error.localizedDescription
            return nil
        }
    }

    /*
     MARK: - Helpers
     */

    private func apply(_ snapshot: MediaLibrarySnapshot) {
        catalog = snapshot.catalog
        photos = snapshot.items
        sizesMeasured = sizesMeasured.filter { identifier, measured in
            guard
                let item = catalog.byID[identifier],
                item.bytes == nil
            else { return false }

            return measured.date == item.asset.modificationDate
        }
        storage = snapshot.storage
        scan = snapshot.scan
        rebuildSession()
        volumeMarked = MediaVolume(session.idsMarked.compactMap(getItem))
    }

    private func rebuildSession() {
        guard
            hasLoadedSession,
            status == .authorized || status == .limited
        else { return }

        let protected = isProtectingFavorites ? catalog.collections[.favorites, default: []].map(\.id) : []
        session.updatePhotos(catalog.collections[.photos, default: []].map(\.id),
                             all: Set(catalog.byID.keys), protected: Set(protected))
    }

    private func publishWidget(_ count: Int) {
        guard
            let bundle = Bundle.main.bundleIdentifier,
            let defaults = UserDefaults(suiteName: "group.\(bundle)")
        else { return }

        let previous = defaults.object(forKey: "updated") as? Date
        if
            let previous,
            Calendar.current.isDateInToday(previous),
            defaults.integer(forKey: "reviewed") == count
        {
            return
        }
        defaults.set(count, forKey: "reviewed")
        defaults.set(Date.now, forKey: "updated")
        WidgetCenter.shared.reloadTimelines(ofKind: "QuickCleanProgress")
    }
}

extension PhotosLibraryViewModel: PHPhotoLibraryChangeObserver {
    nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor [weak self] in
            self?.refresh()
        }
    }
}
