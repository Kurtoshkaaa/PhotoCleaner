import Photos
import SwiftUI

struct ScreenshotComposer: View {

    /*
     MARK: - Properties
     */

    let items: [PhotoItem]
    let finishAction: () -> Void
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.isProtectionLocked) private var isProtectionLocked

    @State private var suggestion: ScreenshotLayout?
    @State private var pages: [ScreenshotLayout.Page] = []
    @State private var selected = 0
    @State private var output: ScreenshotStudio.Export?
    @State private var saved: PhotoItem?
    @State private var isBusy = false
    @State private var isConfirming = false
    @State private var message: String?

    private var isLocked: Bool {
        isProtectionLocked && items.contains { library.isProtected(library.getItem($0.id) ?? $0) }
    }

    private var idsReview: Set<String> {
        guard
            let saved,
            let copy = library.getItem(saved.id),
            copy.asset.modificationDate == saved.asset.modificationDate,
            !library.session.idsMarked.contains(copy.id),
            !library.isDeleting,
            !isLocked
        else { return [] }

        return Set(items.compactMap { item in
            guard
                let current = library.getItem(item.id),
                current.asset.modificationDate == item.asset.modificationDate,
                !current.isFavorite,
                !library.isProtected(current),
                !library.session.idsMarked.contains(current.id)
            else { return nil }

            return current.id
        })
    }

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            Group {
                if isLocked {
                    ProtectedMediaGate()
                } else if let suggestion {
                    editor(suggestion)
                } else if message == nil {
                    ProgressView("Reading on device…")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { PhotoCleanerBackground() }
            .navigationTitle(items.count == 1 ? "Smart crop" : "Stitch screenshots")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if saved != nil {
                    Button("Done", action: finishAction)
                } else {
                    Button("Back") { dismiss() }.disabled(isBusy)
                }
            }
            .interactiveDismissDisabled(isBusy)
            .task {
                do {
                    let layout = try await ScreenshotStudio.prepare(items)
                    try Task.checkCancellation()
                    suggestion = layout
                    pages = layout.pages
                } catch {
                    if !Task.isCancelled { message = error.localizedDescription }
                }
            }
            .alert("Screenshot studio", isPresented: Binding(
                get: { message != nil }, set: { if !$0 { message = nil } }
            )) {
                Button("OK", role: .cancel) { if suggestion == nil { dismiss() } }
            } message: { Text(message ?? "") }
        }
    }

    @ViewBuilder
    private func editor(_ layout: ScreenshotLayout) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                if output == nil {
                    if items.count > 1 {
                        Label("Matched joins · \(layout.countMatched) / \(items.count - 1)", systemImage: "rectangle.stack")
                            .font(.headline)
                        Picker("Screenshots", selection: $selected) {
                            ForEach(items.indices, id: \.self) { position in
                                Text((position + 1).formatted()).tag(position)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                    SelectedPreview
                    ScreenshotTrimControls(page: $pages[selected], suggestion: layout.pages[selected].trim)
                    Text("Check the edges before saving. Large images may be resized. Originals stay in Photos.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button("Preview copy", systemImage: "eye") { prepareCopy() }
                        .buttonStyle(PhotoActionStyle())
                } else if let output {
                    Text(verbatim: "\(output.width) × \(output.height) · \(Int64(output.data.count).fileSizeTitle)")
                        .font(.footnote.bold())
                    VStack(spacing: 0) {
                        ForEach(pages.indices, id: \.self) { index in
                            if let crop = pages[index].image.cropping(to: pages[index].crop) {
                                Image(decorative: crop, scale: 1)
                                    .resizable().scaledToFit().privateMedia(photo: items[index])
                            }
                        }
                    }
                    .clipShape(.rect(cornerRadius: 16))
                    .accessibilityLabel("Preview copy")
                }
            }
            .padding(18)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom) {
            if let output {
                controls(output)
            }
        }
        .disabled(isBusy)
        .overlay {
            if isBusy {
                ProgressView().padding(20).photoGlass(in: .circle)
            }
        }
    }

    @ViewBuilder
    private var SelectedPreview: some View {
        if let crop = pages[selected].image.cropping(to: pages[selected].crop) {
            Image(decorative: crop, scale: 1)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity)
                .containerRelativeFrame(.vertical) { length, _ in max(170, length * 0.36) }
                .privateMedia(photo: items[selected])
                .background(.black.opacity(0.15), in: .rect(cornerRadius: 20))
                .clipShape(.rect(cornerRadius: 20))
        }
    }

    @ViewBuilder
    private func controls(_ output: ScreenshotStudio.Export) -> some View {
        VStack(spacing: 10) {
            if saved != nil {
                Label("Copy verified", systemImage: "checkmark.seal.fill")
                    .font(.headline).foregroundStyle(theme.light)
                if !idsReview.isEmpty {
                    Button("Review originals · \(idsReview.count)", systemImage: "tray") { isConfirming = true }
                        .photoControlStyle()
                        .confirmationDialog("Move originals to Review?", isPresented: $isConfirming, titleVisibility: .visible) {
                            Button("Move to Review") {
                                let ids = idsReview
                                guard
                                    !ids.isEmpty
                                else { return }

                                library.review(ids, decision: .trash)
                                library.saveProgress(shouldDelay: false)
                                finishAction()
                            }
                            Button("Cancel", role: .cancel) {}
                        } message: {
                            Text("Protected photos and favorites stay untouched. Nothing is deleted from Photos.")
                        }
                }
            } else {
                HStack {
                    Button("Edit", systemImage: "slider.horizontal.3") { self.output = nil }
                    Spacer()
                    ShareLink(item: output, preview: SharePreview("Screenshot studio"))
                }
                .photoControlStyle()
                Button("Save copy", systemImage: "square.and.arrow.down") { save(output) }
                    .buttonStyle(PhotoActionStyle())
            }
        }
        .padding(14)
        .photoGlass(in: .rect(cornerRadius: 24))
        .padding(.horizontal, 16)
    }

    /*
     MARK: - Actions
     */

    private func prepareCopy() {
        isBusy = true
        Task {
            defer { isBusy = false }
            do {
                output = try await ScreenshotStudio.export(pages)
            } catch { message = error.localizedDescription }
        }
    }

    private func save(_ export: ScreenshotStudio.Export) {
        guard
            !isBusy,
            !isLocked
        else { return }

        isBusy = true
        Task {
            defer { isBusy = false }
            do {
                saved = try await ScreenshotStudio.save(export)
                library.refresh()
            } catch { message = error.localizedDescription }
        }
    }
}
