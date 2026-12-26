import Photos
import Combine
import Foundation
import WidgetKit
import UIKit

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

    private var memoryTask: Task<Void, Never>?
    private let scanActivity = CleaningActivity()
    @Published private(set) var notice: String?
    private var taskNotice: Task<Void, Never>?

    @Published private(set) var challenge: DailyChallenge?
    @Published private(set) var weekly = WeeklyReview()
    @Published private(set) var additions = NewMediaBatch()
    @Published private(set) var ledger = CleanupLedger.load() {
        didSet { ledger.save() }
    }
    var idsSessionMarked: Set<String> { session.idsSessionMarked }
    private(set) var reviewRevision = UUID()
    @Published private(set) var photos: [PhotoItem] = []
    // Publish a token instead of copying every previously reviewed ID on each swipe.
    private var revisionSelection = 0
    private var revisionMarked = 0
    @Published private(set) var sessionRevision = 0
    private(set) var session = SwipeSession() {
        didSet {
            if revisionMarked != session.revisionMarked {
                revisionMarked = session.revisionMarked
                reviewRevision = UUID()
                if UserDefaults.standard.bool(forKey: WidgetSnapshot.memoryKey) { updateMemoryWidget() }
                updateMarkedVolume()
            }
            if revisionSelection != session.revisionSelection {
                revisionSelection = session.revisionSelection
                updateSmartClean()
            }
            saveProgress()
            sessionRevision &+= 1
        }
    }
    @Published private(set) var status: PHAuthorizationStatus = .notDetermined
    @Published private(set) var isLoading = true
    @Published private(set) var isDeleting = false
    @Published private(set) var isFavoriting = false
    @Published private(set) var storage: StorageSnapshot?
    @Published private(set) var catalog = MediaCatalog() {
        didSet { reviewRevision = UUID() }
    }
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
            reviewRevision = UUID()
            rebuildSession()
            updateSmartClean()
        }
    }

    private var sizesMeasured: [String: (date: Date?, bytes: Int64)] = [:]
    private let store = SwipeSessionStore()
    private var taskRefresh: Task<Void, Never>?
    private var taskSave: Task<Void, Never>?
    private var taskScan: Task<Void, Never>?
    @Published private(set) var isWaitingForEnergy = false
    @Published private(set) var isAnalysisConstrained = false
    private var observers = Set<AnyCancellable>()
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
        UIDevice.current.isBatteryMonitoringEnabled = true
        isAnalysisConstrained = MediaBudget.shouldPauseScans
        let center = NotificationCenter.default
        let names: [Notification.Name] = [.NSProcessInfoPowerStateDidChange, ProcessInfo.thermalStateDidChangeNotification,
                                          UIDevice.batteryLevelDidChangeNotification, UIDevice.batteryStateDidChangeNotification]
        for name in names {
            center.publisher(for: name).sink { [weak self] _ in
                Task { @MainActor in self?.updateEnergyPolicy() }
            }.store(in: &observers)
        }
        center.publisher(for: UIApplication.didReceiveMemoryWarningNotification).sink { _ in
            Task { @MainActor in MediaBudget.reduceMemory() }
        }.store(in: &observers)
    }

    deinit {
        taskScan?.cancel()
        PHPhotoLibrary.shared().unregisterChangeObserver(self)
    }

    /*
     MARK: - Actions
     */

    func refreshAndWait() async {
        refresh()
        await taskRefresh?.value
    }

    func refresh() {
        isScanSuspended = false
        guard
            !isDeleting,
            !isFavoriting
        else { return }

        isAnalysisConstrained = MediaBudget.shouldPauseScans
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
                if
                    status == .limited,
                    UserDefaults.standard.bool(forKey: PhotoTextIndex.enabledKey)
                {
                    await PhotoTextIndex.shared.limitAccess(to: Set(snapshot.catalog.byID.keys))
                    if Task.isCancelled { return }
                }
                apply(snapshot)
                scanCountProcessed = snapshot.scan?.versions.count ?? 0
                if photos.isEmpty {
                    resetScan()
                } else if shouldResumeScan || isWaitingForEnergy {
                    startScan()
                }
            } else {
                resetScan()
                for key in ["gridPosition.All items", "gridPosition.Months", "gridPosition.Years", "gridPosition.Videos",
                            "searchFilterDraft", PhotoBattle.draftKey] {
                    UserDefaults.standard.removeObject(forKey: key)
                }
                for kind in CompressionDraft.Kind.allCases { CompressionDraft.discard(kind) }
                photos = []
                catalog = MediaCatalog()
                resetSmartClean()
                await PhotoTextIndex.shared.clear()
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
        if bytes > 0 { ProductMetrics.record(.cleanupCompleted) }
    }

    func startQuick() {
        let ids = session.nextQuick
        guard
            !ids.isEmpty
        else { return }

        if
            session.isQuick,
            ids == session.ids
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
        catalog.idsProtected.contains(item.id) || (isProtectingFavorites && item.isFavorite)
    }

    func applyProtection(_ rules: PhotoProtection) {
        rules.save()
        showNotice(String(localized: "Protection updated"))
        isLoading = true
        refresh()
    }

    func swipe(_ id: String, decision: SwipeSession.Decision) {
        let wasReviewed = session.isReviewed(id)
        session.swipe(id, decision: decision)
        if
            !wasReviewed,
            session.isReviewed(id)
        {
            ProductMetrics.record(.firstSwipe)
        }
    }

    func skip(_ id: String) {
        session.skip(id)
    }

    func postpone(_ id: String, days: Int) {
        let date = Calendar.current.date(byAdding: .day, value: days, to: .now) ?? .now
        session.postpone(id, until: date)
        showNotice(String(localized: "Saved for later"))
    }

    func deferReview(_ selection: Set<String>, until date: Date) {
        guard
            !isDeleting,
            !isFavoriting
        else { return }

        session.deferReview(selection, until: date)
    }

    func revisit(_ items: [PhotoItem]) {
        session.returnLater(Set(items.map(\.id)))
        startCollection(String(localized: "Later"), items: items, titleKey: "Later")
    }

    func review(_ selection: Set<String>, decision: SwipeSession.Decision) {
        session.review(selection, decision: decision)
    }

    func finishBattle(_ selection: Set<String>, keeping finalists: Set<String>, anchor: String) -> Bool {
        guard
            hasLoadedSession,
            !isDeleting,
            !isFavoriting,
            session.finishBattle(selection, keeping: finalists, anchor: anchor)
        else { return false }

        ProductMetrics.record(.battleCompleted)
        return true
    }

    func finishSelection(_ selection: Set<String>, keeping keepers: Set<String>, anchor: String) -> Bool {
        guard
            hasLoadedSession,
            !isDeleting,
            !isFavoriting,
            selection.allSatisfy({ catalog.byID[$0]?.isFavorite == false })
        else { return false }

        return session.finishBattle(selection, keeping: keepers, anchor: anchor)
    }

    func undo() {
        guard
            !isDeleting,
            !isFavoriting,
            session.canUndo
        else { return }

        if let favorite = session.favoriteToUndo {
            updateFavorite(favorite.id, isFavorite: false, version: favorite.version)
        } else if let album = session.albumToUndo {
            undoAlbum(album.id, albumID: album.albumID)
        } else {
            taskNotice?.cancel()
            notice = nil
            undoLastDecision()
        }
    }

    private func undoLastDecision() {
        session.undo()
        ProductMetrics.record(.undo)
    }

    // Album changes use the same Photos write lock as favorites. A library refresh
    // must not replace the current session between the write and its undo entry.
    func saveToAlbum(_ photo: PhotoItem, destination: SwipeAlbum.Destination) async throws {
        guard
            !isDeleting,
            !isFavoriting,
            session.idsVisible.first == photo.id
        else { throw CompressionError.changed }

        taskRefresh?.cancel()
        isFavoriting = true
        defer {
            isFavoriting = false
            refresh()
        }
        let addedID = try await SwipeAlbum.add(photo, to: destination)
        session.keepInAlbum(photo.id, addedTo: addedID)
        ProductMetrics.record(.firstSwipe)
        ProductMetrics.recordTool("swipeAlbum")
        showNotice(addedID == nil ? String(localized: "Already in album") : String(localized: "Added to album"))
    }

    private func undoAlbum(_ identifier: String, albumID: String) {
        taskRefresh?.cancel()
        isFavoriting = true
        Task {
            defer {
                isFavoriting = false
                refresh()
            }
            do {
                try await SwipeAlbum.removeLink(for: identifier, in: albumID)
                guard
                    session.albumToUndo?.id == identifier,
                    session.albumToUndo?.albumID == albumID
                else { return }

                undoLastDecision()
                showNotice(String(localized: "Removed from album"))
            } catch let error as PHPhotosError where error.code == .userCancelled {
                return
            } catch {
                messageError = error.localizedDescription
            }
        }
    }

    func startOver() { session.startOver() }

    func favorite(_ item: PhotoItem) {
        guard
            !isFavoriting,
            !isDeleting
        else { return }

        guard
            let current = fetchAssets([item.id])[item.id]
        else { return }

        if current.isFavorite {
            swipe(item.id, decision: .keep)
            return
        }
        updateFavorite(item.id, isFavorite: true, version: current.modificationDate ?? .distantPast)
    }

    private func updateFavorite(_ id: String, isFavorite: Bool, version: Date) {
        taskRefresh?.cancel()
        isFavoriting = true
        Task {
            defer {
                isFavoriting = false
                refresh()
            }
            do {
                guard
                    let current = fetchAssets([id])[id]
                else { return }

                if
                    !isFavorite,
                    current.isFavorite,
                    current.modificationDate == nil || getVersion(of: current) != version
                {
                    // A newer edit may include a new favorite choice made outside PhotoCleaner.
                    undoLastDecision()
                    showNotice(String(localized: "Photo changed. Kept your favorite."))
                    return
                }
                if current.isFavorite != isFavorite {
                    try await PHPhotoLibrary.shared().performChanges {
                        PHAssetChangeRequest(for: current).isFavorite = isFavorite
                    }
                }
                guard
                    let updated = fetchAssets([id])[id],
                    updated.isFavorite == isFavorite
                else { return }

                if isFavorite {
                    if current.isFavorite {
                        swipe(id, decision: .keep)
                    } else {
                        session.markFavorite(id, version: updated.modificationDate ?? .distantPast)
                    }
                } else if session.favoriteToUndo?.id == id {
                    undoLastDecision()
                }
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

    func waitForAnalysisBudget() async {
        while isAnalysisConstrained {
            do {
                try await Task.sleep(for: .seconds(2))
            } catch { return }
        }
    }

    func updateEnergyPolicy() {
        isAnalysisConstrained = MediaBudget.shouldPauseScans
        if
            isAnalysisConstrained,
            scanProgress != nil
        {
            stopScan()
            isWaitingForEnergy = true
        } else if
            !isAnalysisConstrained,
            isWaitingForEnergy,
            !isScanSuspended
        {
            startScan()
        }
    }

    func startScan() {
        guard
            !photos.isEmpty,
            !isScanSuspended,
            scanProgress == nil
        else { return }

        isWaitingForEnergy = MediaBudget.shouldPauseScans
        if isWaitingForEnergy {
            isScanPaused = true
            shouldResumeScan = false
            return
        }
        let source = photos
        let allowsCloud = isCloudScanEnabled
        let priorScan = taskScan
        shouldResumeScan = false
        isScanPaused = false
        UserDefaults.standard.set(true, forKey: "photoCleanerPendingScan")
        scanActivity.start(total: source.count, isCompression: false)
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

                scanActivity.finish()
                scanProgress = nil
                scanSecondsRemaining = nil
                taskScan = nil
                if result.isCurrent(for: photos) {
                    UserDefaults.standard.set(false, forKey: "photoCleanerPendingScan")
                    scanCountProcessed = source.count
                    apply(snapshot)
                    showNotice(String(localized: "Scan complete"))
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
        isWaitingForEnergy = false
        shouldResumeScan = false
        guard
            scanProgress != nil
        else { return }

        scanActivity.finish(isPaused: true)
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

        scanActivity.update(processed: update.countProcessed, fraction: update.fraction,
                            bytes: smartClean.volume.bytes, seconds: update.secondsRemaining)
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

        let changed = updated.idsProtected != catalog.idsProtected
        catalog = updated
        if changed {
            rebuildSession()
        } else if !session.idsMarked.isEmpty {
            // A partial scan can resolve unknown sizes without changing membership.
            volumeMarked = MediaVolume(session.idsMarked.compactMap(getItem))
        }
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

    func deleteMarkedPhotos(ids: Set<String>, isSessionOnly: Bool, revision: UUID) async -> CleanupResult? {
        guard
            !isDeleting,
            !isFavoriting,
            !isLoading,
            !ids.isEmpty
        else { return nil }

        isDeleting = true
        guard
            revision == reviewRevision,
            session.canDelete(ids, isSessionOnly: isSessionOnly),
            ids.isDisjoint(with: catalog.idsProtected),
            await PhotoProtection.allowsRemoval(ids),
            revision == reviewRevision,
            session.canDelete(ids, isSessionOnly: isSessionOnly),
            !isLoading,
            !isScanSuspended,
            !isFavoriting,
            !Task.isCancelled
        else {
            isDeleting = false
            messageError = String(localized: "Your library changed. Please check the review list again.")
            refresh()
            return nil
        }

        isDeleting = false
        let survivors = session.duplicateMatches?.compactMap { id, match in ids.contains(id) ? match.survivorID : nil } ?? []
        let current = fetchAssets(ids.union(survivors))
        let stale = session.getStaleCopies(removing: ids) { getVersion(of: current[$0]) }
        // Never pass the extra assets fetched for verification to deleteAssets.
        let assets = ids.compactMap { current[$0] }
        guard
            stale.isEmpty,
            assets.count == ids.count,
            assets.allSatisfy({ asset in
                asset.canPerform(.delete) && getVersion(of: asset) == getVersion(of: catalog.byID[asset.localIdentifier]?.asset)
            }),
            !isProtectingFavorites || !assets.contains(where: \.isFavorite)
        else {
            let staleSelected = stale.intersection(ids)
            if !staleSelected.isEmpty { session.clearStaleCopies(staleSelected) }
            messageError = staleSelected.count < stale.count
                ? String(localized: "Another session contains a copy of this original. Keep the original or review both files together.")
                : String(localized: "Your library changed. Please check the review list again.")
            refresh()
            return nil
        }

        let shouldResumeInterruptedScan = scanProgress != nil || shouldResumeScan
        stopScan()
        taskRefresh?.cancel()
        let before = StorageSnapshot.read()
        let volume = MediaVolume(ids.compactMap(getItem))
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
            if UserDefaults.standard.bool(forKey: HabitProfile.key) {
                await HabitProfile.rememberRemoved(ids, catalog: catalog)
            }
            apply(snapshot)
            ledger.record(free: storage?.free, removed: volume.bytes, count: assets.count)
            ProductMetrics.record(.cleanupCompleted)
            if shouldResumeInterruptedScan {
                shouldResumeScan = true
                Task { [weak self] in self?.startScan() }
            }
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

    private func updateMarkedVolume() {
        guard
            let change = session.markSingle,
            let item = getItem(change.identifier)
        else {
            volumeMarked = MediaVolume(session.idsMarked.compactMap(getItem))
            return
        }

        if let bytes = item.bytes {
            volumeMarked.bytes += change.isAdded ? bytes : -bytes
        } else {
            volumeMarked.countUnknown += change.isAdded ? 1 : -1
        }
    }

    private func apply(_ snapshot: MediaLibrarySnapshot) {
        catalog = snapshot.catalog
        Task { await LibraryTimeline.shared.observe(snapshot.catalog) }
        updateMemoryWidget()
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
    }

    private func resetSmartClean() {
        additions = NewMediaBatch()
        Task { await LibraryTimeline.shared.clear() }
        memoryTask?.cancel()
        WidgetSnapshot.clear()
        taskSmartClean?.cancel()
        smartClean = SmartCleanPlan()
        weekly = WeeklyReview()
        challenge = nil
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
                keeping: session.idsKept.union(session.later.keys),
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
            let newer = await LibraryTimeline.shared.pending(
                catalog: catalog, session: session, shouldProtect: isProtectingFavorites
            )
            guard
                !Task.isCancelled
            else { return }

            additions = newer
            let current = await DailyChallenge.prepare(catalog: catalog, session: session, shouldProtect: isProtectingFavorites)
            if Task.isCancelled { return }
            challenge = current
            WidgetSnapshot.publish(report: report, progress: session.progress, storage: storage,
                                   challenge: current, newCount: newer.items.count)
            if UserDefaults.standard.bool(forKey: WeeklyReview.key) {
                await report.updateReminder()
            }
            if !Task.isCancelled { await newer.updateReminder() }
        }
    }

    private func rebuildSession() {
        guard
            hasLoadedSession,
            status == .authorized || status == .limited
        else { return }

        let protected = isProtectingFavorites ? catalog.collections[.favorites, default: []].map(\.id) : []
        session.updatePhotos(catalog.collections[.photos, default: []].map(\.id),
                             all: Set(catalog.byID.keys), protected: Set(protected).union(catalog.idsProtected))
    }

    func showNotice(_ value: String) {
        taskNotice?.cancel()
        notice = value
        taskNotice = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { self?.notice = nil }
        }
    }

    func updateMemoryWidget() {
        memoryTask?.cancel()
        let item = catalog.collections[.memories]?.first { item in
            !item.isVideo && !item.isScreenshot && !isProtected(item) &&
                !catalog.idsImportant.contains(item.id) && !session.idsMarked.contains(item.id)
        }
        memoryTask = Task { await WidgetSnapshot.publishMemory(item) }
    }

    func updateWidgetGoal() {
        publishWidget(session.progress.today)
    }

    private func publishWidget(_ count: Int) {
        guard
            status == .authorized || status == .limited,
            !UserDefaults.standard.bool(forKey: AppPrivacy.reviewKey),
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
        WidgetCenter.shared.reloadTimelines(ofKind: "daily")
    }
}

extension PhotosLibraryViewModel: PHPhotoLibraryChangeObserver {
    nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor [weak self] in
            if self?.isScanSuspended == false { self?.refresh() }
        }
    }
}
