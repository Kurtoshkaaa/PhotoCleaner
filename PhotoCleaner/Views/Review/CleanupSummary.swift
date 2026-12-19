import SwiftUI

struct CleanupSummary: View {

    /*
     MARK: - Properties
     */

    let result: CleanupResult
    @EnvironmentObject private var navigation: RootViewModel
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @Environment(\.dynamicTypeSize) private var sizeText
    @State private var hasAppeared = false

    /*
     MARK: - Body
     */

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Image(.onboardingImageStep3)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 180)
                    .scaleEffect(isMotionReduced || hasAppeared ? 1 : 0.85)
                    .animation(.spring(duration: 0.45), value: hasAppeared)
                    .accessibilityHidden(true)

                Text("Cleanup complete")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                Text("\(result.kept + result.count) reviewed · \(result.count) deleted")
                Text("Deleted files · \(result.volume.title)")
                    .font(.headline)

                if
                    let before = result.before,
                    let after = result.after
                {
                    let layout = sizeText.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 18))
                    layout {
                        StorageRing(snapshot: after, initial: before)
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Available space").bold()
                            Text("Before  \(before.free.fileSizeTitle)")
                            Text("Now  \(after.free.fileSizeTitle)")
                        }
                        .font(.subheadline)
                    }
                    .padding()
                    .photoGlass(in: .rect(cornerRadius: 24))
                }
                Text("Photos keeps items in Recently Deleted. Free space may change later.")
                    .foregroundStyle(.secondary)
                    .font(.subheadline)
                Button("Back to Home", systemImage: "house.fill") {
                    navigation.sectionSelected = .home
                }
                .buttonStyle(PhotoActionStyle())
                Button("Continue swiping", action: navigation.showSwipe)
                    .photoControlStyle()
            }
            .multilineTextAlignment(.center)
            .padding(.vertical)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .onAppear { hasAppeared = true }
    }
}
