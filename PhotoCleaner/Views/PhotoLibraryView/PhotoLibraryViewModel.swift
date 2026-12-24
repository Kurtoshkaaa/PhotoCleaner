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

    @Published private(set) var weekly = WeeklyReview()
    @Published private(set) var ledger = CleanupLedger.load() {
        didSet { ledger.save() }
    }
    private(set) var idsSessionMarked = Set<String>()
    @Published private(set) var photos: [PhotoItem] = []
    @Published private(set) var session = SwipeSession() {
        didSet {
            if session.idsMarked != oldValue.idsMarked {
                if hasLoadedSession {
                    idsSessionMarked.formUnion(session.idsMarked.subtracting(oldValue.idsMarked))
                    idsSessionMarked.formIntersection(session.idsMarked)
                }
                volumeMarked = MediaVolume(session.idsMarked.compactMap(getItem))
            }
            if session.idsMarked != oldValue.idsMarked || session.idsKept != oldValue.idsKept {
                updateSmartClean()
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
    @Published private(set) var scanSecondsRemaining: Int?
    @Published private(set) var scanCountProcessed = 0
    @Published private(set) var isScanPaused = UserDefaults.standard.bool(forKey: "photoCleanerPendingScan")
    @Published var isCloudScanEnabled = UserDefaults.standard.bool(forKey: "photoCleanerCloudScanEnabled") {
        didSet {
            UserDefaults.standard.set(isCloudScanEnabled, forKey: "photoCleanerCloudScanEnabled")
            if oldValue != isCloudScanEnabled { stopScan() }
        }
    }
    @Published var messageError: String?
    @Published var isProtectingFavorites = UserDefaults.standard.object(forKey: "protectFavorites") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(isProtectingFavorites, forKey: "protectFavorites")
            rebuildSession()
            updateSmartClean()
        }
    }

    private var sizesMeasured: [String: (date: Date?, bytes: Int64)] = [:]
    private let store = SwipeSessionStore()
    private var taskRefresh: Task<Void, Never>?
    private var taskSave: Task<Void, Never>?
    private var taskScan: Task<Void, Never>?
    private var shouldResumeScan = false
    private var isScanSuspended = false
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
    @Published private(set) var smartClean = SmartCleanPlan()
    private var taskSmartClean: Task<Void, Never>?

    /*
     MARK: - Init
     */

    override init() {
        super.init()
        PHPhotoLibrary.shared().register(self)
    }

    deinit {
        taskScan?.cancel()
        PHPhotoLibrary.shared().unregisterChangeObserver(self)
    }

    /*
     MARK: - Actions
     */

    func refresh() {
        isScanSuspended = false
        guard
            !isDeleting,
            !isFavoriting
        else { return }

        taskRefresh?.cancel()
        if scanProgress != nil {
            stopScan()
            shouldResumeScan = true
        }
        let interrupted = isScanPaused
        let priorScan = taskScan
        taskRefresh = Task { [weak self] in
            if interrupted { await priorScan?.value }
            let current = PHPhotoLibrary.authorizationStatus(for: .readWrite)
            let status = current == .notDetermined
                ? await PHPhotoLibrary.requestAuthorization(for: .readWrite)
                : current
            let hasAccess = status == .authorized || status == .limited
            let saved = self?.hasLoadedSession == false && hasAccess ? await self?.store.load() : nil
            let snapshot = hasAccess ? await MediaLibrarySnapshot.fetch(restoreInterruptedScan: interrupted) : nil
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
                if scanProgress != nil {
                    stopScan()
                    shouldResumeScan = true
                }
                apply(snapshot)
                scanCountProcessed = snapshot.scan?.versions.count ?? 0
                if photos.isEmpty {
                    resetScan()
                } else if shouldResumeScan {
                    startScan()
                }
            } else {
                resetScan()
                photos = []
                catalog = MediaCatalog()
                resetSmartClean()
                await MediaLibrarySnapshot.clearScan()
                guard
                    !Task.isCancelled
                else { return }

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

    func setGoal(_ bytes: Int64) {
        ledger.startGoal(bytes)
    }

    func recordCompression(_ bytes: Int64) {
        ledger.record(free: StorageSnapshot.read()?.free, removed: max(0, bytes), count: 1)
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

    func startTimedSession(_ identifiers: [String]) {
        session.start(.init(title: "60 Seconds", ids: identifiers, isQuick: false, isTimed: true))
    }

    func updateTimeRemaining(_ seconds: Double) {
        session.updateTimeRemaining(seconds)
    }

    func startCollection(_ title: String, items: [PhotoItem], titleKey: String? = nil) {
        let ids = items.filter { !isProtected($0) }.map(\.id)
        session.start(.init(title: title, ids: ids, isQuick: false, titleKey: titleKey))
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
            !item.isVideo || ledger.hasGoal,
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

    /*
     MARK: - Scan
     */

    func startScan() {
        guard
            !photos.isEmpty,
            !isScanSuspended,
            scanProgress == nil
        else { return }

        let source = photos
        let allowsCloud = isCloudScanEnabled
        let priorScan = taskScan
        shouldResumeScan = false
        isScanPaused = false
        UserDefaults.standard.set(true, forKey: "photoCleanerPendingScan")
        scanProgress = 0
        taskScan = Task { [weak self] in
            // A rapid pause/resume must wait for the last checkpoint to reach disk.
            await priorScan?.value
            do {
                try Task.checkCancellation()
                let result = try await MediaScan.analyze(source, allowsCloud: allowsCloud) { [weak self] update in
                    await self?.applyScanUpdate(update)
                }
                try Task.checkCancellation()
                let snapshot = try await MediaLibrarySnapshot.apply(scan: result, to: source)
                try Task.checkCancellation()
                guard
                    let self
                else { return }

                scanProgress = nil
                scanSecondsRemaining = nil
                taskScan = nil
                if result.isCurrent(for: photos) {
                    UserDefaults.standard.set(false, forKey: "photoCleanerPendingScan")
                    scanCountProcessed = source.count
                    apply(snapshot)
                } else {
                    isScanPaused = true
                    messageError = String(localized: "Your library changed during the scan. Resume to update the results.")
                }
            } catch {
                if !Task.isCancelled {
                    self?.stopScan()
                    self?.messageError = error.localizedDescription
                }
            }
        }
    }

    func stopScan() {
        shouldResumeScan = false
        guard
            scanProgress != nil
        else { return }

        taskScan?.cancel()
        scanProgress = nil
        scanSecondsRemaining = nil
        isScanPaused = true
    }

    func suspendScan() {
        isScanSuspended = true
        taskRefresh?.cancel()
        if scanProgress != nil {
            stopScan()
            shouldResumeScan = true
        }
    }

    private func resetScan() {
        stopScan()
        scan = nil
        scanCountProcessed = 0
        isScanPaused = false
        UserDefaults.standard.set(false, forKey: "photoCleanerPendingScan")
    }

    private func applyScanUpdate(_ update: MediaScanUpdate) async {
        guard
            !Task.isCancelled
        else { return }

        scanProgress = update.fraction
        scanSecondsRemaining = update.secondsRemaining
        scanCountProcessed = update.countProcessed
        guard
            let preview = update.preview
        else { return }

        let updated = await catalog.applyingPreview(preview)
        guard
            !Task.isCancelled
        else { return }

        catalog = updated
        scan = preview
        updateSmartClean()
    }

    /*
     MARK: - Cleanup
     */

    // Compare the exact preview the user accepted to a fresh Photos fetch.
    // A delayed Smart Clean update must never turn a lone screenshot into a duplicate.
    func queueForReview(_ photos: [PhotoItem], duplicateIDs: Set<String>) -> Bool {
        if photos.isEmpty { return duplicateIDs.isEmpty }
        let ids = Set(photos.map(\.id))
        guard
            hasLoadedSession,
            !isDeleting,
            !isFavoriting,
            ids.count == photos.count,
            let matches = session.getDuplicateMatches(
                for: duplicateIDs, removing: ids, groups: scan?.duplicates ?? [], versions: scan?.versions ?? [:]
            )
        else { return false }

        let current = fetchAssets(ids.union(matches.values.map(\.survivorID)))
        guard
            photos.allSatisfy({ photo in
                guard
                    let asset = current[photo.id],
                    let item = catalog.byID[photo.id],
                    !session.isReviewed(photo.id),
                    !isProtected(item),
                    !isProtectingFavorites || !asset.isFavorite,
                    asset.modificationDate == photo.asset.modificationDate,
                    asset.modificationDate == item.asset.modificationDate
                else { return false }

                return true
            }),
            matches.allSatisfy({ identifier, match in
                match.isCurrent(identifier) { getVersion(of: current[$0]) }
            })
        else {
            refresh()
            return false
        }

        session.queueForReview(ids, matches: matches)
        return true
    }

    func deleteMarkedPhotos(ids: Set<String>) async -> CleanupResult? {
        guard
            !isDeleting,
            !ids.isEmpty,
            ids == session.idsMarked
        else { return nil }

        let survivors = session.duplicateMatches?.values.map(\.survivorID) ?? []
        let current = fetchAssets(ids.union(survivors))
        let stale = session.getStaleCopies { getVersion(of: current[$0]) }
        // Never pass the extra assets fetched for verification to deleteAssets.
        let assets = ids.compactMap { current[$0] }
        guard
            stale.isEmpty,
            assets.count == ids.count,
            !isProtectingFavorites || !assets.contains(where: \.isFavorite)
        else {
            if !stale.isEmpty { session.clearStaleCopies(stale) }
            messageError = String(localized: "Your library changed. Please check the review list again.")
            refresh()
            return nil
        }

        let shouldResumeInterruptedScan = scanProgress != nil || shouldResumeScan
        stopScan()
        taskRefresh?.cancel()
        let before = StorageSnapshot.read()
        let volume = volumeMarked
        let kept = session.countKept
        isDeleting = true
        var hasAppliedSnapshot = false
        defer {
            isDeleting = false
            if !hasAppliedSnapshot {
                shouldResumeScan = shouldResumeInterruptedScan
                if !isScanSuspended { refresh() }
            }
        }

        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(assets as NSArray)
            }
            let snapshot = await MediaLibrarySnapshot.fetch()
            apply(snapshot)
            ledger.record(free: storage?.free, removed: volume.bytes, count: assets.count)
            hasAppliedSnapshot = true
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

    private func fetchAssets(_ ids: Set<String>) -> [String: PHAsset] {
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: Array(ids), options: nil)
        var current: [String: PHAsset] = [:]
        for index in 0..<assets.count {
            let asset = assets.object(at: index)
            current[asset.localIdentifier] = asset
        }
        return current
    }

    // Keep the scan's fallback for undated assets distinct from a missing asset.
    private func getVersion(of asset: PHAsset?) -> Date? {
        asset.map { $0.modificationDate ?? .distantPast }
    }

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
        if let storage {
            ledger.record(free: storage.free)
        }
        scan = snapshot.scan
        rebuildSession()
        volumeMarked = MediaVolume(session.idsMarked.compactMap(getItem))
        updateSmartClean()
    }

    private func resetSmartClean() {
        taskSmartClean?.cancel()
        smartClean = SmartCleanPlan()
        weekly = WeeklyReview()
        Task { await WeeklyReview().updateReminder() }
    }

    private func updateSmartClean() {
        taskSmartClean?.cancel()
        taskSmartClean = Task { [weak self] in
            // Coalesce rapid swipes and multiple catalog updates in the same frame.
            try? await Task.sleep(for: .milliseconds(150))
            guard
                !Task.isCancelled,
                let self
            else { return }

            let plan = await SmartCleanPlan.prepare(
                catalog: catalog,
                keeping: session.idsKept,
                marked: session.idsMarked,
                protectFavorites: isProtectingFavorites
            )
            guard
                !Task.isCancelled
            else { return }

            smartClean = plan
            let report = await WeeklyReview.prepare(catalog: catalog, session: session, shouldProtect: isProtectingFavorites)
            guard
                !Task.isCancelled
            else { return }

            weekly = report
            if UserDefaults.standard.bool(forKey: WeeklyReview.key) {
                await report.updateReminder()
            }
        }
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

    func updateWidgetGoal() {
        publishWidget(session.progress.today)
    }

    private func publishWidget(_ count: Int) {
        guard
            let bundle = Bundle.main.bundleIdentifier,
            let defaults = UserDefaults(suiteName: "group.\(bundle)")
        else { return }

        let goal = UserDefaults.standard.object(forKey: "dailyReviewGoal") as? Int ?? 20
        let previous = defaults.object(forKey: "updated") as? Date
        if
            let previous,
            Calendar.current.isDateInToday(previous),
            defaults.integer(forKey: "goal") == goal,
            defaults.integer(forKey: "reviewed") == count
        {
            return
        }
        defaults.set(goal, forKey: "goal")
        defaults.set(count, forKey: "reviewed")
        defaults.set(Date.now, forKey: "updated")
        WidgetCenter.shared.reloadTimelines(ofKind: "QuickCleanProgress")
    }
}

extension PhotosLibraryViewModel: PHPhotoLibraryChangeObserver {
    nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor [weak self] in
            if self?.isScanSuspended == false { self?.refresh() }
        }
    }
}
