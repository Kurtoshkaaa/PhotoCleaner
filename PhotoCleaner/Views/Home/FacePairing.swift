import CoreGraphics

nonisolated enum FacePairing {

    /*
     MARK: - Properties
     */

    struct Pair: Equatable {
        let first: Int
        let second: Int
    }

    /*
     MARK: - Helpers
     */

    // Nearby portraits are compared by framing only. Avoid ambiguous pairs
    // when a person leaves the frame or positions change between shots.
    static func getPairs(_ first: [CGRect], _ second: [CGRect]) -> [Pair] {
        first.enumerated().compactMap { index, face in
            guard
                let candidate = getNearest(to: face, in: second),
                getNearest(to: second[candidate], in: first) == index
            else { return nil }

            return Pair(first: index, second: candidate)
        }
    }

    private static func getNearest(to face: CGRect, in other: [CGRect]) -> Int? {
        var best: (index: Int, distance: CGFloat)?
        var runnerUp = CGFloat.infinity
        for (index, bounds) in other.enumerated() {
            let ratio = face.width / max(bounds.width, 0.001)
            let horizontal = face.midX - bounds.midX
            let vertical = face.midY - bounds.midY
            let distance = (horizontal * horizontal + vertical * vertical).squareRoot()
            guard
                ratio > 0.5,
                ratio < 2,
                distance <= min(0.25, max(0.1, face.width * 1.3))
            else { continue }

            if distance < (best?.distance ?? .infinity) {
                runnerUp = best?.distance ?? .infinity
                best = (index, distance)
            } else {
                runnerUp = min(runnerUp, distance)
            }
        }
        guard
            let best,
            best.distance + 0.012 < runnerUp
        else { return nil }

        return best.index
    }
}
