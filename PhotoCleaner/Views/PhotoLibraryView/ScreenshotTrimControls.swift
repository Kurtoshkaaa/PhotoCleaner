import SwiftUI

struct ScreenshotTrimControls: View {

    /*
     MARK: - Properties
     */

    @Binding var page: ScreenshotLayout.Page
    let suggestion: ScreenshotLayout.Trim
    @Environment(\.cleanerTheme) private var theme

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Button("Suggest crop", systemImage: "wand.and.stars") { page.trim = suggestion }
                Spacer()
                Button("Reset", systemImage: "arrow.uturn.backward") { page.trim = .init() }
                    .labelStyle(.iconOnly)
            }
            .photoControlStyle()
            trim("Top edge", value: $page.trim.top, limit: page.image.height - page.trim.bottom - 32)
            trim("Bottom edge", value: $page.trim.bottom, limit: page.image.height - page.trim.top - 32)
            trim("Side margins", value: $page.trim.margin, limit: page.image.width / 3)
        }
        .padding(16)
        .photoGlass(in: .rect(cornerRadius: 22))
    }

    @ViewBuilder
    private func trim(_ title: LocalizedStringKey, value: Binding<Int>, limit: Int) -> some View {
        VStack(spacing: 4) {
            Stepper(value: value, in: 0...max(0, limit)) {
                Text(title)
                Text(verbatim: "\(value.wrappedValue) px").monospacedDigit().foregroundStyle(.secondary)
            }
            Slider(value: Binding(get: { Double(value.wrappedValue) }, set: {
                value.wrappedValue = min(limit, Int($0.rounded()))
            }), in: 0...Double(max(1, limit)), step: 1) {
                Text(title)
            }
            .tint(theme.color)
        }
        .font(.footnote.bold())
    }
}
