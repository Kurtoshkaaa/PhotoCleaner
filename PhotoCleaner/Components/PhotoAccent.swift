import SwiftUI

nonisolated enum PhotoAccent {

    /*
     MARK: - Helpers
     */

    // Reuse the card's decoded pixels. No second Photos request, including for iCloud images.
    @concurrent
    static func sample(_ source: CGImage) async -> Color? {
        let side = 8
        guard
            let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8,
                                    bytesPerRow: side * 4, space: space,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
            let pixels = context.data?.assumingMemoryBound(to: UInt8.self)
        else { return nil }

        context.interpolationQuality = .medium
        context.draw(source, in: CGRect(x: 0, y: 0, width: side, height: side))

        // Favor vivid patches over neutral backgrounds and shadows.
        var color = SIMD3<Double>.zero
        var total = 0.0
        for offset in stride(from: 0, to: side * side * 4, by: 4) {
            let sample = SIMD3(Double(pixels[offset]), Double(pixels[offset + 1]), Double(pixels[offset + 2]))
            let contrast = sample.max() - sample.min()
            let weight = contrast * contrast
            color += sample * weight
            total += weight
        }
        guard
            total > 0,
            color.max() > total * 20
        else { return nil }

        color /= color.max()
        return Color(red: color.x, green: color.y, blue: color.z)
    }
}
