import AVFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers

nonisolated struct CompressionOutput: Sendable {

    /*
     MARK: - Properties
     */

    let file: URL
    let bytesOriginal: Int64
    let bytesCompressed: Int64
    let frameOriginal: CGImage
    let frameCompressed: CGImage

    var savings: Int64 { bytesOriginal - bytesCompressed }

    /*
     MARK: - Actions
     */

    func discard() {
        try? FileManager.default.removeItem(at: file)
    }
}

nonisolated enum CompressionError: LocalizedError {
    case unavailable, unsupported, changed, verification, protected, limit, storage

    var errorDescription: String? {
        switch self {
        case .storage: String(localized: "Not enough space for the copy. Free some space and try again. The original is safe.")
        case .limit: String(localized: "Couldn’t fit the entire file under this limit. Try a larger size.")
        case .unavailable: String(localized: "Open the original in Photos to download it to this device, then try again.")
        case .unsupported: String(localized: "This file can’t be compressed with these settings. Try a different quality or file.")
        case .changed: String(localized: "The original changed or is no longer available. Please select it again.")
        case .verification: String(localized: "Couldn’t verify the saved copy in Photos. The original is safe.")
        case .protected: String(localized: "This original is protected. Both files will stay in Photos.")
        }
    }

    /*
     MARK: - Helpers
     */

    static func requireSpace(bytes: Int64, available: Int64?) throws {
        if
            let available,
            available < bytes
        {
            throw Self.storage
        }
    }

    static func isStorageFailure(_ error: Error) -> Bool {
        if case Self.storage = error { return true }
        var current: NSError? = error as NSError
        for _ in 0..<5 {
            guard
                let value = current
            else { return false }

            if
                value.domain == NSCocoaErrorDomain,
                value.code == NSFileWriteOutOfSpaceError
            {
                return true
            }
            if
                value.domain == NSPOSIXErrorDomain,
                value.code == Int(ENOSPC)
            {
                return true
            }
            if (value as? AVError)?.code == .diskFull { return true }
            current = value.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        return false
    }
}

nonisolated enum CompressionEncoder {

    /*
     MARK: - Photos
     */

    static func photo(data: Data, recipe: CompressionRecipe) throws -> CompressionOutput {
        try Task.checkCancellation()
        guard
            let source = CGImageSourceCreateWithData(data as CFData, nil),
            CGImageSourceGetCount(source) == 1
        else { throw CompressionError.unsupported }

        let url = temporaryFile(extension: "jpg")
        do {
            let original = try thumbnail(from: source, size: 1_280)
            let limit = try getLimit(recipe, original: Int64(data.count))
            try writePhoto(from: source, to: url, recipe: recipe, limit: limit)
            try Task.checkCancellation()
            guard
                let copy = CGImageSourceCreateWithURL(url as CFURL, nil)
            else { throw CompressionError.unsupported }

            return CompressionOutput(
                file: url, bytesOriginal: Int64(data.count), bytesCompressed: try fileSize(url),
                frameOriginal: original, frameCompressed: try thumbnail(from: copy, size: 1_280)
            )
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }

    private static func writePhoto(
        from source: CGImageSource, to file: URL, recipe: CompressionRecipe, limit: Int64?
    ) throws {
        var edge = recipe.edgeMaximum
        while edge >= 320 {
            try Task.checkCancellation()
            let nextEdge: Int? = try autoreleasepool {
                let image = try thumbnail(from: source, size: edge)
                try encode(image, quality: recipe.quality, to: file)
                guard
                    let limit,
                    try fileSize(file) > limit
                else { return nil }

                // Find the highest quality within the byte budget before reducing dimensions.
                var low = 0.46
                var high = recipe.quality
                try encode(image, quality: low, to: file)
                let bytes = try fileSize(file)
                if bytes > limit {
                    let ratio = sqrt(Double(limit) / Double(bytes))
                    return max(0, Int(Double(edge) * ratio * 0.92))
                }

                for _ in 0..<5 {
                    let candidate = (low + high) / 2
                    try encode(image, quality: candidate, to: file)
                    if try fileSize(file) <= limit {
                        low = candidate
                    } else {
                        high = candidate
                    }
                }
                try encode(image, quality: low, to: file)
                guard
                    try fileSize(file) <= limit
                else { throw CompressionError.limit }

                return nil
            }
            guard
                let nextEdge
            else { return }

            edge = nextEdge
        }
        throw CompressionError.limit
    }

    private static func encode(_ image: CGImage, quality: Double, to file: URL) throws {
        try Task.checkCancellation()
        if FileManager.default.fileExists(atPath: file.path) {
            try FileManager.default.removeItem(at: file)
        }
        guard
            let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw CompressionError.unsupported }

        let options = [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
        CGImageDestinationAddImage(destination, image, options)
        guard
            CGImageDestinationFinalize(destination)
        else { throw CompressionError.unsupported }

    }

    private static func thumbnail(from source: CGImageSource, size: Int) throws -> CGImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: size
        ]
        guard
            let frame = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { throw CompressionError.unsupported }

        return frame
    }

    /*
     MARK: - Video
     */

    static func video(
        asset: AVAsset, audioMix: AVAudioMix? = nil, bytesOriginal: Int64, recipe: CompressionRecipe,
        progressAction: @Sendable @escaping (Double) async -> Void
    ) async throws -> CompressionOutput {
        try Task.checkCancellation()
        let duration = try await asset.load(.duration)
        guard
            duration.seconds.isFinite,
            duration.seconds > 0
        else { throw CompressionError.unsupported }

        let limit = try getLimit(recipe, original: bytesOriginal)
        let presets = limit.map { recipe.getVideoPresets(seconds: duration.seconds, limit: $0) } ?? [recipe.resolution.exportPreset]
        for (index, preset) in presets.enumerated() {
            try Task.checkCancellation()
            do {
                let output = try await exportVideo(
                    asset: asset, duration: duration, audioMix: audioMix, bytesOriginal: bytesOriginal,
                    preset: preset, limit: limit
                ) { fraction in
                    await progressAction((Double(index) + fraction) / Double(presets.count))
                }
                await progressAction(1)
                if Task.isCancelled {
                    output.discard()
                    throw CancellationError()
                }
                return output
            } catch {
                try Task.checkCancellation()
                if CompressionError.isStorageFailure(error) { throw CompressionError.storage }
                guard
                    limit != nil
                else { throw error }

            }
        }
        throw CompressionError.limit
    }

    private static func exportVideo(
        asset: AVAsset, duration: CMTime, audioMix: AVAudioMix?, bytesOriginal: Int64, preset: String, limit: Int64?,
        progressAction: @Sendable @escaping (Double) async -> Void
    ) async throws -> CompressionOutput {
        guard
            let session = AVAssetExportSession(asset: asset, presetName: preset),
            session.supportedFileTypes.contains(.mp4)
        else { throw CompressionError.unsupported }

        // Photos receives capture metadata explicitly. A shared export should not
        // silently carry an embedded location from the input video.
        session.metadata = []
        session.metadataItemFilter = AVMetadataItemFilter.forSharing()
        session.audioMix = audioMix
        if let limit { session.fileLengthLimit = limit }
        let url = temporaryFile(extension: "mp4")
        let states = session.states(updateInterval: 0.20)
        let observer = Task {
            for await state in states {
                if case .exporting(let progress) = state {
                    await progressAction(progress.fractionCompleted)
                }
            }
        }
        defer { observer.cancel() }

        do {
            try await session.export(to: url, as: .mp4)
            try Task.checkCancellation()
            let bytes = try fileSize(url)
            if
                let limit,
                bytes > limit
            {
                throw CompressionError.limit
            }
            let copy = AVURLAsset(url: url)
            let durationCopy = try await copy.load(.duration)
            let hasAudio = try await !asset.loadTracks(withMediaType: .audio).isEmpty
            let copyHasAudio = try await !copy.loadTracks(withMediaType: .audio).isEmpty
            guard
                abs(durationCopy.seconds - duration.seconds) < (limit == nil ? 0.5 : 0.1),
                !hasAudio || copyHasAudio
            else { throw CompressionError.unsupported }

            let time = CMTime(seconds: min(1, duration.seconds / 3), preferredTimescale: 600)
            let original = try await frame(from: asset, at: time)
            let compressed = try await frame(from: copy, at: time)
            try Task.checkCancellation()
            return CompressionOutput(
                file: url, bytesOriginal: bytesOriginal, bytesCompressed: bytes,
                frameOriginal: original, frameCompressed: compressed
            )
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }

    private static func frame(from asset: AVAsset, at time: CMTime) async throws -> CGImage {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 1_280, height: 1_280)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        return try await generator.image(at: time).image
    }

    /*
     MARK: - Helpers
     */

    private static func getLimit(_ recipe: CompressionRecipe, original: Int64) throws -> Int64? {
        guard
            recipe.preset == .target
        else { return nil }

        guard
            let limit = recipe.byteLimit,
            original > 1
        else { throw CompressionError.limit }

        return min(limit, original - 1)
    }

    private static func temporaryFile(extension suffix: String) -> URL {
        URL.temporaryDirectory.appending(path: "PhotoCleaner-\(UUID().uuidString).\(suffix)")
    }

    private static func fileSize(_ file: URL) throws -> Int64 {
        guard
            // JPEG quality passes reuse the same path. Read a fresh stat for every candidate.
            let size = try URL(filePath: file.path).resourceValues(forKeys: [.fileSizeKey]).fileSize,
            size > 0
        else { throw CompressionError.unsupported }

        return Int64(size)
    }
}
