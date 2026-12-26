import AVFoundation
import Foundation
import ImageIO
import Photos

// Run with CompressionEligibility.swift, CompressionRecipe.swift, CompressionEncoder.swift,
// a photo and a video with audio.
@main
struct CompressionChecks {

    /*
     MARK: - Checks
     */

    static func main() async throws {
        checkEligibility()
        try checkStorage()
        precondition(CompressionRecipe(preset: .balanced).byteLimit == nil)
        precondition(CompressionRecipe(preset: .target, megabytes: 0).byteLimit == nil)
        precondition(CompressionRecipe(preset: .target, megabytes: Int.max).byteLimit == nil)
        precondition(CompressionRecipe(preset: .target, megabytes: 25).byteLimit == 25_000_000)
        let input = CommandLine.arguments
        let photo = try Data(contentsOf: URL(filePath: input[1]))
        let video = URL(filePath: input[2])
        let size = try video.resourceValues(forKeys: [.fileSizeKey]).fileSize!
        let original = AVURLAsset(url: video)
        for preset in CompressionRecipe.Preset.allCases {
            let recipe = CompressionRecipe(preset: preset, qualityCustom: 0.6, resolutionCustom: .medium, megabytes: 1)
            let image = try CompressionEncoder.photo(data: photo, recipe: recipe)
            let movie = try await CompressionEncoder.video(
                asset: original, bytesOriginal: Int64(size), recipe: recipe, progressAction: { _ in }
            )
            for result in [image, movie] {
                precondition(result.bytesCompressed > 0)
                if preset == .target {
                    let size = try result.file.resourceValues(forKeys: [.fileSizeKey]).fileSize
                    precondition(size == Int(result.bytesCompressed))
                    precondition(result.bytesCompressed <= 1_000_000 && result.savings > 0)
                }
                precondition(result.frameOriginal.width > 0 && result.frameCompressed.height > 0)
                print("\(preset.rawValue) \(result.file.pathExtension) \(result.bytesOriginal) -> \(result.bytesCompressed)")
                result.discard()
                precondition(!FileManager.default.fileExists(atPath: result.file.path))
            }
        }

        do {
            _ = try CompressionEncoder.photo(data: Data(), recipe: CompressionRecipe())
            preconditionFailure("Corrupted photo accepted")
        } catch CompressionError.unsupported {
            print("Invalid photo rejected")
        }
        let task = Task {
            try await CompressionEncoder.video(
                asset: original, bytesOriginal: Int64(size), recipe: CompressionRecipe(), progressAction: { _ in }
            )
        }
        task.cancel()
        do {
            let result = try await task.value
            result.discard()
            preconditionFailure("Expected cancellation")
        } catch is CancellationError {
            print("Cancellation received")
        }

        // Exercise the race where a cancel arrives after export but before
        // returning its temporary URL to the caller.
        let before = try temporaryOutputs()
        let interrupted = Task {
            try await CompressionEncoder.video(
                asset: original, bytesOriginal: Int64(size), recipe: CompressionRecipe(preset: .compact)
            ) { progress in
                if progress == 1 {
                    withUnsafeCurrentTask { $0?.cancel() }
                }
            }
        }
        do {
            let output = try await interrupted.value
            output.discard()
            preconditionFailure("Interrupted export was delivered")
        } catch is CancellationError {
            let after = try temporaryOutputs()
            precondition(after.subtracting(before).isEmpty)
            print("Late video cancellation discarded temporary output")
        }
    }

    private static func temporaryOutputs() throws -> Set<String> {
        let names = try FileManager.default.contentsOfDirectory(atPath: URL.temporaryDirectory.path)
        return Set(names.filter { $0.hasPrefix("PhotoCleaner-") && $0.hasSuffix(".mp4") })
    }

    private static func checkStorage() throws {
        try CompressionError.requireSpace(bytes: 42, available: 42)
        try CompressionError.requireSpace(bytes: 42, available: nil)
        do {
            try CompressionError.requireSpace(bytes: 42, available: 41)
            preconditionFailure("Accepted a copy larger than the free space")
        } catch CompressionError.storage {}

        let disk = NSError(domain: NSPOSIXErrorDomain, code: Int(ENOSPC))
        let nested = NSError(domain: "Export", code: 1, userInfo: [NSUnderlyingErrorKey: disk])
        precondition(CompressionError.isStorageFailure(nested))
        precondition(CompressionError.isStorageFailure(CocoaError(.fileWriteOutOfSpace)))
        precondition(CompressionError.isStorageFailure(AVError(.diskFull)))
        precondition(!CompressionError.isStorageFailure(CocoaError(.fileWriteNoPermission)))
        print("Storage checks passed for known size, unknown capacity, Cocoa, AVFoundation and nested ENOSPC")
    }

    private static func checkEligibility() {
        func allows(
            _ resources: [PHAssetResourceType], type: PHAssetMediaType = .image,
            subtypes: PHAssetMediaSubtype = [], hasRawImage: Bool = false
        ) -> Bool {
            CompressionEligibility.allows(type, subtypes: subtypes, resources: resources, hasRawImage: hasRawImage)
        }

        precondition(allows([.photo]))
        precondition(allows([.video], type: .video))
        precondition(!allows([]))
        precondition(!allows([.photo, .alternatePhoto]))
        precondition(!allows([.photo], hasRawImage: true))
        precondition(!allows([.photo, .pairedVideo]))
        precondition(!allows([.photo, .fullSizePhoto, .adjustmentData]))
        precondition(!allows([.video, .audio], type: .video))
        precondition(!allows([.photo], subtypes: .photoLive))
        precondition(!allows([.photo], subtypes: .photoDepthEffect))
        precondition(!allows([.video], type: .video, subtypes: .videoCinematic))
        precondition(!allows([.video], type: .video, subtypes: .spatialMedia))

        let marked: Set<String> = ["other", "original", "copy"]
        let keep = CompressionEligibility.markedIdentifiers(original: "original", copy: "copy", in: marked)
        precondition(marked.subtracting(keep) == ["other"])
        precondition(CompressionEligibility.markedIdentifiers(original: "one", copy: "two", in: marked).isEmpty)
        print("Compound originals protected, keep both preserves unrelated trash decisions")
    }
}
