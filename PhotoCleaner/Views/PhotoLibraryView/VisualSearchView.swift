import SwiftUI

struct VisualSearchView: View {

    /*
     MARK: - Properties
     */

    let photo: PhotoItem
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.scenePhase) private var scenePhase
    @State private var results = VisualMatches()
    @State private var isPaused = false
    @State private var isUnavailable = false
    @State private var revision = UUID()

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            let items = library.catalog.collections[.photos, default: []]
            let isDone = results.processed >= items.count
            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    PhotoImage(photo: photo, style: .thumbnail)
                        .frame(width: 68, height: 84)
                        .clipShape(.rect(cornerRadius: 17))
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Across all dates").font(.headline)
                        ProgressView(value: Double(results.processed), total: Double(max(1, items.count)))
                            .tint(theme.light)
                        Text("\(results.processed)/\(items.count)").font(.caption.monospacedDigit())
                    }
                    if !isDone && !isUnavailable {
                        Button(isPaused ? "Resume" : "Pause scan", systemImage: isPaused ? "play.fill" : "pause.fill") {
                            isPaused.toggle()
                            revision = UUID()
                        }
                        .labelStyle(.iconOnly).photoControlStyle().controlSize(.large)
                    }
                }
                .padding(14)
                .photoGlass(in: .rect(cornerRadius: 25))

                if isUnavailable {
                    ContentUnavailableView("Preview unavailable", systemImage: "icloud.slash",
                                           description: Text("Open the original in Photos to download it to this device, then try again."))
                } else {
                    Text("Closest visual matches on this device. Results can differ from the original.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if results.unavailable > 0 {
                        Text("Skipped unavailable photos · \(results.unavailable)").font(.caption)
                    }
                    if !results.candidates.isEmpty {
                        PhotoGrid(photos: results.items, idsSelected: .constant([]))
                    } else if isDone {
                        ContentUnavailableView("No close matches", systemImage: "photo.on.rectangle.angled")
                    } else {
                        Spacer()
                        if !isPaused { ProgressView() }
                        Spacer()
                    }
                }
            }
            .padding(.horizontal, 18)
            .navigationTitle("Find similar")
            .navigationBarTitleDisplayMode(.inline)
            .background { PhotoCleanerBackground() }
            .toolbar { Button("Done") { dismiss() } }
            .onReceive(library.$catalog) { _ in
                revision = UUID()
                results = VisualMatches()
                isUnavailable = false
            }
            .onAppear { ProductMetrics.recordTool("visual") }
            .onChange(of: scenePhase) {
                if scenePhase != .active {
                    isPaused = true
                    revision = UUID()
                }
            }
            .task(id: revision, priority: .utility) {
                guard
                    !isPaused,
                    !isDone
                else { return }

                let current = revision
                let available = await VisualSearch().search(photo: photo, in: items, resuming: results) { batch in
                    if current == revision { results = batch }
                }
                if !Task.isCancelled { isUnavailable = !available }
            }
        }
    }
}
