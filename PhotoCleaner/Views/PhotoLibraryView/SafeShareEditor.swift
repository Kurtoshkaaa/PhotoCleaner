import SwiftUI

struct SafeShareCanvas: View {

    /*
     MARK: - Properties
     */

    let image: CGImage
    let masks: [SafeShareMask]
    var addAction: ((SafeShareMask) -> Void)?
    @GestureState private var draft: CGRect?

    /*
     MARK: - Body
     */

    var body: some View {
        Image(decorative: image, scale: 1)
            .resizable()
            .scaledToFit()
            .overlay {
                GeometryReader { geometry in
                    let size = geometry.size
                    ZStack(alignment: .topLeading) {
                        Color.clear
                        ForEach(masks) { mask in
                            cover(mask.getBounds(in: size))
                        }
                        if let draft {
                            cover(draft).opacity(0.75)
                        }
                    }
                    .contentShape(.rect)
                    .gesture(drawing(in: size), isEnabled: addAction != nil)
                    .clipped()
                }
            }
    }

    @ViewBuilder
    private func cover(_ rect: CGRect) -> some View {
        Color.black
            .frame(width: rect.width, height: rect.height)
            .position(x: rect.midX, y: rect.midY)
    }

    /*
     MARK: - Actions
     */

    private func drawing(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($draft) { drag, state, _ in
                state = bounds(drag)
            }
            .onEnded { drag in
                guard
                    size.width > 0,
                    size.height > 0
                else { return }

                let rect = bounds(drag)
                let mask = SafeShareMask(rect: CGRect(x: rect.minX / size.width, y: rect.minY / size.height,
                                                       width: rect.width / size.width, height: rect.height / size.height))
                if !mask.rect.isEmpty { addAction?(mask) }
            }
    }

    private func bounds(_ drag: DragGesture.Value) -> CGRect {
        let rect = CGRect(origin: drag.startLocation, size: CGSize(width: drag.translation.width, height: drag.translation.height)).standardized
        return CGRect(x: rect.midX - max(rect.width, 24) / 2, y: rect.midY - max(rect.height, 24) / 2,
                      width: max(rect.width, 24), height: max(rect.height, 24))
    }
}

struct SafeShareEditor: View {

    /*
     MARK: - Properties
     */

    let photo: PhotoItem
    let image: CGImage
    let masks: [SafeShareMask]
    @Binding var manual: [SafeShareMask]
    @Environment(\.dismiss) private var dismiss
    @State private var edited: [SafeShareMask] = []

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("Drag to cover details. Tap for a small square.")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                SafeShareCanvas(image: image, masks: masks + edited) { edited.append($0) }
                    .privateMedia(photo: photo)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityLabel("Mask preview")

                Button("Undo mask", systemImage: "arrow.uturn.backward") {
                    _ = edited.popLast()
                }
                .disabled(edited.isEmpty)
                .photoControlStyle()
                .padding(.bottom)
            }
            .navigationTitle("Manual masks")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        manual = edited
                        dismiss()
                    }
                }
            }
            .background { PhotoCleanerBackground() }
            .onAppear { edited = manual }
        }
    }
}
