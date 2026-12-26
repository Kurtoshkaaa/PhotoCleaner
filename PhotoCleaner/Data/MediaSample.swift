import CoreGraphics
import Foundation
import Photos
import Vision

nonisolated struct MediaSample: Codable {

    /*
     MARK: - Properties
     */

    enum Eyes: String, Codable {
        case unknown, open, closed
    }

    let id: String
    let date: Date?
    let score: Double
    let sharpness: Double
    let exposure: Double
    let pixels: Int
    var eyes: Eyes?
    var luminance: Double?
    var clipping: Double?
    var burstID: String?

    var scoreAdjusted: Double { score - (eyes == .closed ? 0.55 : 0) - (clipping ?? 0) * 0.4 }
    let isBlurry: Bool
    let signature: UInt64
    let tones: [UInt8]
    let aspect: Double

    /*
     MARK: - Init
     */

    init?(item: PhotoItem, image: CGImage) {
        guard
            let pixels = Self.grayPixels(image, side: 128),
            let tones = Self.grayPixels(image, side: 9)
        else { return nil }

        var signature: UInt64 = 0
        for row in 0..<8 {
            for column in 0..<8 {
                let index = row * 9 + column
                signature = signature << 1 | (tones[index] > tones[index + 1] ? 1 : 0)
            }
        }

        var sum: Double = 0
        var energy: Double = 0
        for row in 1..<127 {
            for column in 1..<127 {
                let index = row * 128 + column
                let center = Int(pixels[index])
                let horizontal = Int(pixels[index - 1]) + Int(pixels[index + 1])
                let vertical = Int(pixels[index - 128]) + Int(pixels[index + 128])
                let laplacian = center * 4 - horizontal - vertical
                energy += Double(laplacian * laplacian)
                sum += Double(center)
            }
        }

        let sharpness = energy / (126 * 126)
        let exposure = 1 - abs(sum / (126 * 126) - 128) / 128
        let megapixels = Double(item.asset.pixelWidth * item.asset.pixelHeight) / 1_000_000
        self.burstID = item.asset.burstIdentifier
        self.luminance = sum / (126 * 126)
        self.clipping = Double(pixels.filter { $0 < 6 || $0 > 249 }.count) / Double(pixels.count)
        self.sharpness = sharpness
        self.exposure = exposure
        self.pixels = item.asset.pixelWidth * item.asset.pixelHeight
        self.id = item.id
        self.date = item.asset.creationDate
        self.signature = signature
        self.tones = tones
        self.aspect = Double(item.asset.pixelWidth) / Double(max(1, item.asset.pixelHeight))
        self.isBlurry = sharpness < 65 && !item.isScreenshot
        self.score = min(1, log1p(sharpness) / 9) + exposure * 0.32 + min(1, megapixels / 24) * 0.2
    }

    /*
     MARK: - Helpers
     */

    static func getEyeStatus(_ face: VNFaceObservation) -> Eyes {
        guard
            let left = face.landmarks?.leftEye,
            let right = face.landmarks?.rightEye
        else { return .unknown }

        let ratios = [left, right].compactMap { eye -> CGFloat? in
            let horizontal = eye.normalizedPoints.map(\.x)
            let vertical = eye.normalizedPoints.map(\.y)
            let width = (horizontal.max() ?? 0) - (horizontal.min() ?? 0)
            let height = (vertical.max() ?? 0) - (vertical.min() ?? 0)
            return width > 0 ? height / width : nil
        }
        guard
            ratios.count == 2
        else { return .unknown }

        if ratios.allSatisfy({ $0 < 0.16 }) { return .closed }
        if ratios.allSatisfy({ $0 > 0.23 }) { return .open }
        return .unknown
    }

    // Only explain a comparative advantage actually measured for this group.
    func recommendation(comparedTo others: ArraySlice<Self>) -> String? {
        guard
            !others.isEmpty
        else { return nil }

        if
            eyes == .open,
            others.contains(where: { $0.eyes == .closed })
        {
            return "Eyes appear open"
        }
        if
            let clipping,
            others.allSatisfy({ ($0.clipping ?? 0) > clipping + 0.15 })
        {
            return "More detail in shadows and highlights"
        }
        if others.allSatisfy({ sharpness > $0.sharpness * 1.1 }) {
            return "Sharper"
        }
        if others.allSatisfy({ pixels > $0.pixels }) {
            return "Higher resolution"
        }
        if others.allSatisfy({ exposure > $0.exposure + 0.1 }) {
            return "Balanced exposure"
        }
        return nil
    }

    static func getDominantHue(_ image: CGImage) -> PhotoHue? {
        var pixels = [UInt8](repeating: 0, count: 32 * 32 * 4)
        let rendered = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard
                let context = CGContext(data: buffer.baseAddress, width: 32, height: 32, bitsPerComponent: 8,
                                        bytesPerRow: 128, space: CGColorSpaceCreateDeviceRGB(),
                                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
            else { return false }

            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: 32, height: 32))
            return true
        }
        return rendered ? PhotoHue.detect(in: pixels) : nil
    }

    private static func grayPixels(_ image: CGImage, side: Int) -> [UInt8]? {
        guard
            let context = CGContext(
                data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ),
            let address = context.data
        else { return nil }

        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        return Array(UnsafeBufferPointer(start: address.assumingMemoryBound(to: UInt8.self), count: side * side))
    }

    // Input is newest first. Compare a bounded window of nearby shots to each group's anchor.
    static func group(_ samples: [Self]) -> [[Self]] {
        let bursts = Dictionary(grouping: samples.compactMap { sample in
            sample.burstID.map { ($0, sample) }
        }, by: { $0.0 })
        var groups = bursts.values.filter { $0.count > 1 }.map { $0.map { $0.1 } }
        groups.sort { ($0.first?.date ?? .distantPast) > ($1.first?.date ?? .distantPast) }
        var assigned = Set(groups.flatMap { $0.map(\.id) })
        for (index, anchor) in samples.enumerated() {
            guard
                !assigned.contains(anchor.id),
                let date = anchor.date
            else { continue }

            var matches = [anchor]
            for other in samples.dropFirst(index + 1).prefix(80) {
                guard
                    let time = other.date,
                    abs(date.timeIntervalSince(time)) <= 900
                else { break }

                guard
                    !assigned.contains(other.id),
                    abs(anchor.aspect - other.aspect) < 0.12,
                    (anchor.signature ^ other.signature).nonzeroBitCount <= 10
                else { continue }

                let delta = zip(anchor.tones, other.tones).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
                if delta <= anchor.tones.count * 23 {
                    matches.append(other)
                    assigned.insert(other.id)
                }
            }
            if matches.count > 1 { groups.append(matches) }
        }
        return groups
    }
}
