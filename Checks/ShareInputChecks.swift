import Foundation
import UniformTypeIdentifiers

// Build with ShareInput.swift, CompressionRecipe.swift, CompressionEncoder.swift.
// Provide a JPEG and an MP4 test fixture. Nothing is saved to Photos.
@main
struct ShareInputChecks {

    /*
     MARK: - Checks
     */

    @MainActor
    static func main() async throws {
        let files = CommandLine.arguments
        try await check(URL(filePath: files[1]), type: .jpeg)
        try await check(URL(filePath: files[2]), type: .mpeg4Movie)
        do {
            _ = try await ShareInput.load(nil)
            preconditionFailure("Expected an unsupported input error")
        } catch CompressionError.unsupported {}
        print("Passed photo and video imports, compression, source integrity and input rejection")
    }

    @MainActor
    private static func check(_ file: URL, type: UTType) async throws {
        let original = try Data(contentsOf: file)
        let provider = NSItemProvider()
        provider.registerFileRepresentation(forTypeIdentifier: type.identifier, fileOptions: [], visibility: .all) { complete in
            complete(file, false, nil)
            return nil
        }
        let source = try await ShareInput.load(provider)
        precondition(source.file != file && source.isMovie == type.conforms(to: .movie))
        let output = try await source.encode(preset: .balanced) { _ in }
        precondition(output.bytesOriginal == Int64(original.count) && output.bytesCompressed > 0)
        output.discard()
        let limited = try await source.encode(preset: .target, megabytes: 1) { _ in }
        precondition(limited.bytesCompressed <= 1_000_000 && limited.bytesCompressed > 0)
        limited.discard()
        let checked = try Data(contentsOf: file)
        precondition(checked == original)
    }
}
