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
                        VideoPlayer(player: player).aspectRatio(1.3, contentMode: .fit)
                            .clipShape(.rect(cornerRadius: 26))
                        Text("Choose a still frame").font(.headline)
                        ScrollView(.horizontal) {
                            HStack {
                                Button { index = nil } label: {
                                    PhotoImage(photo: item, style: .thumbnail)
                                        .frame(width: 70, height: 88)
                                        .overlay(alignment: .bottom) { Image(systemName: "photo.fill").padding(6).background(.black.opacity(0.7), in: .circle) }
                                        .clipShape(.rect(cornerRadius: 12))
                                }
                                .accessibilityLabel("Original photo")
                                .opacity(index == nil ? 1 : 0.55)
                                ForEach(preview.frames.indices, id: \.self) { position in
                                    Button { select(position) } label: {
                                        Image(decorative: preview.frames[position], scale: 1)
                                            .resizable().scaledToFill().frame(width: 70, height: 88)
                                            .clipShape(.rect(cornerRadius: 12))
                                            .opacity(index == position ? 1 : 0.55)
                                    }
                                    .accessibilityLabel("Frame \(position + 1)")
                                }
                            }
                            .buttonStyle(.plain)
                        }
                        .disabled(copy != nil || isBusy)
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
                            if index == nil {
                                LabeledContent("Estimated savings", value: preview.estimate.fileSizeTitle)
                            }
                            Text("Motion frames may have lower resolution. Saving a still keeps the original.")
                                .font(.footnote).foregroundStyle(.secondary)
                            Button("Save still") { save(preview) }.buttonStyle(PhotoActionStyle())
                        }
                        if isBusy { ProgressView() }
                    } else if isUnavailable {
                        Text("Open the original in Photos to download it to this device, then try again.")
                    } else { ProgressView() }
                }
                .padding(18)
            }
            .disabled(isBusy)
            .navigationTitle("Live Photos")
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

    /*
     MARK: - Actions
     */

    private func select(_ position: Int) {
        index = position
        player?.pause()
        if
            let duration = player?.currentItem?.duration.seconds,
            duration.isFinite
        {
            player?.seek(to: CMTime(seconds: duration * (Double(position) + 0.5) / 12, preferredTimescale: 600))
        }
    }

    private func save(_ preview: LiveStill.Preview) {
        isBusy = true
        Task {
            defer { isBusy = false }
            do {
                copy = try await LiveStill.save(preview, index: index, item: item)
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
