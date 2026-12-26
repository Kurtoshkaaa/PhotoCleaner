import AVKit
import Photos
import SwiftUI

struct VideoHighlightEditor: View {

    /*
     MARK: - Properties
     */

    let asset: AVAsset
    let item: PhotoItem
    let frames: [CGImage]
    let startTime: Double

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @State private var player: AVPlayer?
    @State private var highlights: VideoHighlights?
    @State private var hasInspected = false
    @State private var isSaving = false
    @State private var message: String?
    @State private var start = 0.0
    @State private var finish = 0.0
    @State private var clips = [Range<Double>]()

    private var duration: Double { item.asset.duration }
    private var minimum: Double { min(0.5, duration * 0.5) }
    private var range: Range<Double> { start..<max(start, finish) }
    private var isTrimmed: Bool { start > 0 || finish < duration }
    private var isDuplicate: Bool { clips.contains(range) }
    private var ranges: [Range<Double>] {
        isTrimmed && !isDuplicate && !range.isEmpty ? clips + [range] : clips
    }

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    if let player {
                        VideoPlayer(player: player)
                            .aspectRatio(1.55, contentMode: .fit)
                            .privateMedia(photo: item)
                            .clipShape(.rect(cornerRadius: 24))

                        if !frames.isEmpty {
                            Timeline
                        }
                        Button("Save current frame", systemImage: "photo.badge.plus") {
                            player.pause()
                            let position = player.currentTime().seconds
                            if position.isFinite { save(frame: position) }
                        }
                        .photoControlStyle().controlSize(.large)

                        Analysis
                        TrimControls
                        ClipList
                    }
                }
                .padding(18)
                .disabled(isSaving)
            }
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .bottom) {
                if isSaving {
                    ProgressView("Saving…").padding(18)
                } else if !ranges.isEmpty {
                    let count = ranges.count
                    Button {
                        save(frame: nil)
                    } label: {
                        if count == 1 { Text("Save copy") } else { Text("Save \(count) clips") }
                    }
                    .buttonStyle(PhotoActionStyle())
                    .padding(.horizontal, 18)
                }
            }
            .background { PhotoCleanerBackground() }
            .navigationTitle("Video highlights")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("Done") { dismiss() }.disabled(isSaving)
            }
            .alert("PhotoCleaner", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(message ?? "")
            }
        }
        .task {
            finish = duration
            player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
            seek(startTime.isFinite ? startTime : 0)
            highlights = await VideoStudio.inspect(asset, duration: duration)
            hasInspected = true
        }
        .interactiveDismissDisabled(isSaving)
        .onDisappear { player?.pause() }
    }

    @ViewBuilder
    private var Timeline: some View {
        VideoFilmstrip(frames: frames) { seek(duration * $0) }
            .privateMedia(photo: item)
            .overlay {
                GeometryReader { geometry in
                    let scale = geometry.size.width / duration
                    ForEach(highlights?.sections ?? []) { section in
                        Capsule().fill(section.kind == .dark ? Color.orange : Color.cyan)
                            .frame(width: max(1, scale * (section.range.upperBound - section.range.lowerBound)), height: 5)
                            .offset(x: scale * section.range.lowerBound)
                    }
                    if isTrimmed {
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(.yellow, lineWidth: 2)
                            .frame(width: max(1, scale * (finish - start)))
                            .offset(x: start * scale)
                    }
                }
                .allowsHitTesting(false)
            }
    }

    @ViewBuilder
    private var Analysis: some View {
        if let highlights {
            if highlights.sections.isEmpty {
                Label("No dark or still sections detected.", systemImage: "checkmark.circle")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    if highlights.isAccidental {
                        Label("Possible accidental recording", systemImage: "exclamationmark.circle")
                            .font(.headline)
                    }
                    Text("Estimated from video frames. Check the picture and sound before trimming.")
                        .font(.footnote).foregroundStyle(.secondary)
                    ScrollView(.horizontal) {
                        HStack {
                            ForEach(highlights.sections) { section in
                                Button { seek(section.range.lowerBound) } label: {
                                    VStack(alignment: .leading) {
                                        Label(section.kind == .dark ? "Low light" : "Still footage",
                                              systemImage: section.kind == .dark ? "moon.fill" : "pause.fill")
                                            .font(.subheadline.bold())
                                        Text(title(section.range)).font(.caption.monospacedDigit())
                                    }
                                    .padding(12)
                                    .photoGlass(in: .rect(cornerRadius: 16), isInteractive: true)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    if let trim = highlights.trim {
                        Button("Try suggested trim", systemImage: "scissors") {
                            start = trim.lowerBound
                            finish = trim.upperBound
                            seek(start)
                        }
                        .photoControlStyle()
                    }
                }
            }
        } else if hasInspected {
            Text("Video analysis unavailable").font(.footnote).foregroundStyle(.secondary)
        } else {
            ProgressView("Checking frames…").font(.footnote)
        }
    }

    @ViewBuilder
    private var TrimControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Trim", systemImage: "scissors").font(.headline).fixedSize(horizontal: false, vertical: true)
            LabeledContent("From", value: time(start))
            Slider(value: $start, in: 0...max(0.001, finish - minimum))
                .accessibilityLabel("From")
                .onChange(of: start) { seek(start) }
            LabeledContent("Until", value: time(finish))
            Slider(value: $finish, in: min(start + minimum, duration - 0.001)...duration)
                .accessibilityLabel("Until")
                .onChange(of: finish) { seek(finish) }
            ViewThatFits(in: .horizontal) {
                HStack { Actions }
                VStack { Actions }
            }
            .photoControlStyle().controlSize(.large)
        }
        .monospacedDigit()
        .padding(16)
        .photoGlass(in: .rect(cornerRadius: 22))
    }

    @ViewBuilder
    private var Actions: some View {
        Button("Add clip", systemImage: "plus") {
            clips.append(range)
            resetTrim()
        }
        .disabled(!isTrimmed || isDuplicate || range.isEmpty)
        Button("Reset", action: resetTrim).disabled(!isTrimmed)
    }

    @ViewBuilder
    private var ClipList: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(clips, id: \.self) { clip in
                HStack {
                    Button(title(clip)) { seek(clip.lowerBound) }
                        .font(.body.monospacedDigit())
                    Spacer()
                    Button("Remove clip", systemImage: "minus.circle") { clips.removeAll { $0 == clip } }
                        .labelStyle(.iconOnly)
                }
                .photoControlStyle().controlSize(.large)
            }
            if
                !ranges.isEmpty,
                let bytes = library.getItem(item.id)?.bytes ?? item.bytes
            {
                let length = ranges.reduce(0.0) { $0 + ($1.upperBound - $1.lowerBound) }
                let estimate = Int64(Double(bytes) * length / duration)
                LabeledContent("Estimated copies", value: estimate.fileSizeTitle)
                LabeledContent("Estimated savings", value: max(0, bytes - estimate).fileSizeTitle)
            }
            Text("The yellow range and added clips save as separate videos. Estimates assume the same bit rate and replacing the original. The original stays in Photos.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    /*
     MARK: - Actions
     */

    private func resetTrim() {
        start = 0
        finish = duration
    }

    private func seek(_ seconds: Double) {
        player?.pause()
        let position = max(0, min(seconds, duration - 0.01))
        player?.seek(to: CMTime(seconds: position, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    private func save(frame: Double?) {
        guard
            !isSaving,
            frame != nil || !ranges.isEmpty
        else { return }

        let selection = ranges
        player?.pause()
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                if let frame {
                    try await VideoStudio.saveFrame(asset, time: frame, source: item)
                } else {
                    try await VideoStudio.saveClips(asset, ranges: selection, source: item)
                    clips.removeAll()
                    resetTrim()
                }
                library.refresh()
                message = String(localized: "Saved to Photos. The original is unchanged.")
            } catch {
                message = error.localizedDescription
            }
        }
    }

    /*
     MARK: - Helpers
     */

    private func time(_ seconds: Double) -> String {
        Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond(padMinuteToLength: 1, fractionalSecondsLength: 1)))
    }

    private func title(_ clip: Range<Double>) -> String {
        time(clip.lowerBound) + " – " + time(clip.upperBound)
    }
}
