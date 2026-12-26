import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Build with SafeShareImage, SafeShareMask, PhotoInsights and PhotoTopics. Uses no personal images.
@main
struct SafeShareChecks {

    /*
     MARK: - Checks
     */

    static func main() async throws {
        try await checkCodeFallback()
        let detector = try NSDataDetector(types: NSTextCheckingResult.CheckingType.phoneNumber.rawValue)
        for line in ["Calle Bailén 75", "ул. Строителей, 12", "123 Apple Street", "test@example.com", "+1 (212) 555-0100"] {
            precondition(SafeShareMask.classify(line, detector: detector) == .contact)
        }
        for plate in ["ABC 1234", "1234 BCD", "А123ВК77", "AB-5678"] {
            precondition(SafeShareMask.classify(plate, detector: detector) == .number)
        }
        precondition(SafeShareMask.classify("A quiet afternoon", detector: detector) == .text)

        let rect = CGRect(x: 0.05, y: 0.72, width: 0.14, height: 0.16)
        let mask = SafeShareMask(kind: .face, visionRect: rect)
        precondition(mask.rect.contains(CGPoint(x: 0.12, y: 0.20)))
        let manual = SafeShareMask(rect: CGRect(x: 1.1, y: 0.77, width: -0.4, height: 0.62))
        precondition(manual.rect.maxX == 1 && manual.rect.maxY == 1)

        let data = sample()
        let source = CGImageSourceCreateWithData(data as CFData, nil)!
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as! [CFString: Any]
        precondition(properties[kCGImagePropertyGPSDictionary] != nil)
        let image = try await SafeShareImage.prepare(data: data, orientation: .right)
        let result = try await image.export(masks: [mask, manual])
        precondition(result.preview.width == 200 && result.preview.height == 300)
        let cleaned = CGImageSourceCreateWithData(result.jpeg as CFData, nil)!
        let cleanedProperties = CGImageSourceCopyPropertiesAtIndex(cleaned, 0, nil) as! [CFString: Any]
        precondition(cleanedProperties[kCGImagePropertyGPSDictionary] == nil)
        precondition(cleanedProperties[kCGImagePropertyTIFFDictionary] == nil)
        let pixels = CGContext(data: nil, width: 200, height: 300, bitsPerComponent: 8, bytesPerRow: 800,
                               space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        pixels.draw(result.preview, in: CGRect(x: 0, y: 0, width: 200, height: 300))
        let bytes = pixels.data!.assumingMemoryBound(to: UInt8.self)
        precondition(bytes[60 * 800 + 24 * 4] < 10)
        precondition(bytes[264 * 800 + 180 * 4] < 10)
        precondition(bytes[245 * 800 + 24 * 4] > 245)
        print("Passed contact and plate matching, orientation, manual and automatic mask placement, metadata stripping")
    }

    /*
     MARK: - Helpers
     */

    private static func checkCodeFallback() async throws {
        let generator = CIFilter.qrCodeGenerator()
        generator.message = Data("Sample ticket".utf8)
        let code = generator.outputImage!.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
            .transformed(by: CGAffineTransform(translationX: 350, y: 35))
        let background = CIImage(color: .white).cropped(to: CGRect(x: 0, y: 0, width: 700, height: 460))
        let image = CIContext().createCGImage(code.composited(over: background), from: background.extent)!
        let masks = SafeShareMask.detectCodes(in: image)
        precondition(masks.count == 1 && masks[0].kind == .code)
        let box = masks[0].getBounds(in: background.extent.size)
        precondition(box.contains(CGPoint(x: code.extent.midX, y: background.extent.height - code.extent.midY)))

        let input = SafeShareImage(image: image, regions: masks, isComplete: true)
        let output = try await input.export(masks: masks)
        precondition(SafeShareMask.detectCodes(in: output.preview).isEmpty)
        print("Passed fallback QR detection, coordinate conversion and redaction")
    }

    private static func sample() -> Data {
        let context = CGContext(data: nil, width: 300, height: 200, bitsPerComponent: 8, bytesPerRow: 1200,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 300, height: 200))
        let data = NSMutableData()
        let writer = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
        let metadata: [CFString: Any] = [
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 1, kCGImagePropertyGPSLatitudeRef: "N"],
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFArtist: "Sample"]
        ]
        CGImageDestinationAddImage(writer, context.makeImage()!, metadata as CFDictionary)
        precondition(CGImageDestinationFinalize(writer))
        return data as Data
    }
}
