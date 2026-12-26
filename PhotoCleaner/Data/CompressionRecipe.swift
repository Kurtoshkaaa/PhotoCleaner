import AVFoundation
import Foundation

nonisolated struct CompressionRecipe: Equatable, Sendable, Codable {

    /*
     MARK: - Properties
     */

    enum Preset: String, CaseIterable, Codable {
        case high = "High Quality"
        case balanced = "Balanced"
        case compact = "Maximum Savings"
        case custom = "Custom"
        case target = "File size limit"

        var title: String { String(localized: String.LocalizationValue(rawValue)) }
    }

    enum Resolution: Int, CaseIterable, Codable {
        case small = 480, medium = 540, standard = 720, full = 1080, ultra = 2160

        var exportPreset: String {
            switch self {
            case .small: AVAssetExportPreset640x480
            case .medium: AVAssetExportPreset960x540
            case .standard: AVAssetExportPreset1280x720
            case .full: AVAssetExportPreset1920x1080
            case .ultra: AVAssetExportPreset3840x2160
            }
        }
    }

    var preset = Preset.balanced
    var qualityCustom = 0.75
    var resolutionCustom = Resolution.standard
    var megabytes = 10
    var shouldKeepLocation = true

    static let allowedMegabytes = 1...5_000

    var byteLimit: Int64? {
        guard
            preset == .target,
            Self.allowedMegabytes.contains(megabytes)
        else { return nil }

        return Int64(megabytes) * 1_000_000
    }

    var quality: Double {
        switch preset {
        case .high: 0.90
        case .balanced: 0.75
        case .compact: 0.50
        case .custom: qualityCustom
        case .target: 0.94
        }
    }

    var edgeMaximum: Int {
        switch preset {
        case .high, .custom, .target: 4_096
        case .balanced: 3_072
        case .compact: 1_920
        }
    }

    var resolution: Resolution {
        switch preset {
        case .high: .full
        case .balanced: .standard
        case .compact: .small
        case .custom: resolutionCustom
        case .target: .ultra
        }
    }

    /*
     MARK: - Helpers
     */

    // Estimate a useful starting resolution, then step down if the actual export misses the cap.
    func getVideoPresets(seconds: Double, limit: Int64) -> [String] {
        let bitsPerSecond = Double(limit) * 8 / max(seconds, 0.1)
        let options: [(String, Double)] = [
            (Resolution.ultra.exportPreset, 14_000_000),
            (Resolution.full.exportPreset, 4_500_000),
            (Resolution.standard.exportPreset, 1_500_000),
            (Resolution.medium.exportPreset, 700_000),
            (Resolution.small.exportPreset, 0),
            (AVAssetExportPresetLowQuality, 0)
        ]
        return options.compactMap { bitsPerSecond >= $0.1 ? $0.0 : nil }
    }
}
