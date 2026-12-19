import Photos
import Combine

@MainActor
final class PhotosLibraryViewModel: NSObject, ObservableObject {

    /*
     MARK: - Properties
     */

    @Published private(set) var photos: [PhotoItem] = []
    @Published private(set) var session = SwipeSession() {
        didSet {
            saveProgress()
        }
    }
    @Published private(set) var status: PHAuthorizationStatus = .notDetermined
    @Published private(set) var isLoading = true
    @Published private(set) var isDeleting = false
    @Published var messageError: String?

    private let store = SwipeSessionStore()
    private var taskRefresh: Task<Void, Never>?
    private var taskSave: Task<Void, Never>?

    var photosVisible: [PhotoItem] {
        session.indicesVisible.map { photos[$0] }
    }

    var photosMarked: [PhotoItem] {
        photos.filter { session.idsMarked.contains($0.id) }
    }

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
            !isDeleting
        else { return }

        taskRefresh?.cancel()
        taskRefresh = Task { [weak self] in
            let statusCurrent = PHPhotoLibrary.authorizationStatus(for: .readWrite)
            let status = statusCurrent == .notDetermined
                ? await PHPhotoLibrary.requestAuthorization(for: .readWrite)
                : statusCurrent
            let hasAccess = status == .authorized || status == .limited
            let photos = hasAccess ? await Self.fetchPhotos() : []
            let sessionSaved = self?.isLoading == true && hasAccess ? await self?.store.load() : nil

            guard
                !Task.isCancelled,
                let self
            else { return }

            self.status = status
            if let sessionSaved {
                session = sessionSaved
            }
            isLoading = false
            updatePhotos(photos)
        }
    }

    func saveProgress(shouldDelay: Bool = true) {
        guard
            !isLoading
        else { return }

        taskSave?.cancel()
        taskSave = Task { [weak self] in
            if shouldDelay {
                try? await Task.sleep(for: .milliseconds(600))
            }

            guard
                !Task.isCancelled,
                let self
            else { return }

            await store.save(session)
        }
    }

    func swipe(_ id: String, decision: SwipeSession.Decision) {
        session.swipe(id, decision: decision)
    }

    func review(_ selection: Set<String>, decision: SwipeSession.Decision) {
        session.review(selection, decision: decision)
    }

    func undo() {
        session.undo()
    }

    func startOver() {
        session.startOver()
    }

    func deleteMarkedPhotos() async -> Int {
        let ids = session.idsMarked
        let assets = photosMarked.map(\.asset)

        guard
            !isDeleting,
            !assets.isEmpty
        else { return 0 }

        taskRefresh?.cancel()
        isDeleting = true
        defer {
            isDeleting = false
            refresh()
        }

        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(assets as NSArray)
            }
            updatePhotos(photos.filter { !ids.contains($0.id) })
            return assets.count
        } catch let error as PHPhotosError where error.code == .userCancelled {
            return 0
        } catch {
            messageError = error.localizedDescription
            return 0
        }
    }

    /*
     MARK: - Helpers
     */

    private func updatePhotos(_ photos: [PhotoItem]) {
        self.photos = photos
        session.updatePhotos(photos.map(\.id))
    }

    @concurrent
    private static func fetchPhotos() async -> [PhotoItem] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let result = PHAsset.fetchAssets(with: .image, options: options)
        var photos: [PhotoItem] = []
        photos.reserveCapacity(result.count)
        for index in 0..<result.count {
            guard
                !Task.isCancelled
            else { return [] }

            photos.append(PhotoItem(asset: result.object(at: index)))
        }
        return photos
    }
}

extension PhotosLibraryViewModel: PHPhotoLibraryChangeObserver {

    nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor [weak self] in
            self?.refresh()
        }
    }
}
