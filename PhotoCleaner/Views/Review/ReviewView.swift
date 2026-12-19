import SwiftUI

struct ReviewView: View {

    /*
     MARK: - Properties
     */

    @Environment(\.dynamicTypeSize) private var sizeText
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel
    @AppStorage("photoCleanerAskBeforeDeletingMarkedPhotos") private var shouldConfirmDelete = true
    @State private var isConfirmationPresented = false
    @State private var countDeleted = 0

    private var countMarked: Int {
        library.session.idsMarked.count
    }

    /*
     MARK: - Body
     */

    var body: some View {
        PhotoPage(title: "Review trash") {
            if countMarked == 0 {
                EmptyTrash
            } else {
                HStack {
                    Text("^[\(countMarked) photo](inflect: true)")
                        .foregroundStyle(.secondary)

                    Spacer()

                    Button("Keep all", action: keepAll)
                        .buttonStyle(.glass)
                        .controlSize(.large)
                }
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.55)

                /*
                 */

                PhotoGrid(photos: library.photosMarked, isReview: true, idsSelected: .constant([]))
                DeleteBar
            }
        }
        .onDisappear { countDeleted = 0 }
        .alert("Could not delete photos", isPresented: Binding(
            get: { library.messageError != nil },
            set: { if !$0 { library.messageError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(library.messageError ?? "")
        }
    }

    @ViewBuilder
    private var DeleteBar: some View {
        VStack(spacing: 14) {
            if !sizeText.isAccessibilitySize {
                Text("Tap a photo to preview it or \(Image(systemName: "arrow.uturn.backward")) to keep it.")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }

            Button(action: requestDeletion) {
                if library.isDeleting {
                    ProgressView()
                        .tint(.white)
                } else {
                    Label("Delete ^[\(countMarked) photo](inflect: true)", systemImage: "trash.fill")
                        .labelStyle(PhotoDecisionLabelStyle())
                }
            }
            .buttonStyle(PhotoActionStyle(isDestructive: true))
            .confirmationDialog(
                "Delete from your library?",
                isPresented: $isConfirmationPresented,
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive, action: deletePhotos)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("You can recover deleted photos in the Photos app.")
            }
        }
        .padding(.bottom, 16)
    }

    @ViewBuilder
    private var EmptyTrash: some View {
        ContentUnavailableView {
            Label {
                if countDeleted == 0 {
                    Text("Trash is empty")
                } else {
                    Text("^[\(countDeleted) photo](inflect: true) deleted")
                }
            } icon: {
                Image(systemName: countDeleted == 0 ? "trash" : "checkmark.circle.fill")
                    .foregroundStyle(PhotoCleanerStyle.lavender)
            }
        } description: {
            if countDeleted == 0 {
                Text("Swipe left to collect photos here. You can check them before deleting.")
            } else {
                Text("You can recover them from Recently Deleted in Photos.")
            }
        } actions: {
            Button("Back to swipe", systemImage: "rectangle.stack", action: navigation.showSwipe)
                .buttonStyle(.glass)
                .controlSize(.large)
        }
    }

    /*
     MARK: - Actions
     */

    private func keepAll() {
        library.review(library.session.idsMarked, decision: .keep)
    }

    private func requestDeletion() {
        if shouldConfirmDelete {
            isConfirmationPresented = true
        } else {
            deletePhotos()
        }
    }

    private func deletePhotos() {
        Task {
            countDeleted = await library.deleteMarkedPhotos()
        }
    }
}
