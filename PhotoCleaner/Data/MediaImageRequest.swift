import Photos
import Synchronization

// PhotoKit may omit the callback when a request is cancelled. Resolve the
// continuation exactly once even when cancellation races a synchronous result.
nonisolated final class MediaImageRequest<Value: Sendable>: Sendable {

    /*
     MARK: - Properties
     */

    private struct State {
        var identifier: PHImageRequestID?
        var continuation: CheckedContinuation<Value?, Never>?
        var isCancelled = false
    }

    private let state = Mutex(State())

    /*
     MARK: - Actions
     */

    func load(_ requestAction: (@escaping @Sendable (Value?) -> Void) -> PHImageRequestID) async -> Value? {
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                state.withLock { $0.continuation = continuation }
                if Task.isCancelled {
                    finish(nil)
                    return
                }
                let identifier = requestAction { [self] value in finish(value) }
                let isCancelled = state.withLock {
                    $0.identifier = identifier
                    return $0.isCancelled
                }
                if isCancelled { PHImageManager.default().cancelImageRequest(identifier) }
            }
        } onCancel: {
            let identifier = self.state.withLock {
                $0.isCancelled = true
                return $0.identifier
            }
            self.finish(nil)
            if let identifier { PHImageManager.default().cancelImageRequest(identifier) }
        }
    }

    private func finish(_ value: Value?) {
        let continuation = state.withLock {
            let pending = $0.continuation
            $0.continuation = nil
            return pending
        }
        continuation?.resume(returning: value)
    }
}
