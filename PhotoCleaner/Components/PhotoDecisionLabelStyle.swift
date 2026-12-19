import SwiftUI

struct PhotoDecisionLabelStyle: LabelStyle {

    /*
     MARK: - Body
     */

    func makeBody(configuration: Configuration) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                configuration.icon
                configuration.title
            }
            configuration.title
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
    }
}
