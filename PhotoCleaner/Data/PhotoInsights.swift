import CoreImage
import CoreML
import Foundation
import Vision

nonisolated enum PhotoInsights {

    /*
     MARK: - Actions
     */

    // Keep only category identifiers. OCR text and code payloads never enter the cache.
    static func classify(_ image: CGImage) -> [String]? {
        let barcodes = VNDetectBarcodesRequest()
        barcodes.symbologies = [.qr]
        let regions = VNDetectTextRectanglesRequest()
        let handler = VNImageRequestHandler(cgImage: image)
        configure(barcodes)
        configure(regions)
        do {
            try handler.perform([barcodes, regions])
        } catch {
            return nil
        }
        let boxes = regions.results ?? []
        let hasQR = barcodes.results?.isEmpty == false || containsCode(image)
        var tags = hasQR ? ["QR codes"] : []
        guard
            !boxes.isEmpty
        else { return tags }

        let recognition = VNRecognizeTextRequest()
        configure(recognition)
        recognition.recognitionLevel = .accurate
        recognition.recognitionLanguages = ["en-US", "es-ES", "ru-RU"]
        recognition.usesLanguageCorrection = false
        do {
            try handler.perform([recognition])
        } catch {
            return nil
        }
        let lines = (recognition.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        let content = lines.joined(separator: " ").lowercased()
        let hasPrice = content.contains(where: { "$€₽".contains($0) }) || content.range(of: #"\d+[.,]\d{2}\b"#, options: .regularExpression) != nil
        let receipts = ["subtotal", "total", "receipt", "итого", "кассовый", "налог", "importe", "factura", "iva "]
        let tickets = ["boarding", "billete", "entrada", "seat ", "gate ", "flight", "vuelo", "asiento", "рейс", "билет", "посадоч", "место "]
        if
            hasPrice,
            receipts.contains(where: { content.contains($0) })
        {
            tags.append("Receipts")
        }
        if tickets.contains(where: { content.contains($0) }) {
            tags.append("Tickets")
        }
        if lines.count >= 6 {
            tags.append("Documents")
        } else if
            tags.isEmpty,
            !lines.isEmpty,
            boxes.contains(where: { $0.boundingBox.height > 0.065 })
        {
            tags.append("Memes & captions")
        }
        return tags
    }

    private static func containsCode(_ image: CGImage) -> Bool {
        #if targetEnvironment(simulator)
        let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
        return detector?.features(in: CIImage(cgImage: image)).isEmpty == false
        #else
        return false
        #endif
    }

    private static func configure(_ request: VNRequest) {
        #if targetEnvironment(simulator)
        if let devices = try? request.supportedComputeStageDevices {
            for (stage, options) in devices {
                for case .cpu(let cpu) in options {
                    request.setComputeDevice(.cpu(cpu), for: stage)
                }
            }
        }
        #endif
    }
}
