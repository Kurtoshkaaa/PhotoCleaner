import SwiftUI

// This view deliberately has no library access. Only the aggregate numbers can be rendered.
struct MonthlyShareCard: View {

    /*
     MARK: - Properties
     */

    let month: Date
    let stats: MonthlyStats
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @State private var image: Image?
    @State private var hasFailed = false

    private var summary: String {
        let label = month.formatted(.dateTime.month(.wide).year())
        let totals = String(localized: "\(stats.reviewed) reviewed · \(stats.removed) removed · \(stats.savings.fileSizeTitle)")
        return "PhotoCleaner · \(label)\n\(totals)"
    }

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    if let image {
                        image.resizable().scaledToFit()
                            .frame(maxWidth: 330)
                            .clipShape(.rect(cornerRadius: 26))
                            .overlay { RoundedRectangle(cornerRadius: 26).strokeBorder(.white.opacity(0.2)) }
                            .accessibilityLabel(summary)
                        Text("Only this card is shared. Your photos stay private.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        ShareLink(item: image, preview: SharePreview("My PhotoCleaner result", image: image)) {
                            Label("Share card", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(PhotoActionStyle())
                    } else if hasFailed {
                        Text(summary)
                        ShareLink(item: summary)
                    } else {
                        ProgressView()
                    }
                }
                .multilineTextAlignment(.center)
                .padding(20)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .defaultScrollAnchor(.center, for: .alignment)
            .navigationTitle("Share result")
            .navigationBarTitleDisplayMode(.inline)
            .background { PhotoCleanerBackground() }
            .toolbar { Button("Done") { dismiss() } }
            .task { render() }
        }
    }

    @ViewBuilder
    private var Card: some View {
        VStack(spacing: 28) {
            Image(.splashLogo)
                .resizable()
                .scaledToFit()
                .frame(width: 98, height: 98)
            Text("PhotoCleaner")
                .font(.system(.title, design: .rounded, weight: .heavy))
            Text(month, format: .dateTime.month(.wide).year())
                .font(.headline.bold())
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .background(.white.opacity(0.15), in: .capsule)
            VStack(spacing: 10) {
                Text(stats.savings.fileSizeTitle)
                    .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                Text("Deleted files and compression savings")
                    .font(.headline)
                    .foregroundStyle(.white.opacity(0.85))
            }
            VStack(spacing: 16) {
                LabeledContent("Reviewed", value: stats.reviewed.formatted())
                Divider().overlay(.white.opacity(0.25))
                LabeledContent("Deleted", value: stats.removed.formatted())
            }
            .font(.headline.bold())
            .padding(22)
            .background(.white.opacity(0.14), in: .rect(cornerRadius: 22))
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(.white)
        .padding(28)
        .frame(width: 360, height: 640)
        .background(.linearGradient(colors: [theme.color, PhotoCleanerStyle.surface, PhotoCleanerStyle.background],
                                    startPoint: .topLeading, endPoint: .bottomTrailing))
        .environment(\.colorScheme, .dark)
    }

    /*
     MARK: - Actions
     */

    private func render() {
        let renderer = ImageRenderer(content: Card.dynamicTypeSize(.large))
        renderer.scale = 3
        guard
            let result = renderer.cgImage
        else {
            hasFailed = true
            return
        }

        image = Image(decorative: result, scale: renderer.scale)
    }
}
