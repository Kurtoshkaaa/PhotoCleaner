import SwiftUI

struct BatchCompressionView: View {

    /*
     MARK: - Properties
     */

    @StateObject private var batch: BatchCompression
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.isProtectionLocked) private var isProtectionLocked
    @State private var itemPreview: PhotoItem?
    @State private var removal: BatchCompression.Result?
    @State private var isConfirmingSave = false

    /*
     MARK: - Init
     */

    init(items: [PhotoItem], recipe: CompressionRecipe) {
        _batch = StateObject(wrappedValue: BatchCompression(items: items, recipe: recipe))
    }

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            Group {
                if
                    isProtectionLocked,
                    batch.items.contains(where: library.isProtected)
                {
                    ProtectedMediaGate()
                } else {
                    Contents
                }
            }
            .background { PhotoCleanerBackground() }
            .navigationTitle("Batch compression")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("Done") { dismiss() }.disabled(batch.isRunning || batch.isRemoving)
            }
            .interactiveDismissDisabled(batch.isRunning || batch.isRemoving)
            .onAppear { batch.saveDraft() }
            .onChange(of: batch.preset) { batch.saveDraft() }
            .onChange(of: batch.megabytes) { batch.saveDraft() }
            .onChange(of: batch.shouldKeepLocation) { batch.saveDraft() }
            .onDisappear { batch.cancel() }
            .fullScreenCover(item: $itemPreview) { item in
                PhotoPreview(photo: item, isInspecting: true)
            }
            .alert("PhotoCleaner", isPresented: Binding(
                get: { batch.messageError != nil },
                set: { if !$0 { batch.messageError = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(batch.messageError ?? "")
            }
        }
    }

    @ViewBuilder
    private var Contents: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                Summary
                if
                    batch.results.isEmpty,
                    !batch.isRunning
                {
                    CompressionMetadata(shouldKeepLocation: $batch.shouldKeepLocation)
                }
                Controls
                ForEach(batch.results) { result in
                    row(result)
                }
                ForEach(batch.items.dropFirst(batch.results.count)) { item in
                    HStack {
                        thumbnail(item)
                        Text(item.dateTitle)
                        Spacer()
                        Text(item.bytes?.fileSizeTitle ?? item.resolutionTitle)
                    }
                }
            }
            .padding(18)
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private var Summary: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Batch compression", systemImage: "square.stack.3d.up.fill").font(.headline)
            if batch.results.isEmpty && !batch.isRunning {
                Picker("Quality", selection: $batch.preset) {
                    ForEach(CompressionRecipe.Preset.allCases.filter { $0 != .custom }, id: \.self) { preset in
                        Text(preset.title).tag(preset)
                    }
                }
                .pickerStyle(.menu)
                .tint(.white)
                if batch.preset == .target {
                    CompressionLimitPicker(megabytes: $batch.megabytes, accent: .indigo)
                    Text("The limit applies to each file.")
                        .font(.footnote.bold())
                }
                let volume = MediaVolume(batch.items)
                LabeledContent("Originals", value: volume.title)
                if let estimate = batch.estimate {
                    LabeledContent("Estimated copies", value: (volume.bytes - estimate).fileSizeTitle)
                    LabeledContent("Estimated savings", value: estimate.fileSizeTitle)
                }
                Text("Estimates vary by content. Only smaller copies are saved. Originals stay in Photos.")
                    .font(.footnote)
            } else {
                ProgressView(value: batch.progress).tint(.white)
                Text("\(batch.results.count) / \(batch.items.count)")
                    .font(.title2.bold()).monospacedDigit()
                if
                    batch.isRunning,
                    let seconds = batch.secondsLeft
                {
                    let duration = Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2))
                    Text("About \(duration) left")
                }
                LabeledContent("Potential savings", value: batch.savings.fileSizeTitle)
            }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .padding(18)
        .background(.linearGradient(colors: [theme.color, PhotoCleanerStyle.surface], startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 24))
    }

    @ViewBuilder
    private var Controls: some View {
        if batch.isRunning {
            Button("Pause after this file", action: batch.pauseAfterFile)
                .disabled(batch.isPaused || batch.isStopping)
                .photoControlStyle()
            Button("Cancel", role: .cancel, action: batch.cancel)
                .disabled(batch.isStopping)
        } else if batch.results.count < batch.items.count {
            Button(batch.results.isEmpty ? "Save smaller copies" : "Resume") {
                isConfirmingSave = true
            }
            .buttonStyle(PhotoActionStyle())
            .disabled(batch.isRemoving)
            .confirmationDialog("Save smaller copies to Photos?", isPresented: $isConfirmingSave, titleVisibility: .visible) {
                Button("Save smaller copies") { batch.start(library: library) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Originals are kept. Canceling stops pending files and leaves saved copies in Photos.")
            }
        }
    }

    @ViewBuilder
    private func thumbnail(_ item: PhotoItem) -> some View {
        PhotoImage(photo: item, style: .thumbnail)
            .frame(width: 58, height: 64)
            .clipShape(.rect(cornerRadius: 12))
    }

    @ViewBuilder
    private func row(_ result: BatchCompression.Result) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                thumbnail(result.item)
                VStack(alignment: .leading) {
                    Text(result.message).font(.headline)
                    if result.savings > 0 {
                        Text("\(result.savings.fileSizeTitle) smaller").foregroundStyle(theme.light)
                    }
                }
                Spacer()
            }
            if
                let receipt = result.receipt,
                receipt.isVerified,
                let copy = library.getItem(receipt.identifier)
            {
                Button("Preview copy") { itemPreview = copy }
                    .photoControlStyle()
                    .disabled(batch.isRunning)
                if
                    !batch.idsRemoved.contains(result.id),
                    !result.item.isFavorite,
                    !library.isProtected(result.item),
                    library.getItem(result.id) != nil,
                    library.session.idsMarked.isDisjoint(with: [result.id, receipt.identifier])
                {
                    Button("Delete original", role: .destructive) { removal = result }
                        .disabled(batch.isRunning || batch.isRemoving)
                        .confirmationDialog("Delete the original from Photos?", isPresented: Binding(
                            get: { removal?.id == result.id },
                            set: { if !$0 { removal = nil } }
                        ), titleVisibility: .visible) {
                            Button("Delete original", role: .destructive) {
                                Task { await batch.remove(result, library: library) }
                            }
                            Button("Cancel", role: .cancel) {}
                        } message: {
                            Text("Only the compressed copy will remain. This also removes the original from albums and synced devices.")
                        }
                }
            }
        }
        .padding(14)
        .photoGlass(in: .rect(cornerRadius: 20))
    }
}
