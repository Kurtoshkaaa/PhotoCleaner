import AVFoundation
import Foundation
import Photos
import UniformTypeIdentifiers

nonisolated final class ShareInput: Sendable {

    /*
     MARK: - Properties
     */

    let file: URL
    let isMovie: Bool

    /*
     MARK: - Init
     */

    private init(file: URL, isMovie: Bool) {
        self.file = file
        self.isMovie = isMovie
    }

    deinit { try? FileManager.default.removeItem(at: file) }

    /*
     MARK: - Actions
     */

    @MainActor
    static func load(_ provider: NSItemProvider?) async throws -> ShareInput {
        guard
            let provider,
            let type = provider.registeredTypeIdentifiers.compactMap({ UTType($0) }).first(where: {
                $0.conforms(to: .movie) || $0.conforms(to: .image)
            })
        else { throw CompressionError.unsupported }

        let isMovie = type.conforms(to: .movie)
        let suffix = type.preferredFilenameExtension ?? (isMovie ? "mov" : "jpg")
        return try await withCheckedThrowingContinuation { continuation in
            provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { url, error in
                guard
                    let url,
                    url.isFileURL
                else {
                    continuation.resume(throwing: error ?? CompressionError.unavailable)
                    return
                }

                // The provider only guarantees access inside this callback. Never modify its URL.
                let file = URL.temporaryDirectory.appending(path: UUID().uuidString).appendingPathExtension(suffix)
                do {
                    let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                    guard
                        values.isRegularFile == true,
                        values.isSymbolicLink != true
                    else { throw CompressionError.unsupported }

                    try FileManager.default.copyItem(at: url, to: file)
                    continuation.resume(returning: ShareInput(file: file, isMovie: isMovie))
                } catch {
                    try? FileManager.default.removeItem(at: file)
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    @concurrent
    func encode(
        preset: CompressionRecipe.Preset, megabytes: Int = 10,
        progressAction: @Sendable @escaping (Double) async -> Void
    ) async throws -> CompressionOutput {
        try Task.checkCancellation()
        let recipe = CompressionRecipe(preset: preset, megabytes: megabytes)
        if isMovie {
            guard
                let bytes = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                bytes > 0
            else { throw CompressionError.unavailable }

            return try await CompressionEncoder.video(
                asset: AVURLAsset(url: file), bytesOriginal: Int64(bytes), recipe: recipe, progressAction: progressAction
            )
        }
        let data = try Data(contentsOf: file, options: .mappedIfSafe)
        return try CompressionEncoder.photo(data: data, recipe: recipe)
    }

    @concurrent
    func saveCopy(_ output: CompressionOutput) async throws {
        guard
            output.savings > 0,
            await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized
        else { throw CompressionError.unavailable }

        let kind: PHAssetResourceType = isMovie ? .video : .photo
        try Task.checkCancellation()
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.forAsset().addResource(with: kind, fileURL: output.file, options: nil)
        }
    }
}
