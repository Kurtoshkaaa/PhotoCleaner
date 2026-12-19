import SwiftUI

struct PhotoDecisionBar<Content: View>: View {

    /*
     MARK: - Properties
     */

    @ViewBuilder let content: Content

    /*
     MARK: - Body
     */

    var body: some View {
        GlassEffectContainer(spacing: 6) {
            HStack(spacing: 12) {
                content
            }
            .labelStyle(PhotoDecisionLabelStyle())
        }
    }
}
