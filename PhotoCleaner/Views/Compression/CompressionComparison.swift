import SwiftUI

struct CompressionComparison: View {

    /*
     MARK: - Properties
     */

    let output: CompressionOutput
    @State private var fraction: CGFloat = 0.5

    /*
     MARK: - Body
     */

    var body: some View {
        Color.black
            .aspectRatio(4 / 3, contentMode: .fit)
            .overlay {
                GeometryReader { geometry in
                    let width = geometry.size.width
                    let split = width * fraction
                    ZStack(alignment: .leading) {
                        image(output.frameCompressed)
                        image(output.frameOriginal)
                            .mask(alignment: .leading) {
                                Rectangle().frame(width: split)
                            }

                        /*
                         */

                        Rectangle()
                            .fill(.white)
                            .frame(width: 2)
                            .shadow(radius: 2)
                            .offset(x: split - 1)
                        Image(systemName: "arrow.left.and.right")
                            .font(.footnote.bold())
                            .frame(width: 40, height: 40)
                            .background(.black.opacity(0.45), in: .circle)
                            .photoGlass(in: .circle)
                            .position(x: min(width - 22, max(split, 22)), y: geometry.size.height / 2)
                    }
                    .contentShape(.rect)
                    .gesture(
                        DragGesture(minimumDistance: 0).onChanged { value in
                            fraction = min(1, max(0, value.location.x / max(1, width)))
                        }
                    )
                }
            }
            .overlay(alignment: .top) {
                HStack {
                    Text("Before").padding(8).background(.black.opacity(0.65), in: .capsule)
                    Spacer()
                    Text("After").padding(8).background(.black.opacity(0.65), in: .capsule)
                }
                .font(.caption.bold())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(12)
                .allowsHitTesting(false)
            }
            .clipShape(.rect(cornerRadius: 24))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Compare original and compressed file")
            .accessibilityValue("\(Int(fraction * 100)) percent original")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: fraction = min(1, fraction + 0.1)
                case .decrement: fraction = max(0, fraction - 0.1)
                @unknown default: break
                }
            }
    }

    @ViewBuilder
    private func image(_ frame: CGImage) -> some View {
        Image(decorative: frame, scale: 1)
            .resizable()
            .scaledToFit()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
