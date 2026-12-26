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
                .font(.system(.headline, design: .rounded, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
    }
}
