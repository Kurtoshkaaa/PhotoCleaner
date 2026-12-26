import AVKit
import SwiftUI

struct LiveStillView: View {

    /*
     MARK: - Properties
     */

    let item: PhotoItem
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var preview: LiveStill.Preview?
    @State private var player: AVPlayer?
    @State private var copy: LiveStill.Copy?
    @State private var index: Int?
    @State private var frameSelected: Data?
    @Environment(\.cleanerTheme) private var theme
    @State private var message: String?
    @State private var isBusy = false
    @State private var isConfirming = false
    @State private var isUnavailable = false

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    if let preview {
                        VideoPlayer(player: player)
                            .aspectRatio(1.3, contentMode: .fit)
                            .privateMedia(photo: item)
                            .clipShape(.rect(cornerRadius: 26))
                        Text("Choose a still frame").font(.headline)
                        filmstrip(preview)
                        if let copy {
                            Label("Copy verified", systemImage: "checkmark.seal.fill")
                            LabeledContent("Potential savings", value: copy.savings.fileSizeTitle)
                            if let saved = library.getItem(copy.id) {
                                PhotoImage(photo: saved, style: .card)
                                    .aspectRatio(1.4, contentMode: .fit)
                                    .clipShape(.rect(cornerRadius: 20))
                                if canRemove(copy) {
                                    Button("Delete original", role: .destructive) { isConfirming = true }
                                        .confirmationDialog("Delete the original from Photos?", isPresented: $isConfirming, titleVisibility: .visible) {
                                            Button("Delete original", role: .destructive) { remove(copy) }
                                            Button("Cancel", role: .cancel) {}
                                        } message: { Text("The still stays in Photos. The motion, sound and edits of the Live Photo will be lost.") }
                                }
                            }
                        } else {
                            if let frameSelected {
                                let savings = max(0, preview.originalSize - Int64(frameSelected.count))
                                LabeledContent("Estimated savings", value: savings.fileSizeTitle)
                                Button("Save still") { save(preview, data: frameSelected) }.buttonStyle(PhotoActionStyle())
                            } else { ProgressView() }
                            Text("Motion frames may have lower resolution. Saving a still keeps the original.")
                                .font(.footnote).foregroundStyle(.secondary)
                                .task(id: index) {
                                    do {
                                        let data = try await LiveStill.encode(preview, index: index)
                                        if !Task.isCancelled { frameSelected = data }
                                    } catch {
                                        if !Task.isCancelled {
                                            select(nil)
                                            message = error.localizedDescription
                                        }
                                    }
                                }
                        }
                        if isBusy { ProgressView() }
                    } else if isUnavailable {
                        Text("Open the original in Photos to download it to this device, then try again.")
                    } else { ProgressView() }
                }
                .padding(18)
            }
            .scrollIndicators(.hidden)
            .disabled(isBusy)
            .navigationTitle("Best frame")
            .navigationBarTitleDisplayMode(.inline)
            .background { PhotoCleanerBackground() }
            .interactiveDismissDisabled(isBusy)
            .toolbar { Button("Done") { dismiss() }.disabled(isBusy) }
            .task {
                do {
                    let loaded = try await LiveStill.load(item)
                    if Task.isCancelled {
                        loaded.discard()
                        return
                    }
                    preview = loaded
                    player = AVPlayer(url: loaded.movie)
                    player?.isMuted = true
                } catch { isUnavailable = true }
            }
            .onDisappear {
                player?.pause()
                preview?.discard()
            }
            .alert("PhotoCleaner", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(message ?? "") }
        }
    }

    @ViewBuilder
    private func filmstrip(_ preview: LiveStill.Preview) -> some View {
        ScrollViewReader { reader in
            VStack(spacing: 12) {
                if let best = preview.indexBest {
                    Button("Sharpest sample · \(best + 1)", systemImage: "sparkles") {
                        select(best)
                        reader.scrollTo(best, anchor: .center)
                    }
                    .photoControlStyle()
                }
                ScrollView(.horizontal) {
                    HStack {
                        Button { select(nil) } label: {
                            PhotoImage(photo: item, style: .thumbnail)
                                .frame(width: 70, height: 88)
                                .overlay(alignment: .bottom) {
                                    Image(systemName: "photo.fill").padding(6).background(.black.opacity(0.7), in: .circle)
                                }
                                .clipShape(.rect(cornerRadius: 12))
                        }
                        .accessibilityLabel("Original photo")
                        .opacity(index == nil ? 1 : 0.55)
                        ForEach(preview.frames.indices, id: \.self) { position in
                            Button { select(position) } label: {
                                Image(decorative: preview.frames[position], scale: 1)
                                    .resizable().scaledToFill().frame(width: 70, height: 88)
                                    .privateMedia(photo: item)
                                    .clipShape(.rect(cornerRadius: 12))
                                    .opacity(index == position ? 1 : 0.55)
                                    .overlay {
                                        if index == position {
                                            RoundedRectangle(cornerRadius: 12).strokeBorder(theme.light, lineWidth: 3)
                                        }
                                    }
                                    .overlay(alignment: .bottomTrailing) {
                                        if preview.indexBest == position {
                                            Image(systemName: "sparkles").font(.footnote)
                                                .padding(6).background(.black.opacity(0.7), in: .circle).padding(4)
                                        }
                                    }
                            }
                            .id(position)
                            .accessibilityLabel("Frame \(position + 1)")
                            .accessibilityAddTraits(index == position ? .isSelected : [])
                        }
                    }
                    .buttonStyle(.plain)
                }
                .scrollIndicators(.hidden)
            }
            .disabled(copy != nil || isBusy)
        }
    }

    /*
     MARK: - Actions
     */

    private func select(_ position: Int?) {
        if index != position { frameSelected = nil }
        index = position
        player?.pause()
        if
            let position,
            let duration = player?.currentItem?.duration.seconds,
            duration.isFinite
        {
            player?.seek(to: LiveStill.getTime(position, duration: duration), toleranceBefore: .zero, toleranceAfter: .zero)
        }
    }

    private func save(_ preview: LiveStill.Preview, data: Data) {
        isBusy = true
        Task {
            defer { isBusy = false }
            do {
                copy = try await LiveStill.save(preview, data: data, item: item)
                library.refresh()
            } catch { message = error.localizedDescription }
        }
    }

    private func canRemove(_ saved: LiveStill.Copy) -> Bool {
        !item.isFavorite && !library.isProtected(item) && !library.isDeleting &&
            library.session.idsMarked.isDisjoint(with: [item.id, saved.id])
    }

    private func remove(_ saved: LiveStill.Copy) {
        guard
            canRemove(saved)
        else { return }

        isBusy = true
        Task {
            defer { isBusy = false }
            do {
                try await LiveStill.remove(item, keeping: saved)
                library.recordCompression(saved.savings)
                library.refresh()
                dismiss()
            } catch { message = error.localizedDescription }
        }
    }
}
