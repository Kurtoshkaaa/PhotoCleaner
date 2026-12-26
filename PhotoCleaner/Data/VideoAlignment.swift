import Foundation

nonisolated struct VideoAlignment {

    /*
     MARK: - Properties
     */

    struct Sample {
        let pixels: [UInt8]
        let key: Int
        let hasDetail: Bool
        let brightness: Int

        init(_ pixels: [UInt8]) {
            self.pixels = pixels
            let average = pixels.reduce(0) { $0 + Int($1) } / max(1, pixels.count)
            brightness = average
            hasDetail = pixels.contains { abs(Int($0) - average) > 15 }
            var pattern = 0
            for position in [13, 16, 19, 49, 52, 55, 97, 100, 103] where pixels.indices.contains(position) {
                pattern = pattern * 2 + (Int(pixels[position]) > average ? 1 : 0)
            }
            key = pattern
        }
    }

    let samples: [Sample]
    let duration: Double

    private var hasSignal: Bool {
        if samples.contains(where: { $0.hasDetail }) { return true }
        let start = samples.first?.brightness ?? 0
        return samples.contains { abs($0.brightness - start) > 15 }
    }

    struct Match {
        let difference: Double
        let offset: Double
        var score: Double { max(0, min(0.99, 1 - difference / 255)) }
    }

    /*
     MARK: - Helpers
     */

    // Slide the shorter timeline across the longer one. Map sample times
    // back into seconds so changing resolution or trimming ends is harmless.
    func align(to other: Self) -> Match? {
        guard
            samples.count >= 6,
            other.samples.count >= 6,
            hasSignal,
            other.hasSignal,
            duration.isFinite,
            other.duration.isFinite,
            duration > 0,
            other.duration > 0
        else { return nil }

        let longer = duration >= other.duration ? self : other
        let shorter = duration >= other.duration ? other : self
        let interval = longer.duration / Double(longer.samples.count)
        let step = shorter.duration / Double(shorter.samples.count)
        let limit = longer.duration - shorter.duration
        guard
            shorter.duration >= interval * 4
        else { return nil }

        var best: Match?
        let shifts = (0...Int(ceil(limit / interval * 2))).map { min(limit, Double($0) * interval * 0.5) }
        // Equal-duration exports may replace a short intro or outro. Consider
        // shifted timelines too, requiring at least 80% of the shorter clip.
        let allowance = min(4, Int((shorter.duration / interval) * 0.2))
        let edges = (0..<allowance).flatMap { position -> [Double] in
            let delta = Double(position + 1) * interval
            return [-delta, limit + delta]
        }
        for shift in shifts + edges {
            var sum = 0
            var count = 0
            var previous = -1
            let ceiling = Int((best?.difference ?? 38) * 144 * Double(shorter.samples.count))
            for (index, sample) in shorter.samples.enumerated() {
                let seconds = (Double(index) + 0.5) * step + shift
                guard
                    seconds >= 0,
                    seconds < longer.duration
                else { continue }

                let offset = min(longer.samples.count - 1, Int(seconds / interval))
                if previous == offset { continue }
                previous = offset
                let target = longer.samples[offset]
                guard
                    target.pixels.count == 144,
                    sample.pixels.count == 144
                else { continue }

                for pixel in sample.pixels.indices {
                    sum += abs(Int(sample.pixels[pixel]) - Int(target.pixels[pixel]))
                }
                if sum >= ceiling { break }
                count += 1
            }
            guard
                sum < ceiling,
                count >= 4
            else { continue }

            let difference = Double(sum) / Double(count * 144)
            if difference < (best?.difference ?? 38) {
                let aligned = shift < 0 || shift > limit ? shift : min(limit, (shift / interval).rounded() * interval)
                best = Match(difference: difference, offset: duration >= other.duration ? aligned : -aligned)
            }
            if difference == 0 { break }
        }
        return best
    }
}
