import AVFoundation
import Foundation

nonisolated struct CompressionRecipe: Equatable, Sendable {

    /*
     MARK: - Properties
     */

    enum Preset: String, CaseIterable {
        case high = "High Quality"
        case balanced = "Balanced"
        case compact = "Maximum Savings"
        case custom = "Custom"

        var title: String { String(localized: String.LocalizationValue(rawValue)) }
    }

    enum Resolution: Int, CaseIterable {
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

    var quality: Double {
        switch preset {
        case .high: 0.90
        case .balanced: 0.75
        case .compact: 0.50
        case .custom: qualityCustom
        }
    }

    var edgeMaximum: Int {
        switch preset {
        case .high, .custom: 4_096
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
        }
    }
}
