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
    case unavailable, unsupported, changed, verification, protected

    var errorDescription: String? {
        switch self {
        case .unavailable: String(localized: "Open the original in Photos to download it to this device, then try again.")
        case .unsupported: String(localized: "This file can’t be compressed with these settings. Try a different quality or file.")
        case .changed: String(localized: "The original changed or is no longer available. Please select it again.")
        case .verification: String(localized: "Couldn’t verify the saved copy in Photos. The original is safe.")
        case .protected: String(localized: "This original is protected. Both files will stay in Photos.")
        }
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
            try autoreleasepool {
                let image = try thumbnail(from: source, size: recipe.edgeMaximum)
                guard
                    let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
                else { throw CompressionError.unsupported }

                let options = [kCGImageDestinationLossyCompressionQuality: recipe.quality] as CFDictionary
                CGImageDestinationAddImage(destination, image, options)
                guard
                    CGImageDestinationFinalize(destination)
                else { throw CompressionError.unsupported }

            }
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
            duration.seconds > 0,
            let session = AVAssetExportSession(asset: asset, presetName: recipe.resolution.exportPreset),
            session.supportedFileTypes.contains(.mp4)
        else { throw CompressionError.unsupported }

        session.audioMix = audioMix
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
            let copy = AVURLAsset(url: url)
            let durationCopy = try await copy.load(.duration)
            let hasAudio = try await !asset.loadTracks(withMediaType: .audio).isEmpty
            let copyHasAudio = try await !copy.loadTracks(withMediaType: .audio).isEmpty
            guard
                abs(durationCopy.seconds - duration.seconds) < 0.5,
                !hasAudio || copyHasAudio
            else { throw CompressionError.unsupported }

            let time = CMTime(seconds: min(1, duration.seconds / 3), preferredTimescale: 600)
            let original = try await frame(from: asset, at: time)
            let compressed = try await frame(from: copy, at: time)
            try Task.checkCancellation()
            return CompressionOutput(
                file: url, bytesOriginal: bytesOriginal, bytesCompressed: try fileSize(url),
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

    private static func temporaryFile(extension suffix: String) -> URL {
        URL.temporaryDirectory.appending(path: "PhotoCleaner-\(UUID().uuidString).\(suffix)")
    }

    private static func fileSize(_ file: URL) throws -> Int64 {
        guard
            let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize,
            size > 0
        else { throw CompressionError.unsupported }

        return Int64(size)
    }
}
