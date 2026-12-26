import CoreGraphics
import Foundation

nonisolated struct VisualFingerprint {

    /*
     MARK: - Properties
     */

    private static let side = 16
    private let pixels: [UInt8]

    /*
     MARK: - Init
     */

    init?(_ image: CGImage) {
        let side = Self.side
        var colors = [UInt8](repeating: 0, count: side * side * 4)
        let isRendered = colors.withUnsafeMutableBytes { bytes in
            guard
                let context = CGContext(
                    data: bytes.baseAddress, width: side, height: side,
                    bitsPerComponent: 8, bytesPerRow: 4 * side, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
                )
            else { return false }

            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard
            isRendered
        else { return nil }

        pixels = colors
    }

    /*
     MARK: - Helpers
     */

    // A missing or degenerate feature print must not rank unrelated pictures as identical.
    func distance(to other: Self, featureDistance: Float?) -> Float {
        var difference = 0
        var detail = 0
        for index in stride(from: 0, to: pixels.count, by: 4) {
            for channel in index..<(index + 3) {
                let delta = Int(pixels[channel]) - Int(other.pixels[channel])
                difference += abs(delta)
                if (index / 4) % Self.side != 0 {
                    detail += abs(delta - Int(pixels[channel - 4]) + Int(other.pixels[channel - 4]))
                }
            }
        }
        let scale = Float(Self.side * Self.side * 3 * 255)
        let layout = (Float(difference) + 0.55 * Float(detail)) / scale
        if layout < 0.10 { return layout * 3 }
        guard
            let featureDistance,
            featureDistance.isFinite,
            featureDistance > 0.0001,
            featureDistance < 0.76,
            layout < 0.40
        else { return .infinity }

        let score = featureDistance + 0.65 * layout
        return score < 0.90 ? max(0.30, score) : .infinity
    }
}
