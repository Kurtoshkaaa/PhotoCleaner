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
    @State private var isSessionOnly = false
    @State private var isBySize = false
    @State private var idsPending = Set<String>()

    private var hasImportantFiles: Bool {
        !library.session.idsMarked.isDisjoint(with: library.catalog.idsImportant)
            || library.session.idsMarked.contains { library.getItem($0)?.isFavorite == true }
    }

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

                let items = library.photosMarked.filter { !isSessionOnly || library.idsSessionMarked.contains($0.id) }
                let copies = Set(library.session.duplicateMatches?.keys.map { $0 } ?? [])
                let sections = ReviewGroup.sections(items, copies: copies, bySize: isBySize)
                ReviewOptions
                if items.isEmpty {
                    ContentUnavailableView("No files from this session", systemImage: "clock")
                } else {
                    PhotoGrid(photos: items, sections: sections, isReview: true, idsSelected: .constant([]))
                }
                if isSessionOnly {
                    Button("Show all before deleting") { isSessionOnly = false }
                        .buttonStyle(PhotoActionStyle())
                } else {
                    DeleteBar
                }
            }
        }
        .onDisappear { result = nil }
        .sensoryFeedback(.success, trigger: result?.count) { _, count in count != nil }
    }

    @ViewBuilder
    private var ReviewOptions: some View {
        HStack {
            Toggle("This session", isOn: $isSessionOnly)
                .toggleStyle(.button)
                .accessibilityIdentifier("review-session")
            Spacer()
            Menu {
                Picker("Sort by", selection: $isBySize) {
                    Text("Newest first").tag(false)
                    Text("Largest first").tag(true)
                }
            } label: {
                Label(isBySize ? "Largest first" : "Newest first", systemImage: "arrow.up.arrow.down")
            }
        }
        .font(.subheadline.bold())
    }

    @ViewBuilder
    private var SelectionSize: some View {
        let volume = isSessionOnly ? MediaVolume(library.idsSessionMarked.compactMap(library.getItem)) : library.volumeMarked
        Text("\(isSessionOnly ? library.idsSessionMarked.count : countMarked) · \(volume.title)")
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
    }

    @ViewBuilder
    private var KeepAllButton: some View {
        Button(isSessionOnly ? "Keep session" : "Keep all", action: keepAll)
            .photoControlStyle()
            .controlSize(.large)
    }

    @ViewBuilder
    private var DeleteBar: some View {
        VStack(spacing: 14) {
            if hasImportantFiles {
                Label("Check important items before deleting.", systemImage: "exclamationmark.shield.fill")
                    .font(.subheadline.bold())
                    .multilineTextAlignment(.center)
            } else if !sizeText.isAccessibilitySize {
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
                if hasImportantFiles {
                    Text("Your selection includes favorites or possible documents, tickets, receipts or QR codes. Check that you no longer need them.")
                } else {
                    Text("You can recover deleted photos in the Photos app.")
                }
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
        library.review(isSessionOnly ? library.idsSessionMarked : library.session.idsMarked, decision: .keep)
        isSessionOnly = false
    }

    private func requestDeletion() {
        idsPending = library.session.idsMarked
        if shouldConfirmDelete || hasImportantFiles {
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
