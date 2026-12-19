import SwiftUI

struct PhotosLibraryView: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel

    @State private var isSelecting = false
    @State private var idsSelected = Set<String>()

    /*
     MARK: - Body
     */

    var body: some View {
        PhotoPage(title: "Library") {
            if library.photos.isEmpty {
                ContentUnavailableView("No photos yet", systemImage: "photo.stack", description: Text("Photos you add to your library will appear here."))
            } else {
                HStack {
                    if isSelecting {
                        Text("\(idsSelected.count) selected")
                    } else {
                        Text("^[\(library.photos.count) photo](inflect: true)")
                    }

                    Spacer()

                    Button(isSelecting ? "Cancel" : "Select", action: toggleSelection)
                        .foregroundStyle(.white)
                        .buttonStyle(.glass)
                        .controlSize(.large)
                }
                .font(.headline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.55)

                /*
                 */

                PhotoGrid(photos: library.photos, isSelecting: isSelecting, idsSelected: $idsSelected)
                if isSelecting {
                    SelectionBar
                }
            }
        }
        .onReceive(library.$photos) { photos in
            if isSelecting {
                idsSelected.formIntersection(photos.map(\.id))
            }
        }
    }

    @ViewBuilder
    private var SelectionBar: some View {
        HStack(spacing: 12) {
            Button("Trash", systemImage: "trash.fill") {
                reviewSelection(.trash)
            }
            .buttonStyle(PhotoActionStyle(isDestructive: true))

            Button("Keep", systemImage: "checkmark") {
                reviewSelection(.keep)
            }
            .buttonStyle(PhotoActionStyle())
        }
        .labelStyle(PhotoDecisionLabelStyle())
        .disabled(idsSelected.isEmpty)
        .padding(.bottom, 12)
    }

    /*
     MARK: - Actions
     */

    private func toggleSelection() {
        isSelecting.toggle()
        idsSelected.removeAll()
    }

    private func reviewSelection(_ decision: SwipeSession.Decision) {
        library.review(idsSelected, decision: decision)
        toggleSelection()
        if decision == .trash {
            navigation.showReview()
        }
    }
}
