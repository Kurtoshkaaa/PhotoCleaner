import Foundation

nonisolated enum PhotoHue: String, CaseIterable, Codable {

    /*
     MARK: - Properties
     */

    case red = "Red"
    case orange = "Orange"
    case yellow = "Yellow"
    case green = "Green"
    case cyan = "Cyan"
    case blue = "Blue"
    case purple = "Purple"
    case pink = "Pink"
    case neutral = "Black & white"
    case dark = "Dark photos"

    var key: String { self == .dark ? rawValue : "palette." + rawValue }

    /*
     MARK: - Helpers
     */

    static func detect(in rgba: [UInt8]) -> Self? {
        var votes = [Self: Int]()
        var opaque = 0
        var colored = 0
        for offset in stride(from: 0, to: rgba.count - 3, by: 4) {
            if rgba[offset + 3] < 128 { continue }
            opaque += 1
            let red = Int(rgba[offset])
            let green = Int(rgba[offset + 1])
            let blue = Int(rgba[offset + 2])
            let peak = max(red, green, blue)
            let delta = peak - min(red, green, blue)
            guard
                peak > 32,
                delta >= 15,
                delta * 8 >= peak
            else { continue }

            colored += 1
            let angle: Int
            switch peak {
            case red: angle = (360 + (green - blue) * 60 / delta) % 360
            case green: angle = 120 + (blue - red) * 60 / delta
            default: angle = 240 + (red - green) * 60 / delta
            }
            let hue: Self = switch angle {
            case 15..<43: .orange
            case 43..<72: .yellow
            case 72..<163: .green
            case 163..<196: .cyan
            case 196..<255: .blue
            case 255..<296: .purple
            case 296..<344: .pink
            default: .red
            }
            votes[hue, default: 0] += delta
        }
        guard
            opaque > 0
        else { return nil }

        if colored * 20 < opaque { return .neutral }
        return allCases.max { votes[$0, default: 0] < votes[$1, default: 0] }
    }
}
