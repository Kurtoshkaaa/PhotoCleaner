import SwiftUI

struct LibrarySkeleton: View {

    /*
     MARK: - Properties
     */

    @State private var isLit = false
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(spacing: 18) {
            RoundedRectangle(cornerRadius: 28).aspectRatio(1.55, contentMode: .fit)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3)) {
                ForEach(0..<6, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 18).aspectRatio(1, contentMode: .fit)
                }
            }
            ProgressView("Loading photos…").foregroundStyle(.primary)
            Spacer()
        }
        .foregroundStyle(.secondary.opacity(isLit ? 0.26 : 0.11))
        .onAppear { isLit = true }
        .animation(isMotionReduced ? nil : .easeInOut(duration: 0.85).repeatForever(), value: isLit)
    }
}
