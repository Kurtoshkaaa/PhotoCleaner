import SwiftUI

/// Illustrative sizes, independent of the user's library and compression settings.
struct CompressionExample: View {

    /*
     MARK: - Properties
     */

    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @Environment(\.dynamicTypeSize) private var sizeText
    @State private var isVideo = true

    private var sizeOriginal: String { Int64(isVideo ? 120_000_000 : 8_000_000).fileSizeTitle }
    private var sizeCopy: String { Int64(isVideo ? 48_000_000 : 3_000_000).fileSizeTitle }

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(spacing: 16) {
            Preview

            Picker("Compression example", selection: $isVideo) {
                Label("Photo", systemImage: "photo.fill").tag(false)
                Label("Video", systemImage: "video.fill").tag(true)
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 264)
            .accessibilityIdentifier("compression-example")
        }
        .padding(.horizontal, 10)
    }

    @ViewBuilder
    private var Preview: some View {
        let scene: PracticeScene = isVideo ? .coast : .desert
        Color.clear
            .overlay {
                scene.Artwork
                    .aspectRatio(1, contentMode: .fill)
                    .id(scene)
                    .transition(.opacity)
            }
            .overlay {
                LinearGradient(colors: [.clear, .black.opacity(0.76)], startPoint: .center, endPoint: .bottom)
            }
            .overlay(alignment: .topLeading) {
                Label("Example", systemImage: isVideo ? "video.fill" : "photo.fill")
                    .font(.caption.bold())
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(.black.opacity(0.48), in: .capsule)
                    .padding(15)
            }
            .overlay(alignment: .bottom) {
                HStack(spacing: 12) {
                    Text(sizeOriginal)
                    Image(systemName: "arrow.right")
                        .font(.headline)
                    Text(sizeCopy)
                        .foregroundStyle(.mint)
                }
                .font(.system(sizeText.isAccessibilitySize ? .headline : .title2, design: .rounded, weight: .heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .padding(18)
            }
            .clipShape(.rect(cornerRadius: 28))
            .overlay {
                RoundedRectangle(cornerRadius: 28)
                    .strokeBorder(.white.opacity(0.8), lineWidth: 3)
            }
            .shadow(color: .black.opacity(0.24), radius: 14, y: 8)
            .animation(isMotionReduced ? nil : .easeInOut(duration: 0.25), value: isVideo)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Compression example")
            .accessibilityValue("From \(sizeOriginal) to \(sizeCopy)")
    }
}
