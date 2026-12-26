import Combine
import Foundation
import Photos

@MainActor
final class BatchCompression: ObservableObject {

    /*
     MARK: - Properties
     */

    struct Result: Identifiable {
        let item: PhotoItem
        let receipt: CompressionReceipt?
        let savings: Int64
        let message: String
        var id: String { item.id }
    }

    let items: [PhotoItem]
    @Published var preset = CompressionRecipe.Preset.balanced
    @Published var megabytes = 10
    @Published var shouldKeepLocation = true
    @Published private(set) var results: [Result] = []
    @Published private(set) var isRunning = false
    @Published private(set) var isPaused = false
    @Published private(set) var isStopping = false
    @Published private(set) var fraction = 0.0
    @Published private(set) var secondsLeft: Int?
    @Published private(set) var idsRemoved = Set<String>()
    @Published private(set) var isRemoving = false
    @Published var messageError: String?

    private let activity = CleaningActivity()
    private var task: Task<Void, Never>?
    private var secondsElapsed = 0.0

    var savings: Int64 { results.reduce(0) { $0 + $1.savings } }
    var progress: Double { (Double(results.count) + fraction) / Double(max(1, items.count)) }

    var estimate: Int64? {
        guard
            preset != .target
        else { return nil }

        let recipe = CompressionRecipe(preset: preset)
        var total: Int64 = 0
        for item in items {
            guard
                let bytes = item.bytes
            else { return nil }

            let pixels = Double(item.asset.pixelWidth) * Double(item.asset.pixelHeight)
            let edge = max(1, max(item.asset.pixelWidth, item.asset.pixelHeight))
            let scale = min(1, Double(recipe.edgeMaximum) / Double(edge))
            let rate = Double(recipe.resolution.rawValue) / 720
            let estimate = item.isVideo
                ? item.asset.duration * (2_500_000 * rate * rate + 128_000) / 8
                : pixels * scale * scale * recipe.quality * 0.42
            total += max(0, bytes - Int64(estimate))
        }
        return total
    }

    /*
     MARK: - Init
     */

    init(items: [PhotoItem], recipe: CompressionRecipe) {
        self.items = items
        preset = recipe.preset
        megabytes = recipe.megabytes
        shouldKeepLocation = recipe.shouldKeepLocation
    }

    /*
     MARK: - Actions
     */

    func saveDraft() {
        CompressionDraft.save(
            .batch,
            items: Array(items.dropFirst(results.count)),
            recipe: CompressionRecipe(preset: preset, megabytes: megabytes, shouldKeepLocation: shouldKeepLocation)
        )
    }

    func start(library: PhotosLibraryViewModel) {
        guard
            !isRunning,
            results.count < items.count
        else { return }

        activity.start(total: items.count, isCompression: true, processed: results.count)
        isRunning = true
        isPaused = false
        let recipe = CompressionRecipe(preset: preset, megabytes: megabytes, shouldKeepLocation: shouldKeepLocation)
        saveDraft()
        task = Task {
            defer {
                activity.finish(isPaused: isPaused && results.count < items.count)
                isRunning = false
                isStopping = false
                isPaused = false
                fraction = 0
                task = nil
                saveDraft()
            }
            for item in items.dropFirst(results.count) {
                if Task.isCancelled || isPaused { break }
                let start = Date.now
                do {
                    let output = try await CompressionLibrary.preview(item: item, recipe: recipe) { value in
                        await self.updateProgress(value, for: item.id)
                    }
                    defer { output.discard() }
                    try Task.checkCancellation()
                    guard
                        !library.session.idsMarked.contains(item.id),
                        output.savings > 0
                    else { throw CompressionError.unsupported }

                    // A termination in PhotoKit must never queue a possibly saved file twice.
                    CompressionDraft.save(.batch, items: Array(items.dropFirst(results.count + 1)), recipe: recipe)
                    let receipt = try await CompressionLibrary.save(output, for: item, shouldKeepLocation: recipe.shouldKeepLocation)
                    let message = receipt.isVerified ? String(localized: "Copy verified") : String(localized: "Check copy in Photos")
                    results.append(Result(item: item, receipt: receipt, savings: receipt.isVerified ? output.savings : 0, message: message))
                } catch {
                    if Task.isCancelled { break }
                    let code = (error as? PHPhotosError)?.code
                    if code == .userCancelled { break }
                    if code == .notEnoughSpace || CompressionError.isStorageFailure(error) {
                        isPaused = true
                        messageError = CompressionError.storage.localizedDescription
                        break
                    }
                    results.append(Result(item: item, receipt: nil, savings: 0, message: error.localizedDescription))
                }
                fraction = 0
                secondsElapsed += max(0, Date.now.timeIntervalSince(start))
                secondsLeft = Int(ceil(secondsElapsed / Double(results.count) * Double(items.count - results.count)))
                activity.update(processed: results.count, fraction: progress, bytes: savings, seconds: secondsLeft)
            }
        }
    }

    func pauseAfterFile() {
        isPaused = true
    }

    func cancel() {
        if isRunning {
            isStopping = true
            task?.cancel()
        }
    }

    func remove(_ result: Result, library: PhotosLibraryViewModel) async {
        guard
            let receipt = result.receipt,
            !isRemoving,
            !isRunning,
            !library.isDeleting,
            !library.isProtected(result.item),
            !idsRemoved.contains(result.id),
            library.session.idsMarked.isDisjoint(with: [result.id, receipt.identifier])
        else { return }

        isRemoving = true
        defer { isRemoving = false }
        do {
            try await CompressionLibrary.removeOriginal(result.item, after: receipt)
            idsRemoved.insert(result.id)
            library.recordCompression(result.savings)
        } catch let error as PHPhotosError where error.code == .userCancelled {
            return
        } catch {
            messageError = error.localizedDescription
        }
    }

    private func updateProgress(_ value: Double, for id: String) {
        if
            isRunning,
            items.indices.contains(results.count),
            items[results.count].id == id
        {
            fraction = min(1, max(0, value))
            activity.update(processed: results.count, fraction: progress, bytes: savings, seconds: secondsLeft)
        }
    }
}
