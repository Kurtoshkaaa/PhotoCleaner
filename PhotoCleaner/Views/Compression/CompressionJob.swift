import Combine
import Foundation
import Photos

@MainActor
final class CompressionJob: ObservableObject {

    /*
     MARK: - Properties
     */

    @Published private(set) var output: CompressionOutput?
    @Published private(set) var receipt: CompressionReceipt?
    @Published private(set) var progress: Double?
    @Published private(set) var isEncoding = false
    @Published private(set) var isSaving = false
    @Published var messageError: String?

    private var task: Task<Void, Never>?
    private var identifier = UUID()

    /*
     MARK: - Actions
     */

    func start(item: PhotoItem, recipe: CompressionRecipe) {
        discard()
        let current = identifier
        isEncoding = true
        task = Task { [weak self] in
            do {
                let result = try await CompressionLibrary.preview(item: item, recipe: recipe) { [weak self] fraction in
                    await self?.showProgress(fraction, for: current)
                }
                guard
                    let self,
                    !Task.isCancelled,
                    identifier == current
                else {
                    result.discard()
                    return
                }

                output = result
            } catch {
                if !Task.isCancelled { self?.messageError = error.localizedDescription }
            }
            if self?.identifier == current {
                self?.isEncoding = false
                self?.task = nil
            }
        }
    }

    func discard() {
        identifier = UUID()
        task?.cancel()
        task = nil
        progress = nil
        isEncoding = false
        output?.discard()
        output = nil
    }

    func save(_ item: PhotoItem, shouldKeepLocation: Bool) async {
        guard
            !isSaving,
            receipt == nil,
            let output
        else { return }

        isSaving = true
        defer { isSaving = false }
        do {
            receipt = try await CompressionLibrary.save(output, for: item, shouldKeepLocation: shouldKeepLocation)
            CompressionDraft.discard(.editor)
        } catch let error as PHPhotosError where error.code == .userCancelled {
            return
        } catch {
            messageError = error.localizedDescription
        }
    }

    func removeOriginal(_ item: PhotoItem) async -> Bool {
        guard
            !isSaving,
            let receipt,
            receipt.isVerified
        else { return false }

        isSaving = true
        defer { isSaving = false }
        do {
            try await CompressionLibrary.removeOriginal(item, after: receipt)
            return true
        } catch let error as PHPhotosError where error.code == .userCancelled {
            return false
        } catch {
            messageError = error.localizedDescription
            return false
        }
    }

    private func showProgress(_ fraction: Double, for current: UUID) {
        if
            current == identifier,
            isEncoding
        {
            progress = fraction
        }
    }
}
