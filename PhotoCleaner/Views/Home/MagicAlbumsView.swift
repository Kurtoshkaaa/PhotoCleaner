import SwiftUI

struct MagicAlbumsView: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @Namespace private var covers
    @State private var suggestions: [MediaMoment]?
    @State private var revision = UUID()

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    Label("Choose your favorites from each suggestion. Albums are only created when you confirm.",
                          systemImage: "sparkles")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    if let suggestions {
                        if suggestions.isEmpty {
                            ContentUnavailableView(
                                "No album ideas yet",
                                systemImage: "photo.stack",
                                description: Text("Albums need at least two different photos. Protected, postponed and marked items are skipped.")
                            )
                        }
                        ForEach(suggestions) { moment in
                            NavigationLink {
                                let detail = MomentDetail(moment: moment, closeAction: { dismiss() }, isSuggestion: true)
                                if isMotionReduced {
                                    detail
                                } else {
                                    detail.navigationTransition(.zoom(sourceID: moment.id, in: covers))
                                }
                            } label: {
                                cover(moment)
                            }
                            .buttonStyle(.plain)
                            .matchedTransitionSource(id: moment.id, in: covers)
                            .accessibilityIdentifier("album-\(moment.id)")
                        }
                    } else {
                        LibrarySkeleton()
                    }
                }
                .padding(18)
            }
            .scrollIndicators(.hidden)
            .navigationTitle("Magic albums")
            .navigationBarTitleDisplayMode(.inline)
            .background { PhotoCleanerBackground() }
            .toolbar { Button("Done") { dismiss() } }
            .safeAreaInset(edge: .bottom) { ScanAction }
            .onReceive(library.$catalog) { _ in revision = UUID() }
            .onReceive(library.$sessionRevision) { _ in revision = UUID() }
            .task(id: revision) {
                let ideas = await MagicAlbum.suggest(in: library.catalog, session: library.session)
                if !Task.isCancelled { suggestions = ideas }
            }
        }
    }

    @ViewBuilder
    private func cover(_ moment: MediaMoment) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Color.clear
                .aspectRatio(1.95, contentMode: .fit)
                .overlay {
                    HStack(spacing: 4) {
                        if let first = moment.items.first {
                            PhotoImage(photo: first, style: .thumbnail)
                        }
                        VStack(spacing: 4) {
                            ForEach(moment.items.dropFirst().prefix(2)) { photo in
                                PhotoImage(photo: photo, style: .thumbnail)
                            }
                        }
                        .containerRelativeFrame(.horizontal) { width, _ in width * 0.31 }
                    }
                }
                .clipShape(.rect(cornerRadius: 20))
                .accessibilityHidden(true)

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(moment.title)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(moment.items.count) items")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "arrow.right.circle.fill")
                    .font(.title2)
                    .foregroundStyle(theme.light)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 6)
        }
        .multilineTextAlignment(.leading)
        .padding(10)
        .photoGlass(in: .rect(cornerRadius: 28), isInteractive: true)
    }

    @ViewBuilder
    private var ScanAction: some View {
        if let progress = library.scanProgress {
            ProgressView(value: progress)
                .padding(.horizontal, 18)
                .tint(theme.light)
                .accessibilityLabel("Scanning library")
        } else if library.scan?.categories == nil || library.isScanPaused {
            Button(action: library.startScan) {
                Label(library.isScanPaused ? "Resume scan" : "Scan for more ideas", systemImage: "viewfinder")
            }
            .photoControlStyle()
            .controlSize(.large)
            .disabled(library.photos.isEmpty)
            .padding(.bottom, 12)
        }
    }
}
