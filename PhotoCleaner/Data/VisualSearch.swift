import Photos
import UIKit
import Vision

nonisolated struct VisualMatches: Sendable {

    /*
     MARK: - Properties
     */

    private(set) var processed = 0
    private(set) var unavailable = 0
    private(set) var candidates: [(photo: PhotoItem, distance: Float)] = []
    var items: [PhotoItem] { candidates.map(\.photo) }

    /*
     MARK: - Actions
     */

    mutating func add(_ photo: PhotoItem, distance: Float?) {
        processed += 1
        guard
            let distance
        else {
            unavailable += 1
            return
        }

        guard
            distance.isFinite,
            candidates.count < 90 || distance < (candidates.last?.distance ?? 1)
        else { return }

        let position = candidates.firstIndex { $0.distance > distance } ?? candidates.count
        candidates.insert((photo, distance), at: position)
        if candidates.count > 90 { candidates.removeLast() }
    }
}

// Keep just the source and one candidate in memory. No feature prints or image data on disk.
actor VisualSearch {

    /*
     MARK: - Properties
     */

    private let manager = PHImageManager.default()
    private let options: PHImageRequestOptions = {
        let value = PHImageRequestOptions()
        value.isNetworkAccessAllowed = false
        value.deliveryMode = .highQualityFormat
        value.resizeMode = .fast
        return value
    }()

    private struct Features {
        let print: VNFeaturePrintObservation?
        let fingerprint: VisualFingerprint
    }

    /*
     MARK: - Actions
     */

    func search(
        photo: PhotoItem,
        in items: [PhotoItem],
        resuming results: VisualMatches,
        updateAction: @MainActor @Sendable (VisualMatches) -> Void
    ) async -> Bool {
        guard
            let source = await extract(photo)
        else { return false }

        var matches = results
        var last = ContinuousClock.now
        for item in items.dropFirst(results.processed) {
            if Task.isCancelled { return true }
            if item.id == photo.id {
                matches.add(item, distance: .infinity)
                continue
            }
            let target = await extract(item)
            if Task.isCancelled { return true }
            matches.add(item, distance: target.map { distance(source, $0) })
            if ContinuousClock.now - last > .milliseconds(350) {
                await updateAction(matches)
                last = .now
            }
        }
        await updateAction(matches)
        return true
    }

    /*
     MARK: - Helpers
     */

    private func extract(_ item: PhotoItem) async -> Features? {
        let image = await MediaImageRequest<CGImage>().load { finishAction in
            manager.requestImage(for: item.asset, targetSize: CGSize(width: 300, height: 300),
                                 contentMode: .aspectFit, options: options) { value, info in
                if (info?[PHImageResultIsDegradedKey] as? Bool) == true { return }
                finishAction(value?.cgImage)
            }
        }
        guard
            let image,
            !Task.isCancelled
        else { return nil }

        return autoreleasepool {
            let request = VNGenerateImageFeaturePrintRequest()
            request.revision = VNGenerateImageFeaturePrintRequestRevision2
            PhotoInsights.configure(request)
            try? VNImageRequestHandler(cgImage: image).perform([request])
            guard
                let fingerprint = VisualFingerprint(image)
            else { return nil }

            return Features(print: request.results?.first, fingerprint: fingerprint)
        }
    }

    private func distance(_ source: Features, _ other: Features) -> Float {
        var distance: Float?
        if
            let first = source.print,
            let second = other.print
        {
            var value: Float = 0
            if (try? first.computeDistance(&value, to: second)) != nil { distance = value }
        }

        return source.fingerprint.distance(to: other.fingerprint, featureDistance: distance)
    }
}
