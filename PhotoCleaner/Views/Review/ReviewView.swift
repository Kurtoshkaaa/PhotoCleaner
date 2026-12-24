import SwiftUI

struct ReviewView: View {

    /*
     MARK: - Properties
     */

    @Environment(\.dynamicTypeSize) private var sizeText
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel
    @AppStorage("photoCleanerAskBeforeDeletingMarkedPhotos") private var shouldConfirmDelete = true
    @AppStorage("swipeReversed") private var isReversed = false
    @State private var isConfirmationPresented = false
    @State private var result: CleanupResult?
    @State private var idsPending = Set<String>()

    private var countMarked: Int {
        library.session.idsMarked.count
    }

    /*
     MARK: - Body
     */

    var body: some View {
        PhotoPage(title: "Review") {
            if let result {
                CleanupSummary(result: result)
            } else if countMarked == 0 {
                EmptyTrash
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        SelectionSize
                        Spacer()
                        KeepAllButton
                    }
                    VStack {
                        SelectionSize
                        KeepAllButton
                    }
                }
                .font(.headline)

                /*
                 */

                PhotoGrid(photos: library.photosMarked, isReview: true, idsSelected: .constant([]))
                DeleteBar
            }
        }
        .onDisappear { result = nil }
        .sensoryFeedback(.success, trigger: result?.count) { _, count in count != nil }
    }

    @ViewBuilder
    private var SelectionSize: some View {
        Text("\(countMarked) · \(library.volumeMarked.title)")
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
    }

    @ViewBuilder
    private var KeepAllButton: some View {
        Button("Keep all", action: keepAll)
            .photoControlStyle()
            .controlSize(.large)
    }

    @ViewBuilder
    private var DeleteBar: some View {
        VStack(spacing: 14) {
            if !sizeText.isAccessibilitySize {
                Text("Tap an item to preview it or \(Image(systemName: "arrow.uturn.backward")) to keep it.")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }

            Button(action: requestDeletion) {
                if library.isDeleting {
                    ProgressView()
                        .tint(.white)
                } else {
                    Label("Delete ^[\(countMarked) item](inflect: true)", systemImage: "trash.fill")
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
            VStack(spacing: 12) {
                Image(.onboardingImageStep3)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 180)
                    .accessibilityHidden(true)
                Text("Trash is empty")
                    .font(.title2.bold())
            }
        } description: {
            Text(isReversed
                 ? "Swipe right to collect items here. You can check them before deleting."
                 : "Swipe left to collect items here. You can check them before deleting.")
        } actions: {
            Button("Back to swipe", systemImage: "rectangle.stack", action: navigation.showSwipe)
                .photoControlStyle()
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
        idsPending = library.session.idsMarked
        if shouldConfirmDelete {
            isConfirmationPresented = true
        } else {
            deletePhotos()
        }
    }

    private func deletePhotos() {
        Task {
            result = await library.deleteMarkedPhotos(ids: idsPending)
        }
    }
}
