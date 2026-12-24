import SwiftUI

struct CleanupSharePreview: View {

    /*
     MARK: - Properties
     */

    let deleted: Int
    let volume: String
    let reviewed: Int

    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @State private var image: Image?
    @State private var isStory = false
    @State private var hasFailed = false

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    Picker("Format", selection: $isStory) {
                        Text("Card").tag(false)
                        Text("Story").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: isStory) { renderCard() }
                    if let image {
                        image
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 360)
                            .clipShape(.rect(cornerRadius: 24))
                            .overlay { RoundedRectangle(cornerRadius: 24).strokeBorder(.white.opacity(0.2)) }
                            .accessibilityLabel("\(reviewed) reviewed today, \(deleted) deleted, \(volume)")

                        Text("Only this card is shared. Your photos stay private.")
                            .font(.subheadline)
                            .foregroundStyle(PhotoCleanerStyle.secondaryText)

                        ShareLink(item: image, preview: SharePreview("My PhotoCleaner result", image: image)) {
                            Label("Share card", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(PhotoActionStyle())
                    } else if hasFailed {
                        Button("Try again", action: renderCard).photoControlStyle()
                    } else {
                        ProgressView()
                    }
                }
                .multilineTextAlignment(.center)
                .padding(20)
            }
            .scrollBounceBehavior(.basedOnSize)
            .defaultScrollAnchor(.center, for: .alignment)
            .background { PhotoCleanerBackground() }
            .navigationTitle("Share result")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .onAppear(perform: renderCard)
        }
    }

    @ViewBuilder
    private var ShareCard: some View {
        VStack(spacing: 18) {
            Image(.splashLogo)
                .resizable()
                .scaledToFit()
                .frame(width: 116, height: 116)
            Text("PhotoCleaner")
                .font(.system(.title2, design: .rounded, weight: .bold))

            VStack(spacing: 6) {
                Text(volume)
                    .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                Text("Deleted files").foregroundStyle(.white.opacity(0.8))
            }

            HStack(spacing: 18) {
                Label("\(reviewed) reviewed today", systemImage: "checkmark.circle.fill")
                Label("\(deleted) deleted", systemImage: "trash.fill")
            }
            .font(.subheadline.bold())
            .padding(16)
            .background(.white.opacity(0.12), in: .rect(cornerRadius: 22))
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(.white)
        .padding(24)
        .frame(width: 360, height: isStory ? 640 : nil)
        .background(.linearGradient(colors: [theme.color, PhotoCleanerStyle.surface, PhotoCleanerStyle.background],
                                    startPoint: .topLeading, endPoint: .bottomTrailing))
    }

    /*
     MARK: - Actions
     */

    private func renderCard() {
        let renderer = ImageRenderer(content: ShareCard.dynamicTypeSize(.large))
        renderer.scale = 3
        guard
            let thumbnail = renderer.cgImage
        else {
            hasFailed = true
            return
        }

        image = Image(decorative: thumbnail, scale: renderer.scale)
    }
}
