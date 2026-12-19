import SwiftUI

struct PhotoPreview: View {

    /*
     MARK: - Properties
     */

    let photo: PhotoItem
    var isSwipe = false

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @State private var isReady = false
    @GestureState private var zoom: CGFloat = 1

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                VStack(alignment: .leading) {
                    Text(photo.dateTitle)
                        .font(.headline)
                    Text(photo.resolutionTitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()

                Button("Close", systemImage: "xmark") {
                    dismiss()
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.large)
            }
            .padding(.horizontal, 20)

            /*
             */

            PhotoImage(photo: photo, style: .preview) { isReady = $0 }
                .scaleEffect(zoom)
                .clipped()
                .gesture(
                    MagnifyGesture().updating($zoom) { value, zoom, _ in
                        zoom = min(max(value.magnification, 1), 4)
                    }
                )
                .accessibilityLabel("Photo from \(photo.dateTitle)")

            /*
             */

            HStack(spacing: 12) {
                if !library.session.idsMarked.contains(photo.id) {
                    Button("Trash", systemImage: "trash.fill") {
                        review(.trash)
                    }
                    .buttonStyle(PhotoActionStyle(isDestructive: true))
                    .disabled(!isReady)
                }

                Button("Keep", systemImage: "checkmark") {
                    review(.keep)
                }
                .buttonStyle(PhotoActionStyle())
            }
            .labelStyle(PhotoDecisionLabelStyle())
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
        .background(.black)
        .onReceive(library.$photos) { photos in
            if !photos.contains(where: { $0.id == photo.id }) {
                dismiss()
            }
        }
    }

    /*
     MARK: - Actions
     */

    private func review(_ decision: SwipeSession.Decision) {
        if isSwipe {
            library.swipe(photo.id, decision: decision)
        } else {
            library.review([photo.id], decision: decision)
        }
        dismiss()
    }
}
