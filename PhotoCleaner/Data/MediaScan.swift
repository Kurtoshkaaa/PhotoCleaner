import CryptoKit
import Foundation
import Photos
import Synchronization
import UIKit
import Vision

nonisolated struct ScanResult: Codable {
    var duplicates: [[String]] = []
    var similar: [[String]] = []
    var blurry: [String] = []
    var sizes: [String: Int64] = [:]
    var versions: [String: Date] = [:]
    var unavailable = 0
    var isPartial = false

    // Edits can change the match or the best shot. Only retain unchanged, accessible members.
    func refreshed(for items: [PhotoItem]) -> Self? {
        if isCurrent(for: items) { return self }
        let unchanged = Set(items.compactMap { item -> String? in
            versions[item.id] == (item.asset.modificationDate ?? .distantPast) ? item.id : nil
        })
        guard
            !unchanged.isEmpty
        else { return nil }

        var result = self
        result.isPartial = isPartial || unchanged.count != items.count
        result.duplicates = duplicates.map { $0.filter(unchanged.contains) }.filter { $0.count > 1 }
        result.similar = similar.map { $0.filter(unchanged.contains) }.filter { $0.count > 1 }
        result.blurry = blurry.filter(unchanged.contains)
        result.sizes = sizes.filter { unchanged.contains($0.key) }
        result.versions = versions.filter { unchanged.contains($0.key) }
        return result
    }

    func isCurrent(for items: [PhotoItem]) -> Bool {
        items.count == versions.count && items.allSatisfy {
            versions[$0.id] == ($0.asset.modificationDate ?? .distantPast)
        }
    }
}

nonisolated enum MediaScan {

    /*
     MARK: - Actions
     */

    @concurrent
    static func analyze(
        _ items: [PhotoItem],
        progressAction: @MainActor @Sendable (Double) -> Void
    ) async throws -> ScanResult {
        var result = ScanResult()
        var copies: [String: [String]] = [:]
        var samples: [MediaSample] = []
        let library = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        let manager = PHImageManager.default()
        let options = PHImageRequestOptions()
        options.isSynchronous = true
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .exact
        options.isNetworkAccessAllowed = false

        for (index, item) in items.enumerated() {
            try Task.checkCancellation()
            result.versions[item.id] = item.asset.modificationDate ?? .distantPast
            if index.isMultiple(of: max(1, items.count / 100)) {
                await progressAction(Double(index) / Double(items.count) * 0.9)
            }

            if
                item.isVideo,
                item.bytes != nil
            {
                result.sizes[item.id] = item.bytes
                continue
            }
            var isUnavailable = false
            do {
                let resources = PHAssetResource.assetResources(for: item.asset)
                var keys: [String] = []
                var bytes: Int64 = 0
                for resource in resources {
                    try Task.checkCancellation()
                    let measured = try await measure(resource, shouldHash: !item.isVideo)
                    bytes += measured.bytes
                    keys.append("\(resource.type.rawValue)-\(measured.digest)")
                }
                if bytes > 0 {
                    result.sizes[item.id] = bytes
                    if !item.isVideo {
                        copies[keys.sorted().joined(separator: "."), default: []].append(item.id)
                    }
                } else {
                    isUnavailable = true
                }
            } catch {
                try Task.checkCancellation()
                isUnavailable = true
            }

            if !item.isVideo {
                let sample = autoreleasepool {
                    thumbnail(item, side: 240, manager: manager, options: options).flatMap {
                        MediaSample(item: item, image: $0)
                    }
                }
                if let sample {
                    samples.append(sample)
                    if sample.isBlurry { result.blurry.append(item.id) }
                } else {
                    isUnavailable = true
                }
            }
            if isUnavailable { result.unavailable += 1 }
        }

        result.duplicates = copies.values.filter { $0.count > 1 }.sorted { $0[0] < $1[0] }
        let extraCopies = Set(result.duplicates.flatMap { $0.dropFirst() })
        let candidates = samples.filter { !extraCopies.contains($0.id) }
        let groups = MediaSample.group(candidates)
        for (index, group) in groups.enumerated() {
            try Task.checkCancellation()
            var scores: [String: Double] = [:]
            for sample in group {
                try Task.checkCancellation()
                guard
                    let item = library[sample.id]
                else { continue }

                scores[sample.id] = sample.score + autoreleasepool {
                    guard
                        let image = thumbnail(item, side: 512, manager: manager, options: options)
                    else { return 0 }

                    return eyeScore(image)
                }
            }
            result.similar.append(group.map(\.id).sorted { scores[$0, default: 0] > scores[$1, default: 0] })
            await progressAction(0.9 + 0.1 * Double(index + 1) / Double(groups.count))
        }
        return result
    }

    /*
     MARK: - Helpers
     */

    private static func thumbnail(
        _ item: PhotoItem, side: CGFloat, manager: PHImageManager, options: PHImageRequestOptions
    ) -> CGImage? {
        let image = Mutex<CGImage?>(nil)
        manager.requestImage(
            for: item.asset,
            targetSize: CGSize(width: side, height: side),
            contentMode: .aspectFit,
            options: options
        ) { result, _ in
            image.withLock { $0 = result?.cgImage }
        }
        return image.withLock { $0 }
    }

    private static func eyeScore(_ image: CGImage) -> Double {
        let request = VNDetectFaceLandmarksRequest()
        try? VNImageRequestHandler(cgImage: image).perform([request])
        for face in request.results ?? [] {
            guard
                let left = face.landmarks?.leftEye,
                let right = face.landmarks?.rightEye
            else { continue }

            let isClosed = [left, right].allSatisfy { eye in
                let horizontal = eye.normalizedPoints.map(\.x)
                let vertical = eye.normalizedPoints.map(\.y)
                let width = (horizontal.max() ?? 0) - (horizontal.min() ?? 0)
                let height = (vertical.max() ?? 0) - (vertical.min() ?? 0)
                return width > 0 && height < width * 0.16
            }
            if isClosed { return -0.55 }
        }
        return 0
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

    // Stream local resources only. A partial read can never establish a duplicate.
    private static func measure(_ resource: PHAssetResource, shouldHash: Bool) async throws -> (bytes: Int64, digest: String) {
        let manager = PHAssetResourceManager.default()
        let request = Mutex<PHAssetResourceDataRequestID?>(nil)
        let state = Mutex((bytes: Int64(0), hash: SHA256()))
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let options = PHAssetResourceRequestOptions()
                options.isNetworkAccessAllowed = false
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
