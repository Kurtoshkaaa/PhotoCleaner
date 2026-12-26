import SwiftUI

/// Only the sampled accent is retained, in memory, while browsing.
@MainActor
@Observable
final class AdaptivePalette {

    /*
     MARK: - Properties
     */

    static let shared = AdaptivePalette()
    private(set) var sample: Color = PhotoCleanerStyle.violet
    var tint: Color { sample.mix(with: .black, by: 0.38) }

    /*
     MARK: - Actions
     */

    func select(_ color: Color?) {
        guard
            let color,
            color != tint,
            color != sample,
            !UserDefaults.standard.bool(forKey: AppPrivacy.reviewKey)
        else { return }

        sample = color
    }

    func reset() {
        sample = PhotoCleanerStyle.violet
    }
}
