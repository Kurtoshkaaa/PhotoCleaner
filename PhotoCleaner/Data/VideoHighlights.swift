import Foundation

nonisolated struct VideoHighlights {

    /*
     MARK: - Properties
     */

    enum Kind { case dark, still }

    struct Section: Identifiable {
        let kind: Kind
        let range: Range<Double>
        var id: Double { range.lowerBound }
    }

    let sections: [Section]
    let trim: Range<Double>?
    let isAccidental: Bool

    /*
     MARK: - Init
     */

    // Samples represent equal time slots. Missing frames split runs instead of creating false matches.
    init(samples: [[UInt8]], duration: Double) {
        let stride = duration / Double(max(1, samples.count))
        var index = 0
        var detected: [Section] = []
        while index < samples.count {
            let start = index
            let sample = samples[index]
            index += 1
            if sample.isEmpty { continue }
            let isDark = Self.isDark(sample)
            while
                index < samples.count,
                !samples[index].isEmpty,
                isDark == Self.isDark(samples[index]),
                isDark || Self.isSimilar(sample, samples[index])
            {
                index += 1
            }
            let count = index - start
            guard
                count >= (isDark ? 2 : 3),
                Double(count) * stride >= min(duration * 0.3, isDark ? 1.0 : 3.0)
            else { continue }

            let range = Double(start) * stride..<min(duration, Double(index) * stride)
            detected.append(Section(kind: isDark ? .dark : .still, range: range))
        }
        sections = detected
        let beginning = detected.first.flatMap { $0.range.lowerBound == 0 ? $0.range.upperBound : nil } ?? 0
        let ending = detected.last.flatMap { $0.range.upperBound >= duration - 0.001 ? $0.range.lowerBound : nil } ?? duration
        let covered = detected.reduce(0.0) { $0 + $1.range.upperBound - $1.range.lowerBound }
        isAccidental = duration > 0 && duration < 8 && covered > duration * 0.78
        if
            beginning > 0 || ending < duration,
            ending - beginning >= 0.5
        {
            trim = beginning..<ending
        } else {
            trim = nil
        }
    }

    /*
     MARK: - Helpers
     */

    private static func isDark(_ values: [UInt8]) -> Bool {
        values.reduce(0) { $0 + Int($1) } < 16 * values.count && (values.max() ?? 0) < 88
    }

    private static func isSimilar(_ first: [UInt8], _ next: [UInt8]) -> Bool {
        guard
            first.count == next.count
        else { return false }

        var difference = 0
        for index in first.indices {
            difference += abs(Int(first[index]) - Int(next[index]))
            if difference > first.count * 3 { return false }
        }
        return true
    }
}
