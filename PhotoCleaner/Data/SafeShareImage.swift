import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

nonisolated struct SafeShareImage: Sendable {

    /*
     MARK: - Properties
     */

    struct Copy: Identifiable, Sendable {
        let id = UUID()
        let jpeg: Data
        let preview: CGImage
    }

    let image: CGImage
    let regions: [SafeShareMask]
    let isComplete: Bool

    /*
     MARK: - Actions
     */

    @concurrent
    static func prepare(data: Data, orientation: CGImagePropertyOrientation) async throws -> Self {
        try Task.checkCancellation()
        let image = try decode(data, orientation: orientation)
        let detection = try SafeShareMask.detect(in: image)
        return Self(image: image, regions: detection.regions, isComplete: detection.isComplete)
    }

    @concurrent
    func export(masks: [SafeShareMask]) async throws -> Copy {
        try Task.checkCancellation()
        let data = try render(masks)
        try Task.checkCancellation()
        guard
            let output = CGImageSourceCreateWithData(data as CFData, nil),
            CGImageSourceGetCount(output) == 1,
            let properties = CGImageSourceCopyPropertiesAtIndex(output, 0, nil) as? [CFString: Any],
            properties[kCGImagePropertyGPSDictionary] == nil,
            hasOnlyImageProperties(properties),
            properties[kCGImagePropertyIPTCDictionary] == nil,
            properties[kCGImagePropertyTIFFDictionary] == nil,
            let preview = CGImageSourceCreateImageAtIndex(output, 0, nil)
        else { throw RenderError.invalid }

        return Copy(jpeg: data, preview: preview)
    }

    /*
     MARK: - Helpers
     */

    // Image I/O may synthesize a new Exif section with only pixel dimensions and sRGB.
    private func hasOnlyImageProperties(_ properties: [CFString: Any]) -> Bool {
        guard
            let values = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
        else { return properties[kCGImagePropertyExifDictionary] == nil }

        let allowed: Set<CFString> = [kCGImagePropertyExifColorSpace, kCGImagePropertyExifPixelXDimension, kCGImagePropertyExifPixelYDimension]
        return values.keys.allSatisfy(allowed.contains)
    }

    private enum RenderError: Error {
        case invalid
    }

    private static func decode(_ data: Data, orientation: CGImagePropertyOrientation) throws -> CGImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 4096
        ]
        guard
            let source = CGImageSourceCreateWithData(data as CFData, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { throw RenderError.invalid }

        if orientation == .up { return image }
        let upright = CIImage(cgImage: image).oriented(orientation)
        guard
            let result = CIContext().createCGImage(upright, from: upright.extent)
        else { throw RenderError.invalid }

        return result
    }

    // Draw a fresh, opaque bitmap. No source file properties, text or editable layers are shared.
    private func render(_ masks: [SafeShareMask]) throws -> Data {
        guard
            let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(data: nil, width: image.width, height: image.height,
                                    bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw RenderError.invalid }

        let size = CGSize(width: image.width, height: image.height)
        let frame = CGRect(origin: .zero, size: size)
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(frame)
        context.draw(image, in: frame)
        context.setShouldAntialias(false)
        context.setFillColor(gray: 0, alpha: 1)
        for mask in masks {
            let rect = mask.getBounds(in: size).integral.intersection(frame)
            guard
                !rect.isEmpty
            else { throw RenderError.invalid }

            context.fill(CGRect(x: rect.minX, y: size.height - rect.maxY, width: rect.width, height: rect.height))
        }
        try Task.checkCancellation()
        let bytes = NSMutableData()
        guard
            let imageFinal = context.makeImage(),
            let writer = CGImageDestinationCreateWithData(bytes, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw RenderError.invalid }

        CGImageDestinationAddImage(writer, imageFinal, [kCGImageDestinationLossyCompressionQuality: 0.94] as CFDictionary)
        guard
            CGImageDestinationFinalize(writer)
        else { throw RenderError.invalid }

        return bytes as Data
    }
}
