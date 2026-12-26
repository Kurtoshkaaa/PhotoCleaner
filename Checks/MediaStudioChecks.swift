import CoreGraphics
import Foundation

// Compile with FrameSharpness.swift, ScreenshotLayout.swift and VideoAlignment.swift.
@main
struct MediaStudioChecks {

    /*
     MARK: - Checks
     */

    static func main() async throws {
        let scene = makeImage(width: 256, height: 1400)
        let first = scene.cropping(to: CGRect(x: 0, y: 0, width: 256, height: 800))!
        let second = scene.cropping(to: CGRect(x: 0, y: 600, width: 256, height: 800))!
        let flat = makeImage(width: 256, height: 800, isFlat: true)
        let join = try ScreenshotLayout.suggest([first, second])
        precondition(join.countMatched == 1)
        let copy = try await ScreenshotLayout.render(join.pages)
        precondition(copy.height == 1400 && copy.width == 256)
        let third = scene.cropping(to: CGRect(x: 0, y: 300, width: 256, height: 800))!
        let triple = try ScreenshotLayout.suggest([first, third, second])
        precondition(triple.countMatched == 2)
        let result = try await ScreenshotLayout.render(triple.pages)
        precondition(result.height == 1400)
        let noMatch = try ScreenshotLayout.suggest([flat, flat])
        precondition(noMatch.countMatched == 0)
        let portrait = try ScreenshotLayout.suggest([first])
        precondition(portrait.pages[0].trim.top > 0 && portrait.pages[0].trim.bottom > 0)
        print("Single crop, two/three screenshot joins and flat rejection passed")

        let sharp = FrameSharpness.measure(first)
        precondition(sharp > 1 && FrameSharpness.measure(flat) == 0)
        print("Frame sharpness passed")

        let original = makeTimeline(0..<30)
        let excerpt = makeTimeline(8..<23, delta: 2)
        let unrelated = makeTimeline(0..<15, delta: 125)
        let match = original.align(to: excerpt)
        precondition((match?.score ?? 0) > 0.97)
        precondition(abs((match?.offset ?? 0) - 8) <= 0.5)
        precondition(excerpt.align(to: original)?.offset == match.map { -$0.offset })
        precondition(original.align(to: unrelated) == nil)
        precondition(original.align(to: makeTimeline(0..<30, delta: 3))?.difference == 3)
        precondition(original.align(to: makeTimeline(0..<3)) == nil)
        let shifted = original.align(to: makeTimeline(3..<33))
        precondition(shifted?.offset == 3)
        let flatClip = VideoAlignment(samples: Array(repeating: .init(Array(repeating: 0, count: 144)), count: 12), duration: 12)
        precondition(flatClip.align(to: flatClip) == nil)
        print("Video excerpt alignment, re-encoding, insufficient data and non-match passed")
    }

    /*
     MARK: - Helpers
     */

    private static func makeImage(width: Int, height: Int, isFlat: Bool = false) -> CGImage {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
        let bytes = context.data!.assumingMemoryBound(to: UInt8.self)
        var state: UInt64 = 17
        for offset in 0..<(width * height) {
            state = state &* 6364136223846793005 &+ 1
            bytes[offset] = isFlat ? 75 : UInt8(state >> 56)
        }
        return context.makeImage()!
    }

    private static func makeTimeline(_ range: Range<Int>, delta: Int = 0) -> VideoAlignment {
        let samples = range.map { index in
            VideoAlignment.Sample([UInt8](repeating: UInt8((index * 47) % 112 + delta), count: 144))
        }
        return VideoAlignment(samples: samples, duration: Double(samples.count))
    }
}
