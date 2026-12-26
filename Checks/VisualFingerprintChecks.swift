import CoreGraphics
import Foundation

@main
struct VisualFingerprintChecks {

    /*
     MARK: - Checks
     */

    static func main() {
        let source = makePrint(offset: 0)
        let other = makePrint(offset: 2)
        let reversed = makePrint(offset: 0, isReversed: true)
        precondition(source.distance(to: source, featureDistance: nil) == 0)
        precondition(source.distance(to: other, featureDistance: nil).isFinite)
        precondition(!source.distance(to: reversed, featureDistance: 0).isFinite)
        precondition(!source.distance(to: reversed, featureDistance: .nan).isFinite)
        precondition(!source.distance(to: reversed, featureDistance: 0.27).isFinite)
        print("Visual ranking checks passed for close, unrelated and degenerate matches")
    }

    /*
     MARK: - Helpers
     */

    private static func makePrint(offset: Int, isReversed: Bool = false) -> VisualFingerprint {
        let canvas = CGContext(data: nil, width: 180, height: 100, bitsPerComponent: 8, bytesPerRow: 720,
                               space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        canvas.setFillColor(red: 0, green: 0.1, blue: 1, alpha: 1)
        canvas.fill(CGRect(x: 0, y: 0, width: 180, height: 100))
        canvas.setFillColor(red: 1, green: 0.5, blue: 0, alpha: 1)
        canvas.fill(CGRect(x: isReversed ? 90 : 0, y: 0, width: 90 + offset, height: 100))
        return VisualFingerprint(canvas.makeImage()!)!
    }
}
