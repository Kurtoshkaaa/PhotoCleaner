import CoreImage
import Photos
import UIKit
import Vision

nonisolated struct BattleAnalysis {

    /*
     MARK: - Properties
     */

    struct Face {
        let region: CGRect
        let eyes: MediaSample.Eyes
        let image: CGImage
    }

    struct Frame {
        let sample: MediaSample
        let faces: [Face]
    }

    struct Match: Identifiable {
        let id: Int
        let first: Face
        let second: Face

        var correction: CGSize {
            CGSize(width: second.region.midX - first.region.midX, height: second.region.midY - first.region.midY)
        }
    }

    let first: Frame
    let second: Frame
    let matches: [Match]

    /*
     MARK: - Actions
     */

    @concurrent
    static func analyze(_ firstItem: PhotoItem, _ secondItem: PhotoItem) async -> Self? {
        guard
            let first = await getFrame(firstItem),
            !Task.isCancelled,
            let second = await getFrame(secondItem),
            !Task.isCancelled
        else { return nil }

        let pairs = FacePairing.getPairs(first.faces.map(\.region), second.faces.map(\.region))
        let matches = pairs.enumerated().map { index, pair in
            Match(id: index, first: first.faces[pair.first], second: second.faces[pair.second])
        }
        return Self(first: first, second: second, matches: matches)
    }

    /*
     MARK: - Helpers
     */

    // Small, local previews and face crops stay in memory only while comparing.
    private static func getFrame(_ item: PhotoItem) async -> Frame? {
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .exact
        options.isNetworkAccessAllowed = false
        let image = await MediaImageRequest<UIImage>().load { finishAction in
            PHImageManager.default().requestImage(
                for: item.asset, targetSize: CGSize(width: 1024, height: 1024),
                contentMode: .aspectFit, options: options
            ) { image, info in
                if info?[PHImageResultIsDegradedKey] as? Bool == true { return }
                finishAction(image)
            }
        }
        guard
            !Task.isCancelled,
            let image,
            let upright = getUprightImage(image),
            let sample = MediaSample(item: item, image: upright)
        else { return nil }

        let request = VNDetectFaceLandmarksRequest()
        PhotoInsights.configure(request)
        try? VNImageRequestHandler(cgImage: upright).perform([request])
        let faces = (request.results ?? []).sorted { $0.boundingBox.midX < $1.boundingBox.midX }
        return Frame(sample: sample, faces: faces.compactMap { getFace($0, image: upright) })
    }

    private static func getUprightImage(_ source: UIImage) -> CGImage? {
        guard
            let image = source.cgImage
        else { return nil }

        let orientation: CGImagePropertyOrientation = switch source.imageOrientation {
        case .up: .up
        case .upMirrored: .upMirrored
        case .down: .down
        case .downMirrored: .downMirrored
        case .left: .left
        case .leftMirrored: .leftMirrored
        case .right: .right
        case .rightMirrored: .rightMirrored
        @unknown default: .up
        }
        if orientation == .up { return image }
        let upright = CIImage(cgImage: image).oriented(orientation)
        return CIContext().createCGImage(upright, from: upright.extent)
    }

    private static func getFace(_ face: VNFaceObservation, image: CGImage) -> Face? {
        let box = face.boundingBox
        let region = CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height)
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let frame = region.applying(CGAffineTransform(scaleX: bounds.width, y: bounds.height))
        let crop = frame.insetBy(dx: -frame.width * 0.2, dy: -frame.height * 0.2)
        guard
            frame.width >= 18,
            let thumbnail = image.cropping(to: crop.integral.intersection(bounds))
        else { return nil }

        return Face(region: region, eyes: MediaSample.getEyeStatus(face), image: thumbnail)
    }
}
