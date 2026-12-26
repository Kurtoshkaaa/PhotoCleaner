import AVKit
import Photos
import SwiftUI

struct CompressionEditor: View {

    /*
     MARK: - Properties
     */

    let item: PhotoItem
    let finishAction: () -> Void

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @StateObject private var job = CompressionJob()
    @State private var recipe = CompressionRecipe()
    @State private var hasLoadedDraft = false
    @State private var player: AVPlayer?
    @Environment(\.isProtectionLocked) private var isProtectionLocked
    @State private var isPlayingCopy = false
    @State private var isConfirmingDeletion = false
    @Environment(\.cleanerTheme) private var theme

    private var isMarked: Bool { library.session.idsMarked.contains(item.id) }

    /*
     MARK: - Body
     */

    var body: some View {
        if
            isProtectionLocked,
            library.isProtected(library.getItem(item.id) ?? item)
        {
            ProtectedMediaGate().background { PhotoCleanerBackground() }
        } else {
            Editor
        }
    }

    @ViewBuilder
    private var Editor: some View {
        ScrollView {
            VStack(spacing: 16) {
                Preview

                /*
                 */

                if let receipt = job.receipt {
                    savedCopy(receipt)
                } else {
                    Options
                    CompressionMetadata(shouldKeepLocation: $recipe.shouldKeepLocation)
                        .disabled(job.isEncoding)
                    if job.isEncoding {
                        Button("Cancel", action: job.discard)
                            .photoControlStyle()
                    } else if let output = job.output {
                        Button("Save smaller copy", systemImage: "square.and.arrow.down") {
                            Task { await job.save(item, shouldKeepLocation: recipe.shouldKeepLocation) }
                        }
                        .buttonStyle(PhotoActionStyle())
                        .disabled(output.savings <= 0 || isMarked)
                        if
                            recipe.preset == .target,
                            output.savings > 0
                        {
                            ShareLink(item: output.file) {
                                Label("Share copy", systemImage: "square.and.arrow.up")
                            }
                            .photoControlStyle()
                        }
                    } else {
                        Button("Preview compression", systemImage: "wand.and.stars") {
                            CompressionDraft.save(.editor, items: [item], recipe: recipe)
                            job.start(item: item, recipe: recipe)
                        }
                        .buttonStyle(PhotoActionStyle())
                        .disabled(isMarked)
                    }
                    Text(item.isVideo
                         ? String(localized: "Exports an MP4. The original stays in Photos until you choose to remove it.")
                         : String(localized: "JPEG copies flatten edits and transparency. The original stays in Photos until you choose to remove it."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .multilineTextAlignment(.center)
        }
        .scrollIndicators(.hidden)
        .disabled(job.isSaving)
        .overlay {
            if job.isSaving {
                ProgressView("Updating Photos…")
                    .padding(22)
                    .photoGlass(in: .rect(cornerRadius: 20))
            }
        }
        .background { PhotoCleanerBackground() }
        .navigationTitle(item.isVideo ? String(localized: "Compress video") : String(localized: "Compress photo"))
        .navigationBarBackButtonHidden(job.isSaving)
        .interactiveDismissDisabled(job.isSaving)
        .onAppear {
            guard
                !hasLoadedDraft
            else { return }

            hasLoadedDraft = true
            if
                let draft = CompressionDraft.load(.editor),
                draft.records.first?.id == item.id,
                draft.records.first?.version == item.asset.modificationDate
            {
                recipe = draft.recipe
            }
        }
        .onChange(of: recipe) { _, value in
            job.discard()
            CompressionDraft.save(.editor, items: [item], recipe: value)
        }
        .onDisappear { job.discard() }
        .alert("Compression", isPresented: Binding(
            get: { job.messageError != nil },
            set: { if !$0 { job.messageError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(job.messageError ?? "")
        }
        .sheet(isPresented: $isPlayingCopy, onDismiss: { player = nil }) {
            VideoPlayer(player: player)
                .privateMedia(photo: item)
                .onAppear { player?.play() }
                .onDisappear { player?.pause() }
        }
    }

    @ViewBuilder
    private var Preview: some View {
        if let output = job.output {
            CompressionComparison(output: output)
                .privateMedia(photo: item)
            if item.isVideo {
                Button("Play compressed video", systemImage: "play.fill") {
                    player = AVPlayer(url: output.file)
                    isPlayingCopy = true
                }
                .photoControlStyle()
            }

            VStack(spacing: 6) {
                Text("\(output.bytesOriginal.fileSizeTitle) → \(output.bytesCompressed.fileSizeTitle)")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                if output.savings > 0 {
                    Text("\(output.savings.fileSizeTitle) smaller")
                        .foregroundStyle(theme.light)
                } else {
                    Text("No space saved. Try a lower quality.")
                        .foregroundStyle(.orange)
                }
            }
        } else {
            Color.clear
                .aspectRatio(4 / 3, contentMode: .fit)
                .overlay {
                    PhotoImage(photo: item, style: .thumbnail)
                        .accessibilityHidden(true)
                }
                .overlay(alignment: .bottom) {
                    if job.isEncoding {
                        VStack(spacing: 8) {
                            Text("Preparing preview…")
                            ProgressView(value: job.progress)
                                .tint(.white)
                        }
                        .padding()
                        .background(.black.opacity(0.7), in: .rect(cornerRadius: 16))
                        .padding(12)
                    } else {
                        Text(item.detailTitle)
                            .font(.footnote.bold())
                            .multilineTextAlignment(.center)
                            .padding(10)
                            .background(.black.opacity(0.7), in: .rect(cornerRadius: 20))
                            .padding(12)
                    }
                }
                .clipShape(.rect(cornerRadius: 24))
        }
    }

    @ViewBuilder
    private var Options: some View {
        VStack(spacing: 14) {
            Menu {
                Picker("Preset", selection: $recipe.preset) {
                    ForEach(CompressionRecipe.Preset.allCases, id: \.self) { preset in
                        Text(preset.title).tag(preset)
                    }
                }
            } label: {
                HStack {
                    Label(recipe.preset.title, systemImage: "slider.horizontal.3")
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down")
                }
                .font(.headline)
                .foregroundStyle(.primary)
                .contentShape(.rect)
            }

            if recipe.preset == .custom {
                if item.isVideo {
                    Picker("Resolution limit", selection: $recipe.resolutionCustom) {
                        ForEach(CompressionRecipe.Resolution.allCases, id: \.self) { resolution in
                            Text("\(resolution.rawValue.formatted(.number.grouping(.never)))p").tag(resolution)
                        }
                    }
                    .tint(theme.light)
                } else {
                    Slider(value: $recipe.qualityCustom, in: 0.25...0.95, step: 0.05) {
                        Text("JPEG quality")
                    }
                    .tint(theme.light)
                }
            }
            if recipe.preset == .target {
                CompressionLimitPicker(megabytes: $recipe.megabytes, accent: theme.color)
                if
                    job.output == nil,
                    let limit = recipe.byteLimit
                {
                    let budget = Double(min(limit, item.bytes ?? limit))
                    if item.isVideo {
                        let rate = budget * 8 / max(1, item.asset.duration)
                        Text(rate < 700_000 ? "Low video quality likely at this size." : "Automatic video quality")
                            .font(.footnote.bold())
                            .foregroundStyle(rate < 700_000 ? Color.orange : theme.light)
                    } else {
                        let area = Double(item.asset.pixelWidth) * Double(item.asset.pixelHeight)
                        Text(budget < area * 0.12 ? "Resolution may decrease at this size." : "Automatic JPEG quality")
                            .font(.footnote.bold())
                            .foregroundStyle(budget < area * 0.12 ? Color.orange : theme.light)
                    }
                }
            } else {
                Text(item.isVideo
                     ? String(localized: "MP4 · Up to \(recipe.resolution.rawValue.formatted(.number.grouping(.never)))p")
                     : String(localized: "JPEG · \(recipe.quality.formatted(.percent)) · Up to \(recipe.edgeMaximum.formatted(.number.grouping(.never))) px"))
                    .font(.subheadline)
                    .foregroundStyle(theme.light)
            }
        }
        .padding(18)
        .photoGlass(in: .rect(cornerRadius: 22))
        .disabled(job.isEncoding)
    }

    @ViewBuilder
    private func savedCopy(_ receipt: CompressionReceipt) -> some View {
        Label(receipt.isVerified ? String(localized: "Copy saved and verified") : String(localized: "Copy saved"),
              systemImage: "checkmark.circle.fill")
            .font(.headline)
            .foregroundStyle(theme.light)

        if !receipt.isVerified {
            Text(CompressionError.verification.localizedDescription)
        }

        Button("Keep both") {
            let marked = markedIdentifiers(receipt)
            if !marked.isEmpty {
                library.review(marked, decision: .keep)
                library.saveProgress(shouldDelay: false)
            }
            finishAction()
        }
        .buttonStyle(PhotoActionStyle())

        if
            receipt.isVerified,
            !item.isFavorite,
            !library.isProtected(item),
            markedIdentifiers(receipt).isEmpty
        {
            Button("Delete original", role: .destructive) { isConfirmingDeletion = true }
                .photoControlStyle()
                .confirmationDialog(
                    "Delete the original from Photos?",
                    isPresented: $isConfirmingDeletion,
                    titleVisibility: .visible
                ) {
                    Button("Delete original", role: .destructive) {
                        Task {
                            guard
                                markedIdentifiers(receipt).isEmpty,
                                !library.isDeleting,
                                !library.isProtected(item)
                            else { return }

                            if await job.removeOriginal(item) {
                                library.recordCompression(job.output?.savings ?? 0)
                                finishAction()
                            }
                        }
                    }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("Only the compressed copy will remain. This also removes the original from albums and synced devices.")
                }
        }
    }

    /*
     MARK: - Helpers
     */

    private func markedIdentifiers(_ receipt: CompressionReceipt) -> Set<String> {
        CompressionEligibility.markedIdentifiers(
            original: item.id, copy: receipt.identifier, in: library.session.idsMarked
        )
    }
}
