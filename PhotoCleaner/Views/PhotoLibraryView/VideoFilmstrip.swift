import SwiftUI

struct VideoFilmstrip: View {

    /*
     MARK: - Properties
     */

    let frames: [CGImage]
    let seekAction: (Double) -> Void
    @State private var progress = 0.0

    /*
     MARK: - Body
     */

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 1) {
                ForEach(frames.indices, id: \.self) { index in
                    Image(decorative: frames[index], scale: 1).resizable().scaledToFill()
                        .frame(width: max(1, (geometry.size.width + 1) / CGFloat(frames.count) - 1), height: 44)
                        .clipped()
                }
            }
            .clipShape(.rect(cornerRadius: 12))
            .overlay(alignment: .leading) {
                Capsule().fill(.white).frame(width: 4).shadow(radius: 3)
                    .offset(x: progress * (geometry.size.width - 4))
            }
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                seek(value.location.x / max(1, geometry.size.width))
            })
        }
        .frame(height: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Video position")
        .accessibilityValue(progress.formatted(.percent))
        .accessibilityAdjustableAction { direction in
            seek(progress + (direction == .increment ? 0.05 : -0.05))
        }
    }

    /*
     MARK: - Actions
     */

    private func seek(_ value: Double) {
        progress = min(0.999, max(0, value))
        seekAction(progress)
    }
}
