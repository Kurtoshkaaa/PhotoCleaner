import Photos
import AVKit
import SwiftUI

struct ShareCompressionView: View {

    /*
     MARK: - Properties
     */

    private final class Preview {

        /*
         MARK: - Properties
         */

        let result: CompressionOutput

        /*
         MARK: - Init
         */

        init(_ result: CompressionOutput) {
            self.result = result
        }

        deinit { result.discard() }
    }

    let provider: NSItemProvider?
    let finishAction: () -> Void

    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @State private var source: ShareInput?
    @State private var preview: Preview?
    @State private var recipe = CompressionRecipe()
    @State private var progress: Double?
    @State private var isOriginal = false
    @State private var failure: String?
    @State private var isSaving = false
    @State private var isSaved = false
    @State private var isSaveErrorVisible = false
    @State private var isFinished = false
    @State private var attempt = UUID()

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    if let source {
                        Quality
                        if recipe.preset == .target {
                            CompressionLimitPicker(megabytes: $recipe.megabytes, accent: .indigo)
                                .padding(14)
                                .background(.white.opacity(0.07), in: .rect(cornerRadius: 20))
                                .disabled(isSaving)
                        }
                        if let preview {
                            comparison(preview.result, input: source)
                            actions(preview.result, input: source)
                        }
                    }

                    if let failure {
                        ContentUnavailableView {
                            Label("Couldn’t compress this file", systemImage: "photo.badge.exclamationmark")
                        } description: {
                            Text(failure)
                        } actions: {
                            Button("Try again") { attempt = UUID() }
                                .buttonStyle(.glass)
                        }
                    } else if preview == nil {
                        VStack(spacing: 18) {
                            Image(systemName: "arrow.down.right.and.arrow.up.left")
                                .font(.largeTitle.weight(.semibold))
                                .padding(22)
                                .background(.purple.gradient, in: .circle)
                                .accessibilityHidden(true)
                            if let progress {
                                ProgressView("Compressing…", value: progress)
                            } else {
                                ProgressView("Preparing your copy…")
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(30)
                        .background(.white.opacity(0.07), in: .rect(cornerRadius: 28))
                    }
                }
                .padding(20)
            }
            .scrollIndicators(.hidden)
            .background {
                LinearGradient(colors: [Color(red: 0.23, green: 0.12, blue: 0.41), Color(red: 0.07, green: 0.05, blue: 0.13)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()
            }
            .navigationTitle("PhotoCleaner")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark", action: finish)
                        .disabled(isSaving)
                }
            }
        }
        .preferredColorScheme(.dark)
        .tint(.white)
        .interactiveDismissDisabled(isSaving)
        .onChange(of: recipe) {
            preview = nil
            attempt = UUID()
        }
        .task(id: attempt) { await compress() }
        .alert("Couldn’t save the copy", isPresented: $isSaveErrorVisible) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Allow adding photos in Settings or share the copy instead.")
        }
    }

    @ViewBuilder
    private var Quality: some View {
        Menu {
            Picker("Quality", selection: $recipe.preset) {
                ForEach(CompressionRecipe.Preset.allCases.filter { $0 != .custom }, id: \.self) { choice in
                    Text(choice.title).tag(choice)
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
            .padding(.vertical, 12)
            .padding(.horizontal, 16)
            .contentShape(.rect)
        }
        .disabled(isSaving)
        .glassEffect(in: .rect(cornerRadius: 20))
    }

    @ViewBuilder
    private func comparison(_ result: CompressionOutput, input: ShareInput) -> some View {
        VStack(spacing: 14) {
            Picker("Preview", selection: $isOriginal) {
                Text("Original").tag(true)
                Text("Copy").tag(false)
            }
            .pickerStyle(.segmented)

            Color.black.opacity(0.45)
                .aspectRatio(1.25, contentMode: .fit)
                .overlay {
                    if input.isMovie {
                        ShareMovieView(file: isOriginal ? input.file : result.file)
                    } else {
                        Image(decorative: isOriginal ? result.frameOriginal : result.frameCompressed, scale: 1)
                            .resizable()
                            .scaledToFit()
                            .transition(.opacity)
                            .id(isOriginal)
                            .animation(isMotionReduced ? nil : .easeInOut(duration: 0.18), value: isOriginal)
                    }
                }
                .clipShape(.rect(cornerRadius: 22))
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { sizes(result, direction: "arrow.right") }
                VStack(spacing: 6) { sizes(result, direction: "arrow.down") }
            }
            .font(.system(.title2, design: .rounded, weight: .bold))
            if result.savings > 0 {
                Text("\(result.savings.formatted(.byteCount(style: .file))) smaller")
                    .font(.headline)
                    .foregroundStyle(.mint)
            } else {
                Text("This copy isn’t smaller. Try a lower quality.")
                    .font(.subheadline.bold())
            }
            Text(input.isMovie
                 ? "Save an MP4 copy. The original stays unchanged."
                 : "JPEG keeps one frame and flattens transparency. The original stays unchanged.")
                .foregroundStyle(.secondary)
                .font(.footnote)
        }
        .multilineTextAlignment(.center)
        .padding(16)
        .background(.white.opacity(0.07), in: .rect(cornerRadius: 28))
    }

    @ViewBuilder
    private func sizes(_ result: CompressionOutput, direction: String) -> some View {
        Text(result.bytesOriginal, format: .byteCount(style: .file)).foregroundStyle(.secondary)
        Image(systemName: direction).font(.subheadline).accessibilityHidden(true)
        Text(result.bytesCompressed, format: .byteCount(style: .file))
    }

    @ViewBuilder
    private func actions(_ result: CompressionOutput, input: ShareInput) -> some View {
        if result.savings > 0 {
            if isSaved {
                Label("Saved to Photos", systemImage: "checkmark.circle.fill").foregroundStyle(.mint)
            } else {
                Button { save(result, input: input) } label: {
                    Group {
                        if isSaving {
                            ProgressView()
                        } else {
                            Label("Save to Photos", systemImage: "square.and.arrow.down.fill")
                        }
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
                .tint(.purple)
                .disabled(isSaving)
            }

            ShareLink(item: result.file) {
                Label("Share copy", systemImage: "square.and.arrow.up")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.glass)
            .disabled(isSaving)
        }
    }

    /*
     MARK: - Actions
     */

    private func compress() async {
        guard
            !isFinished,
            !isSaving,
            preview == nil
        else { return }

        failure = nil
        progress = nil
        isOriginal = false
        isSaved = false
        do {
            let input: ShareInput
            if let source {
                input = source
            } else {
                input = try await ShareInput.load(provider)
                try Task.checkCancellation()
                source = input
            }
            let token = attempt
            let result = try await input.encode(preset: recipe.preset, megabytes: recipe.megabytes) { value in
                await MainActor.run {
                    if token == attempt { progress = value }
                }
            }
            let output = Preview(result)
            if
                !Task.isCancelled,
                !isFinished,
                token == attempt
            {
                preview = output
            }
        } catch {
            if !Task.isCancelled {
                failure = (error as? CompressionError)?.errorDescription
                    ?? String(localized: "Try one photo or video downloaded to your device.")
            }
        }
    }

    private func save(_ result: CompressionOutput, input: ShareInput) {
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await input.saveCopy(result)
                isSaved = true
            } catch let error as PHPhotosError where error.code == .userCancelled {
                return
            } catch {
                isSaveErrorVisible = true
            }
        }
    }

    private func finish() {
        isFinished = true
        preview = nil
        source = nil
        finishAction()
    }
}

private struct ShareMovieView: View {

    /*
     MARK: - Properties
     */

    let file: URL
    @State private var player: AVPlayer?

    /*
     MARK: - Body
     */

    var body: some View {
        VideoPlayer(player: player)
            .task(id: file) {
                player?.pause()
                player = AVPlayer(url: file)
                player?.isMuted = true
            }
            .onDisappear { player?.pause() }
    }
}
