import CoreGraphics
import Foundation

nonisolated struct ScreenshotLayout: Sendable {

    /*
     MARK: - Properties
     */

    struct Trim: Equatable, Sendable {
        var top = 0
        var bottom = 0
        var margin = 0
    }

    struct Page: Sendable {
        let image: CGImage
        var trim: Trim

        var crop: CGRect {
            CGRect(x: trim.margin, y: trim.top, width: image.width - 2 * trim.margin, height: image.height - trim.top - trim.bottom)
        }
    }

    let pages: [Page]
    let countMatched: Int

    /*
     MARK: - Actions
     */

    static func suggest(_ images: [CGImage]) throws -> Self {
        guard
            !images.isEmpty,
            images.count <= 6
        else { throw Failure.invalid }

        var pages = images.map { Page(image: $0, trim: Trim()) }
        let profiles = try images.map(Profile.init)
        if images.count == 1 {
            pages[0].trim = profiles[0].suggestTrim()
            return Self(pages: pages, countMatched: 0)
        }
        var countMatched = 0
        for index in 1..<images.count {
            try Task.checkCancellation()
            let first = profiles[index - 1]
            let second = profiles[index]
            guard
                let seam = first.findSeam(second),
                seam.bottom + pages[index - 1].trim.top < first.height - 32
            else { continue }

            pages[index - 1].trim.bottom = seam.bottom
            pages[index].trim.top = seam.top
            countMatched += 1
        }
        return Self(pages: pages, countMatched: countMatched)
    }

    @concurrent
    static func render(_ pages: [Page]) async throws -> CGImage {
        guard
            let width = pages.map({ Int($0.crop.width) }).min(),
            width > 0,
            pages.allSatisfy({ $0.crop.height > 0 })
        else { throw Failure.invalid }

        let heights = pages.map { Int(($0.crop.height * CGFloat(width) / $0.crop.width).rounded()) }
        let height = heights.reduce(0, +)
        guard
            width * height <= 22_000_000,
            height <= 22_000,
            let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                    space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw Failure.invalid }

        var position = height
        for (page, segment) in zip(pages, heights) {
            try Task.checkCancellation()
            guard
                let crop = page.image.cropping(to: page.crop)
            else { throw Failure.invalid }

            position -= segment
            context.draw(crop, in: CGRect(x: 0, y: position, width: width, height: segment))
        }
        guard
            let result = context.makeImage()
        else { throw Failure.invalid }

        return result
    }

    enum Failure: LocalizedError {
        case invalid

        var errorDescription: String? {
            String(localized: "Couldn’t prepare this image. Try fewer screenshots or adjust the edges.")
        }
    }
}

private extension ScreenshotLayout {

    // Keep full vertical resolution for pixel-level joins. A narrow grayscale
    // profile is enough to identify fixed toolbars and repeated content.
    nonisolated struct Profile {

        /*
         MARK: - Properties
         */

        let width: Int
        let height: Int
        let pixels: [UInt8]
        static let columns = 64

        /*
         MARK: - Init
         */

        init(_ image: CGImage) throws {
            width = image.width
            height = image.height
            let columns = Self.columns
            guard
                width >= 80,
                height >= 100,
                let context = CGContext(data: nil, width: columns, height: height, bitsPerComponent: 8, bytesPerRow: columns,
                                        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
                let data = context.data
            else { throw Failure.invalid }

            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: columns, height: height))
            pixels = Array(UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: columns * height))
        }

        /*
         MARK: - Helpers
         */

        func suggestTrim() -> Trim {
            let columns = Self.columns
            let isPortrait = height > width
            let top = isPortrait ? min(height / 12, width / 7) : 0
            let bottom = isPortrait ? min(height / 20, width / 12) : 0
            let rows = stride(from: top, to: height - bottom, by: max(1, height / 240))
            var margin = 0
            for column in 1...7 {
                let isUniform = rows.allSatisfy { row in
                    let start = row * columns
                    let end = start + columns - 1
                    return abs(Int(pixels[start]) - Int(pixels[start + column])) < 6 &&
                        abs(Int(pixels[end]) - Int(pixels[end - column])) < 6
                }
                if !isUniform { break }
                margin = column * width / columns
            }
            return Trim(top: top, bottom: bottom, margin: margin)
        }

        func findSeam(_ next: Profile) -> Trim? {
            guard
                width == next.width,
                height == next.height
            else { return nil }

            let columns = Self.columns
            func distance(_ first: Int, _ second: Int) -> Int {
                let start = first * columns
                let other = second * columns
                var difference = 0
                for column in 2..<(columns - 2) {
                    difference += abs(Int(pixels[start + column]) - Int(next.pixels[other + column]))
                }
                return difference
            }

            let threshold = (columns - 4) * 4
            var top = 0
            var bottom = 0
            while top < height / 5 {
                if distance(top, top) > threshold { break }
                top += 1
            }
            while bottom < height / 5 {
                let row = height - bottom - 1
                if distance(row, row) > threshold { break }
                bottom += 1
            }

            let end = height - bottom
            let minimum = max(32, height / 20)
            guard
                end - top > 2 * minimum
            else { return nil }

            var best = 4.0
            var shift: Int?
            for offset in minimum..<(end - top - minimum) {
                if Task.isCancelled { return nil }
                let rows = end - top - offset
                let strideRows = max(1, rows / 60)
                let samples = (rows + strideRows - 1) / strideRows
                let ceiling = Int(best * Double((columns - 4) * samples))
                var difference = 0
                var activity = 0
                for row in stride(from: top, to: end - offset, by: strideRows) {
                    difference += distance(row + offset, row)
                    if difference >= ceiling { break }
                    if distance(row, row) > threshold { activity += 1 }
                }
                guard
                    difference < ceiling,
                    activity * 5 >= samples
                else { continue }

                shift = offset
                best = Double(difference) / Double(samples * (columns - 4))
                if best == 0 { break }
            }
            guard
                let shift
            else { return nil }

            // Split overlap between both pages, leaving room for the next join.
            let overlap = end - shift - top
            return Trim(top: top + overlap / 2, bottom: bottom + overlap - overlap / 2)
        }
    }
}
