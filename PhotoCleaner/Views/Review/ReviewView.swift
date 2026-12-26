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
    @State private var safety: ReviewSafety?
    @State private var pending: ReviewSafety?
    @State private var isInspecting = false
    @State private var isCheckingImpact = false
    @State private var isPostponing = false

    private var request: ReviewSafety.Request {
        .init(revision: library.reviewRevision, isSessionOnly: isSessionOnly)
    }

    private var idsSelected: Set<String> {
        isSessionOnly ? library.idsSessionMarked : library.session.idsMarked
    }

    private var current: ReviewSafety? {
        safety?.request == request ? safety : nil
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
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                if items.isEmpty {
                    ContentUnavailableView("No files from this session", systemImage: "clock")
                } else {
                    PhotoGrid(photos: items, sections: sections, isReview: true, idsSelected: .constant([]))
                }
                if !items.isEmpty { DeleteBar }
            }
        }
        .task(id: request) {
            let ids = idsSelected
            guard
                !ids.isEmpty
            else {
                safety = nil
                return
            }

            let check = await ReviewSafety.check(request, ids: ids, catalog: library.catalog, scan: library.scan,
                                                kept: library.session.idsKept, shouldProtect: library.isProtectingFavorites)
            if !Task.isCancelled { safety = check }
        }
        .onChange(of: request) {
            isCheckingImpact = false
            pending = nil
            isInspecting = false
            isPostponing = false
            isConfirmationPresented = false
        }
        .sheet(isPresented: $isCheckingImpact) {
            if let current {
                DeletionImpactView(safety: current) {
                    isCheckingImpact = false
                    deletePhotos()
                }
            }
        }
        .sheet(isPresented: $isPostponing) {
            ReviewDelayPicker(ids: idsSelected)
        }
        .sheet(isPresented: $isInspecting) {
            if let current { ReviewSafetyView(safety: current) }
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
            Button("Review later", systemImage: "clock.badge") { isPostponing = true }
                .labelStyle(.iconOnly)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
                .disabled(idsSelected.isEmpty)
                .accessibilityIdentifier("review-later")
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
            .disabled(idsSelected.isEmpty)
    }

    @ViewBuilder
    private var DeleteBar: some View {
        VStack(spacing: 14) {
            if current == nil {
                ProgressView("Checking your selection…").font(.footnote)
            } else if
                let current,
                !current.groups.isEmpty
            {
                Button { isInspecting = true } label: {
                    HStack {
                        Label("Check important items · \(current.idsImportant.count)", systemImage: "exclamationmark.shield.fill")
                        Spacer()
                        Image(systemName: "chevron.right")
                    }
                    .font(.subheadline.bold())
                    .multilineTextAlignment(.leading)
                    .padding(14)
                    .photoGlass(in: .rect(cornerRadius: 18), isInteractive: true)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("review-warnings")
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
                } else if idsSelected.count > 1 {
                    Label("Review before deleting · \(idsSelected.count)", systemImage: "checklist")
                        .labelStyle(PhotoDecisionLabelStyle())
                } else {
                    Label("Delete ^[\(idsSelected.count) item](inflect: true)", systemImage: "trash.fill")
                        .labelStyle(PhotoDecisionLabelStyle())
                }
            }
            .buttonStyle(PhotoActionStyle(isDestructive: idsSelected.count == 1))
            .disabled(current == nil || library.isDeleting)
            .accessibilityIdentifier("review-delete")
            .confirmationDialog(
                "Delete from your library?",
                isPresented: $isConfirmationPresented,
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive, action: deletePhotos)
                Button("Cancel", role: .cancel) {}
            } message: {
                if pending?.request.isSessionOnly == true {
                    Text("Only items from this session will be deleted. Other items will stay in Review.")
                } else if pending?.groups.isEmpty == false {
                    Text("Your selection includes potentially important items. Make sure you have checked them.")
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
        library.review(idsSelected, decision: .keep)
        isSessionOnly = false
    }

    private func requestDeletion() {
        guard
            let current,
            current.ids == idsSelected
        else { return }

        pending = current
        if current.ids.count > 1 {
            isCheckingImpact = true
        } else if shouldConfirmDelete || !current.groups.isEmpty || isSessionOnly {
            isConfirmationPresented = true
        } else {
            deletePhotos()
        }
    }

    private func deletePhotos() {
        guard
            let pending,
            pending.request == request
        else { return }

        Task {
            result = await library.deleteMarkedPhotos(
                ids: pending.ids, isSessionOnly: pending.request.isSessionOnly, revision: pending.request.revision
            )
            if result != nil { isSessionOnly = false }
        }
    }
}
