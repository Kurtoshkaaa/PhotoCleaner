import Photos
import SwiftUI

struct PhotoImage: View {

    /*
     MARK: - Properties
     */

    enum Style {
        case thumbnail, card, preview
    }

    let photo: PhotoItem
    let style: Style
    var accent: Binding<Color?>?
    var isPreloading = false
    var setReadyAction: (Bool) -> Void = { _ in }
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.isProtectionLocked) private var isProtectionLocked

    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @State private var image: UIImage?
    @State private var request: PHImageRequestID?
    @State private var hasFailed = false

    /*
     MARK: - Body
     */

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size

            // The viewport, including loading and retry states, never depends on the image size.
            Color.white.opacity(0.06)
                .overlay {
                    if let image {
                        fittedImage(image, size: size)
                            .privateMedia(photo: photo)
                    } else if hasFailed {
                        if style == .thumbnail {
                            Image(systemName: "icloud.slash")
                        } else {
                            Button("Retry download", systemImage: "arrow.clockwise", action: loadImage)
                                .photoControlStyle()
                        }
                    } else {
                        ProgressView()
                    }
                }
                .clipped()
                .animation(style == .card && !isMotionReduced ? .easeOut(duration: 0.16) : nil, value: image != nil)
        }
        .onAppear(perform: loadImage)
        .onDisappear(perform: cancelRequest)
        .onChange(of: isPreloading) {
            if
                !isPreloading,
                image == nil
            {
                cancelRequest()
                loadImage()
            }
        }
        .onChange(of: photo.id) {
            cancelRequest()
            loadImage()
        }
    }

    @ViewBuilder
    private func fittedImage(_ image: UIImage, size: CGSize) -> some View {
        let source = Image(uiImage: image).resizable()
        if style == .card {
            ZStack {
                source
                    .scaledToFill()
                    .frame(width: size.width, height: size.height)
                    .clipped()
                    .blur(radius: 28, opaque: true)
                    .overlay { Color.black.opacity(0.35) }

                source
                    .scaledToFit()
                    .frame(width: size.width, height: size.height)
            }
            .transition(.opacity)
        } else {
            source.aspectRatio(contentMode: style == .thumbnail ? .fill : .fit)
        }
    }

    /*
     MARK: - Actions
     */

    private func loadImage() {
        guard
            request == nil
        else { return }

        hasFailed = false
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = style != .thumbnail && !isPreloading
        let dimension: CGFloat = switch style {
        case .thumbnail: 400 * MediaBudget.thumbnailScale
        case .card: 1600
        case .preview: 3000
        }
        request = PHImageManager.default().requestImage(
            for: photo.asset,
            targetSize: CGSize(width: dimension, height: dimension),
            contentMode: style == .thumbnail ? .aspectFill : .aspectFit,
            options: options
        ) { image, info in
            guard
                info?[PHImageCancelledKey] as? Bool != true,
                info?[PHImageResultIsDegradedKey] as? Bool != true,
                let identifier = info?[PHImageResultRequestIDKey] as? PHImageRequestID
            else { return }

            Task { @MainActor in
                guard
                    request == identifier
                else { return }

                self.image = image
                hasFailed = image == nil
                if hasFailed {
                    request = nil
                }
                setReadyAction(image != nil)
                guard
                    accent != nil || (theme == .adaptive && style == .preview && !isProtectionLocked),
                    let source = image?.cgImage
                else { return }

                let sampled = await PhotoAccent.sample(source)
                guard
                    request == identifier
                else { return }

                accent?.wrappedValue = sampled
                if
                    theme == .adaptive,
                    style == .preview,
                    !isProtectionLocked
                {
                    AdaptivePalette.shared.select(sampled)
                }
            }
        }
    }

    private func cancelRequest() {
        if let request {
            PHImageManager.default().cancelImageRequest(request)
        }
        request = nil
        image = nil
        accent?.wrappedValue = nil
        setReadyAction(false)
    }
}
