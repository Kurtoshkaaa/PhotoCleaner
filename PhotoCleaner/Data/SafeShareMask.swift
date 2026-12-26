import CoreImage
import Foundation
import Vision

nonisolated struct SafeShareMask: Sendable, Identifiable {

    /*
     MARK: - Properties
     */

    enum Kind: String, CaseIterable, Sendable {
        case face = "Faces"
        case number = "Possible license plates"
        case contact = "Contact details"
        case code = "QR codes"
        case text = "Other text"
        case manual = "Manual masks"

        var symbol: String {
            switch self {
            case .face: "person.crop.square"
            case .number: "car.fill"
            case .contact: "at"
            case .code: "qrcode"
            case .text: "text.viewfinder"
            case .manual: "rectangle.dashed"
            }
        }
    }

    // One normalized, top-left coordinate system for the preview and the flattened export.
    let id = UUID()
    let kind: Kind
    let rect: CGRect

    /*
     MARK: - Init
     */

    init(rect: CGRect) {
        kind = .manual
        self.rect = rect.standardized.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
    }

    init(kind: Kind, visionRect: CGRect) {
        self.kind = kind
        let padding: CGFloat = switch kind {
        case .face: 0.25
        case .number, .code: 0.15
        default: 0.02
        }
        let box = CGRect(x: visionRect.minX, y: 1 - visionRect.maxY, width: visionRect.width, height: visionRect.height)
        rect = box.insetBy(dx: -max(0.004, padding * box.width), dy: -max(0.004, 0.18 * box.height))
            .intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
    }

    /*
     MARK: - Helpers
     */

    func getBounds(in size: CGSize) -> CGRect {
        CGRect(x: rect.minX * size.width, y: rect.minY * size.height,
               width: rect.width * size.width, height: rect.height * size.height)
    }

    static func classify(_ text: String, detector: NSDataDetector?) -> Kind {
        let range = NSRange(text.startIndex..., in: text)
        let address = #"(?i)\b(?:calle|avenida|carrera|plaza|street|avenue|boulevard|road|lane|drive|parkway|улица|ул|проспект|переулок|шоссе|бульвар)\b"#
        if
            text.contains("@") ||
            detector?.firstMatch(in: text, range: range) != nil ||
            text.range(of: #"(?:\d[\s().+-]*){7,}"#, options: .regularExpression) != nil ||
            text.range(of: address, options: .regularExpression) != nil
        {
            return .contact
        }

        // Typical short OCR results on vehicle plates. The user can cover unrecognized plates manually.
        let compact = text.uppercased().filter { !$0.isWhitespace && $0 != "-" && $0 != "·" }
        if
            (4...10).contains(compact.count),
            compact.allSatisfy({ $0.isLetter || $0.isNumber }),
            compact.contains(where: \.isLetter),
            compact.filter(\.isNumber).count >= 2
        {
            return .number
        }
        return .text
    }

    /*
     MARK: - Actions
     */

    // Vision can return an empty list even when OCR succeeds on the same image.
    // Core Image returns lower-left pixel coordinates on our upright bitmap.
    static func detectCodes(in image: CGImage) -> [Self] {
        let input = CIImage(cgImage: image)
        guard
            let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]),
            !input.extent.isEmpty
        else { return [] }

        let scale = CGAffineTransform(scaleX: 1 / input.extent.width, y: 1 / input.extent.height)
        return detector.features(in: input).compactMap { feature in
            let bounds = feature.bounds.intersection(input.extent)
            guard
                !bounds.isEmpty
            else { return nil }

            return Self(kind: .code, visionRect: bounds.applying(scale))
        }
    }

    static func detect(in image: CGImage) throws -> (regions: [Self], isComplete: Bool) {
        let faces = VNDetectFaceRectanglesRequest()
        let codes = VNDetectBarcodesRequest()
        codes.symbologies = [.qr]
        let recognition = VNRecognizeTextRequest()
        recognition.recognitionLevel = .accurate
        recognition.recognitionLanguages = ["en-US", "es-ES", "ru-RU"]
        recognition.usesLanguageCorrection = false
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        var isComplete = true
        for request: VNRequest in [faces, codes, recognition] {
            try Task.checkCancellation()
            PhotoInsights.configure(request)
            do {
                try handler.perform([request])
            } catch {
                isComplete = false
            }
        }

        try Task.checkCancellation()
        var regions = (faces.results ?? []).map { Self(kind: .face, visionRect: $0.boundingBox) }
        let matches = (codes.results ?? []).map { Self(kind: .code, visionRect: $0.boundingBox) }
        regions += matches
        for code in detectCodes(in: image) {
            let center = CGPoint(x: code.rect.midX, y: code.rect.midY)
            if !matches.contains(where: { $0.rect.contains(center) }) {
                regions.append(code)
            }
        }
        let checks: NSTextCheckingResult.CheckingType = [.address, .phoneNumber]
        let detector = try? NSDataDetector(types: checks.rawValue)
        for result in recognition.results ?? [] {
            let candidate = result.topCandidates(1).first?.string ?? ""
            regions.append(Self(kind: classify(candidate, detector: detector), visionRect: result.boundingBox))
        }
        return (regions.filter { !$0.rect.isEmpty }, isComplete)
    }
}
