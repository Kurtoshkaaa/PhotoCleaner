import AVKit
import Photos
import SwiftUI

struct VideoPreview: View {

    /*
     MARK: - Properties
     */

    let photo: PhotoItem
    private struct EditorInput: Identifiable {
        let id = UUID()
        let asset: AVAsset
        let start: Double
    }

    @Binding var isReady: Bool
    @State private var player: AVPlayer?
    @State private var request: PHImageRequestID?
    var canEdit = true
    @State private var frames: [CGImage] = []
    @State private var editor: EditorInput?
    @State private var isCompressing = false
    @State private var hasFailed = false

    /*
     MARK: - Body
     */

    var body: some View {
        Color.black.overlay {
            if let player {
                VideoPlayer(player: player)
                    .privateMedia(photo: photo)
            } else if hasFailed {
                Button("Retry download", systemImage: "arrow.clockwise", action: loadVideo)
                    .photoControlStyle()
            } else {
                ProgressView()
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let player {
                VideoControls
                    .padding(.horizontal, 16)
                    .task {
                        if let asset = player.currentItem?.asset {
                            frames = await VideoStudio.frames(asset, count: 9)
                        }
                    }
            }
        }
        .onAppear(perform: loadVideo)
        .sheet(isPresented: $isCompressing) {
            NavigationStack {
                CompressionEditor(item: photo) { isCompressing = false }
                    .toolbar { Button("Close") { isCompressing = false } }
            }
        }
        .sheet(item: $editor) { input in
            VideoHighlightEditor(asset: input.asset, item: photo, frames: frames, startTime: input.start)
        }
        .onDisappear {
            if let request {
                PHImageManager.default().cancelImageRequest(request)
            }
            request = nil
            player?.pause()
            player = nil
            isReady = false
        }
    }

    /*
     MARK: - Actions
     */

    @ViewBuilder
    private var VideoControls: some View {
        VStack(spacing: 8) {
            if !frames.isEmpty {
                VideoFilmstrip(frames: frames) { seek(photo.asset.duration * $0) }
                    .privateMedia(photo: photo)
            }
            if
                canEdit,
                photo.asset.duration.isFinite,
                photo.asset.duration > 0.01
            {
                ViewThatFits(in: .horizontal) {
                    HStack { EditingButtons }
                    VStack { EditingButtons }
                }
                .photoControlStyle()
            }
        }
    }

    @ViewBuilder
    private var EditingButtons: some View {
        Button("Trim", systemImage: "scissors") {
            guard
                let player,
                let asset = player.currentItem?.asset
            else { return }

            player.pause()
            editor = EditorInput(asset: asset, start: player.currentTime().seconds)
        }
        .accessibilityHint("Video highlights")
        Button("Compress") {
            player?.pause()
            isCompressing = true
        }
    }

    private func seek(_ seconds: Double) {
        player?.pause()
        player?.seek(to: CMTime(seconds: seconds, preferredTimescale: 600))
    }

    private func loadVideo() {
        hasFailed = false
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = true
        request = PHImageManager.default().requestPlayerItem(forVideo: photo.asset, options: options) { item, info in
            let identifier = info?[PHImageResultRequestIDKey] as? PHImageRequestID
            Task { @MainActor in
                guard
                    let request,
                    identifier == request
                else { return }

                if let item {
                    player = AVPlayer(playerItem: item)
                    isReady = true
                } else {
                    hasFailed = true
                }
            }
        }
    }
}
