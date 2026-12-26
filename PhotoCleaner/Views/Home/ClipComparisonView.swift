import AVKit
import Photos
import SwiftUI

struct ClipComparisonView: View {

    /*
     MARK: - Properties
     */

    let pair: VideoComparison
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.dynamicTypeSize) private var sizeText
    @State private var players: [AVPlayer] = []
    @State private var hasFailed = false

    /*
     MARK: - Body
     */

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                VStack(spacing: 8) {
                    Text("\(pair.scoreTitle) visual match")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                    ProgressView(value: pair.score)
                    if
                        let first = pair.first.item.bytes,
                        let second = pair.second.item.bytes
                    {
                        LabeledContent("Size difference", value: abs(first - second).fileSizeTitle)
                    }
                    let duration = abs(pair.first.item.asset.duration - pair.second.item.asset.duration)
                    LabeledContent("Duration difference", value: Duration.seconds(duration).formatted(.time(pattern: .minuteSecond)))
                }
                .padding(18)
                .photoGlass(in: .rect(cornerRadius: 22))
                if pair.first.quality > pair.second.quality {
                    Label("Video 1 has a higher resolution or frame rate.", systemImage: "sparkles")
                }
                if players.count == 2 {
                    let layout = sizeText.isAccessibilitySize ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout(alignment: .top))
                    layout {
                        clip(pair.first, index: 0)
                        clip(pair.second, index: 1)
                    }
                    Button(pair.offset == 0 ? "Play together" : "Play matching scenes", systemImage: "play.fill", action: play)
                        .buttonStyle(PhotoActionStyle())
                    Button("Pause", systemImage: "pause.fill") { players.forEach { $0.pause() } }
                        .photoControlStyle()
                } else if hasFailed {
                    Text("Video unavailable")
                } else {
                    ProgressView()
                }
            }
            .multilineTextAlignment(.center)
            .padding(18)
        }
        .scrollIndicators(.hidden)
        .navigationTitle(LocalizedStringKey(pair.kind.rawValue))
        .navigationBarTitleDisplayMode(.inline)
        .background { PhotoCleanerBackground() }
        .task {
            guard
                let first = await VideoStudio.load(pair.first.item),
                let second = await VideoStudio.load(pair.second.item),
                !Task.isCancelled
            else { hasFailed = true; return }

            players = [first, second].map { AVPlayer(playerItem: AVPlayerItem(asset: $0)) }
            players.forEach { $0.isMuted = true }
        }
        .onDisappear { players.forEach { $0.pause() } }
    }

    @ViewBuilder
    private func clip(_ clip: VideoComparison.Clip, index: Int) -> some View {
        let item = clip.item
        let marked = library.session.idsMarked.contains(item.id)
        let other = index == 0 ? pair.second.item : pair.first.item
        VStack(spacing: 10) {
            VideoPlayer(player: players[index]).aspectRatio(0.68, contentMode: .fit)
                .privateMedia(photo: item)
                .clipShape(.rect(cornerRadius: 18))
            Text(item.resolutionTitle).font(.subheadline.bold())
            Text(verbatim: [item.durationTitle, item.bytes?.fileSizeTitle].compactMap { $0 }.joined(separator: " · "))
                .font(.footnote).monospacedDigit()
            let offset = index == 0 ? pair.offset : -pair.offset
            if offset > 0 {
                Text("Starts at \(Duration.seconds(offset).formatted(.time(pattern: .minuteSecond)))")
                    .font(.footnote.bold())
            }
            Text("\(Int(clip.fps.rounded())) fps").font(.caption)
            Button(marked ? "Keep" : "Trash") {
                library.review([item.id], decision: marked ? .keep : .trash)
            }
            .photoControlStyle()
            .disabled(library.isProtected(item) || (!marked && library.session.idsMarked.contains(other.id)))
        }
    }

    /*
     MARK: - Actions
     */

    private func play() {
        let time = CMClockGetTime(CMClockGetHostTimeClock()) + CMTime(seconds: 0.35, preferredTimescale: 600)
        for (index, player) in players.enumerated() {
            let position = CMTime(seconds: max(0, index == 0 ? pair.offset : -pair.offset), preferredTimescale: 600)
            player.automaticallyWaitsToMinimizeStalling = false
            player.setRate(1, time: position, atHostTime: time)
        }
    }
}
