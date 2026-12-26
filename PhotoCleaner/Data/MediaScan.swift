import CryptoKit
import Foundation
import Photos
import Synchronization
import UIKit
import Vision

nonisolated enum MediaScan {

    /*
     MARK: - Actions
     */

    @concurrent
    static func analyze(
        _ items: [PhotoItem],
        allowsCloud: Bool,
        progressAction: @MainActor @Sendable (MediaScanUpdate) async -> Void
    ) async throws -> ScanResult {
        let identifier = UUID()
        let cache = MediaScanCache.shared
        let versions = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0.asset.modificationDate ?? .distantPast) })
        var records = try await cache.begin(identifier, versions: versions)
        var changes = [String: MediaScanRecord]()
        let pending = items.filter {
            records[$0.id]?.isUnavailable != false || (!$0.isVideo && (records[$0.id]?.categories == nil || records[$0.id]?.analysisVersion != ScanResult.analysisVersionCurrent))
        }
        let reused = items.count - pending.count
        let total = max(1, items.count)
        let manager = PHImageManager.default()
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .exact
        options.isNetworkAccessAllowed = allowsCloud

        do {
            let start = ProcessInfo.processInfo.systemUptime
            var lastCheckpoint = start
            var lastPreview = start
            var lastProgress = start
            var countPreviewed = 0

            await progressAction(MediaScanUpdate(countProcessed: reused, fraction: 0.9 * Double(reused) / Double(total), secondsRemaining: nil))

            for (index, item) in pending.enumerated() {
                try Task.checkCancellation()
                let entry = try await analyzeItem(item, cached: records[item.id], manager: manager, options: options)
                records[item.id] = entry
                changes[item.id] = entry

                let now = ProcessInfo.processInfo.systemUptime
                if changes.count >= 64 || now - lastCheckpoint >= 1 {
                    await cache.checkpoint(changes, for: identifier)
                    changes.removeAll(keepingCapacity: true)
                    lastCheckpoint = now
                }

                guard
                    now - lastProgress >= 0.15 || index + 1 == pending.count
                else { continue }

                let completed = index + 1
                var progress = MediaScanUpdate(
                    countProcessed: reused + completed,
                    fraction: 0.9 * Double(reused + completed) / Double(total),
                    secondsRemaining: estimate(start: start, completed: completed, total: pending.count)
                )
                // Bound the cost of regrouping very large libraries and drawing partial results.
                if
                    completed < pending.count,
                    now - lastPreview >= (countPreviewed == 0 ? 0.6 : 2.0),
                    countPreviewed == 0 || completed - countPreviewed >= pending.count / 16
                {
                    progress.preview = ScanResult(items: items, records: records, isPartial: true)
                    countPreviewed = completed
                    lastPreview = now
                }
                await progressAction(progress)
                lastProgress = now
            }

            /*
             */

            try Task.checkCancellation()
            await cache.checkpoint(changes, for: identifier)
            changes.removeAll(keepingCapacity: true)
            var result = ScanResult(items: items, records: records, isPartial: false)
            let pendingFaces = result.similar.flatMap { $0 }.filter { records[$0]?.sample?.eyes == nil }
            if !pendingFaces.isEmpty {
                var preview = result
                preview.isPartial = true
                await progressAction(MediaScanUpdate(countProcessed: items.count, fraction: 0.9, secondsRemaining: nil, preview: preview))
                let library = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
                let startFaces = ProcessInfo.processInfo.systemUptime
                for (index, key) in pendingFaces.enumerated() {
                    try Task.checkCancellation()
                    guard
                        let item = library[key],
                        var record = records[key]
                    else { continue }

                    if let image = await thumbnail(item, side: 512, manager: manager, options: options) {
                        record.sample?.eyes = autoreleasepool { eyeStatus(image) }
                        records[key] = record
                        changes[key] = record
                    }

                    let now = ProcessInfo.processInfo.systemUptime
                    if changes.count >= 64 || now - lastCheckpoint >= 1 {
                        await cache.checkpoint(changes, for: identifier)
                        changes.removeAll(keepingCapacity: true)
                        lastCheckpoint = now
                    }
                    if now - lastProgress >= 0.15 {
                        await progressAction(MediaScanUpdate(
                            countProcessed: items.count,
                            fraction: 0.9 + 0.1 * Double(index + 1) / Double(pendingFaces.count),
                            secondsRemaining: estimate(start: startFaces, completed: index + 1, total: pendingFaces.count)
                        ))
                        lastProgress = now
                    }
                }
                result.updateRanking(records: records)
            }
            try Task.checkCancellation()
            await cache.finish(records, for: identifier)
            return result
        } catch {
            await cache.checkpoint(changes, for: identifier)
            throw error
        }
    }

    /*
     MARK: - Helpers
     */

    private static func estimate(start: TimeInterval, completed: Int, total: Int) -> Int? {
        let elapsed = ProcessInfo.processInfo.systemUptime - start
        guard
            completed >= 2,
            completed < total,
            elapsed > 0.3
        else { return nil }

        return max(1, Int(ceil(elapsed * Double(total - completed) / Double(completed))))
    }

    // A short, local-only sample for the first visit. Never replace the full scan cache.
    @concurrent
    static func sample(_ items: [PhotoItem]) async throws -> ScanResult {
        let manager = PHImageManager.default()
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .exact
        options.isNetworkAccessAllowed = false
        let limit = ContinuousClock.now + .seconds(3)
        var records: [String: MediaScanRecord] = [:]
        for item in items.prefix(24) {
            try Task.checkCancellation()
            if ContinuousClock.now >= limit { break }
            if item.isVideo || (item.bytes ?? 0) > 15_000_000 { continue }
            records[item.id] = try await analyzeItem(item, cached: nil, manager: manager, options: options)
        }
        return ScanResult(items: items, records: records, isPartial: true)
    }

    private static func analyzeItem(
        _ item: PhotoItem,
        cached: MediaScanRecord?,
        manager: PHImageManager,
        options: PHImageRequestOptions
    ) async throws -> MediaScanRecord {
        var record = cached ?? MediaScanRecord(version: item.asset.modificationDate ?? .distantPast)
        record.bytes = record.bytes ?? item.bytes
        record.isUnavailable = false
        if
            item.isVideo,
            record.bytes != nil
        {
            return record
        }

        if record.digest == nil {
            do {
                var keys = [String]()
                var bytes: Int64 = 0
                for resource in PHAssetResource.assetResources(for: item.asset) {
                    try Task.checkCancellation()
                    let measured = try await measure(resource, shouldHash: !item.isVideo, allowsCloud: options.isNetworkAccessAllowed)
                    bytes += measured.bytes
                    keys.append("\(resource.type.rawValue)-\(measured.digest)")
                }
                if bytes > 0 {
                    record.bytes = bytes
                    if !item.isVideo { record.digest = keys.sorted().joined(separator: ".") }
                } else {
                    record.isUnavailable = true
                }
            } catch {
                try Task.checkCancellation()
                record.isUnavailable = true
            }
        }

        if
            !item.isVideo,
            record.sample == nil || record.categories == nil || record.analysisVersion != ScanResult.analysisVersionCurrent
        {
            try Task.checkCancellation()
            if let image = await thumbnail(item, side: 640, manager: manager, options: options) {
                try Task.checkCancellation()
                record.sample = autoreleasepool { MediaSample(item: item, image: image) }
                record.categories = autoreleasepool { PhotoInsights.classify(image, isScreenshot: item.isScreenshot) }
                record.analysisVersion = ScanResult.analysisVersionCurrent
            }
            try Task.checkCancellation()
            if record.sample == nil || record.categories == nil { record.isUnavailable = true }
        }
        return record
    }

    private static func thumbnail(
        _ item: PhotoItem, side: CGFloat, manager: PHImageManager, options: PHImageRequestOptions
    ) async -> CGImage? {
        await MediaImageRequest<CGImage>().load { finishAction in
            manager.requestImage(
                for: item.asset,
                targetSize: CGSize(width: side, height: side),
                contentMode: .aspectFit,
                options: options
            ) { image, info in
                if (info?[PHImageResultIsDegradedKey] as? Bool) == true { return }
                finishAction(image?.cgImage)
            }
        }
    }

    private static func eyeStatus(_ image: CGImage) -> MediaSample.Eyes {
        let request = VNDetectFaceLandmarksRequest()
        try? VNImageRequestHandler(cgImage: image).perform([request])
        var status = MediaSample.Eyes.unknown
        for face in request.results ?? [] {
            guard
                let left = face.landmarks?.leftEye,
                let right = face.landmarks?.rightEye
            else { continue }

            let ratios = [left, right].compactMap { eye -> CGFloat? in
                let horizontal = eye.normalizedPoints.map(\.x)
                let vertical = eye.normalizedPoints.map(\.y)
                let width = (horizontal.max() ?? 0) - (horizontal.min() ?? 0)
                let height = (vertical.max() ?? 0) - (vertical.min() ?? 0)
                return width > 0 ? height / width : nil
            }
            guard
                ratios.count == 2
            else { continue }

            if ratios.allSatisfy({ $0 < 0.16 }) { return .closed }
            if ratios.allSatisfy({ $0 > 0.23 }) { status = .open }
        }
        return status
    }

    @concurrent
    static func localSize(of item: PhotoItem) async throws -> Int64? {
        var bytes: Int64 = 0
        for resource in PHAssetResource.assetResources(for: item.asset) {
            try Task.checkCancellation()
            bytes += try await measure(resource, shouldHash: false).bytes
        }
        return bytes > 0 ? bytes : nil
    }

    // Only explicit opt-in permits downloads. A partial read can never establish a duplicate.
    static func measure(_ resource: PHAssetResource, shouldHash: Bool, allowsCloud: Bool = false) async throws -> (bytes: Int64, digest: String) {
        let manager = PHAssetResourceManager.default()
        let request = Mutex<PHAssetResourceDataRequestID?>(nil)
        let state = Mutex((bytes: Int64(0), hash: SHA256()))
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let options = PHAssetResourceRequestOptions()
                options.isNetworkAccessAllowed = allowsCloud
                let identifier = manager.requestData(for: resource, options: options) { chunk in
                    state.withLock {
                        $0.bytes += Int64(chunk.count)
                        if shouldHash { $0.hash.update(data: chunk) }
                    }
                } completionHandler: { error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else {
                        let measured = state.withLock { ($0.bytes, Data($0.hash.finalize()).base64EncodedString()) }
                        continuation.resume(returning: measured)
                    }
                }
                request.withLock { $0 = identifier }
                if Task.isCancelled { manager.cancelDataRequest(identifier) }
            }
        } onCancel: {
            if let identifier = request.withLock({ $0 }) {
                manager.cancelDataRequest(identifier)
            }
        }
    }
}
