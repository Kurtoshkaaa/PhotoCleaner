import CoreGraphics
import Foundation

nonisolated enum FrameSharpness {

    /*
     MARK: - Helpers
     */

    // Score frames at one common scale. Flat and clipped areas contribute
    // nothing so a blank intro is never recommended over a detailed frame.
    static func measure(_ image: CGImage) -> Double {
        let size = 128
        guard
            let context = CGContext(
                data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ),
            let data = context.data
        else { return 0 }

        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
        let pixels = data.assumingMemoryBound(to: UInt8.self)
        var energy = 0.0
        for row in 1..<(size - 1) {
            for column in 1..<(size - 1) {
                let center = row * size + column
                let neighbors = Int(pixels[center - size]) + Int(pixels[center + size])
                    + Int(pixels[center - 1]) + Int(pixels[center + 1])
                let difference = min(200, abs(4 * Int(pixels[center]) - neighbors))
                energy += Double(difference * difference)
            }
        }
        return energy / Double(size * size)
    }
}
