import AVKit
import Photos
import SwiftUI

struct VideoPreview: View {

    /*
     MARK: - Properties
     */

    let photo: PhotoItem
    @Binding var isReady: Bool
    @State private var player: AVPlayer?
    @State private var request: PHImageRequestID?
    @State private var hasFailed = false

    /*
     MARK: - Body
     */

    var body: some View {
        Color.black.overlay {
            if let player {
                VideoPlayer(player: player)
            } else if hasFailed {
                Button("Retry download", systemImage: "arrow.clockwise", action: loadVideo)
                    .photoControlStyle()
            } else {
                ProgressView()
            }
        }
        .onAppear(perform: loadVideo)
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
