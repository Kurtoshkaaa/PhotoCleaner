import AVKit
import Photos
import SwiftUI

struct ClipPlayer: View {

    /*
     MARK: - Properties
     */

    let item: PhotoItem
    @Binding var frames: [CGImage]
    let scrubFraction: Double?
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @State private var player: AVPlayer?
    @Environment(\.scenePhase) private var phase

    /*
     MARK: - Body
     */

    var body: some View {
        Group {
            if let player {
                VideoPlayer(player: player).privateMedia(photo: item).allowsHitTesting(false)
            } else {
                Color.clear
            }
        }
        .task(id: item.id) {
            guard
                let asset = await VideoStudio.load(item),
                !Task.isCancelled
            else { return }

            let movie = AVPlayerItem(asset: asset)
            movie.forwardPlaybackEndTime = CMTime(seconds: min(6, item.asset.duration), preferredTimescale: 600)
            let current = AVPlayer(playerItem: movie)
            current.isMuted = true
            player = current
            if phase == .active && !isMotionReduced { current.play() }
            let samples = await VideoStudio.frames(asset, count: 9)
            if !Task.isCancelled { frames = samples }
        }
        .onChange(of: scrubFraction) {
            if let scrubFraction {
                player?.pause()
                player?.currentItem?.forwardPlaybackEndTime = .invalid
                player?.seek(to: CMTime(seconds: item.asset.duration * scrubFraction, preferredTimescale: 600))
            }
        }
        .onChange(of: phase) { player?.pause() }
        .onDisappear { player?.pause() }
    }
}
