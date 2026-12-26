import Photos
import UIKit
import Vision

nonisolated struct PhotoText {

    /*
     MARK: - Properties
     */

    let lines: String
    let codes: [String]

    /*
     MARK: - Actions
     */

    @concurrent
    static func read(_ item: PhotoItem, includeCodes: Bool) async -> Self? {
        let image = await MediaImageRequest<CGImage>().load { finish in
            let options = PHImageRequestOptions()
            options.isNetworkAccessAllowed = false
            options.deliveryMode = .highQualityFormat
            options.resizeMode = .fast
            return PHImageManager.default().requestImage(
                for: item.asset, targetSize: CGSize(width: 1800, height: 1800),
                contentMode: .aspectFit, options: options
            ) { image, info in
                if info?[PHImageResultIsDegradedKey] as? Bool != true { finish(image?.cgImage) }
            }
        }
        guard
            let image,
            !Task.isCancelled
        else { return nil }

        let recognition = VNRecognizeTextRequest()
        PhotoInsights.configure(recognition)
        recognition.recognitionLevel = .accurate
        recognition.recognitionLanguages = ["en-US", "es-ES", "ru-RU"]
        recognition.usesLanguageCorrection = false
        let handler = VNImageRequestHandler(cgImage: image)
        var codes: [String] = []
        if includeCodes {
            let barcode = VNDetectBarcodesRequest()
            PhotoInsights.configure(barcode)
            barcode.symbologies = [.qr]
            try? handler.perform([barcode])
            codes = (barcode.results ?? []).compactMap(\.payloadStringValue)
        }
        do {
            try handler.perform([recognition])
        } catch {
            return codes.isEmpty ? nil : Self(lines: "", codes: codes)
        }
        let lines = (recognition.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        return Self(lines: lines.joined(separator: "\n"), codes: codes)
    }
}

// Deliberately session-only. The text is never part of a media scan snapshot or widget.
actor PhotoTextIndex {

    /*
     MARK: - Properties
     */

    static let shared = PhotoTextIndex()
    static let enabledKey = "textSearchEnabled"
    var countIndexed: Int { entries.values.lazy.filter { !$0.text.isEmpty }.count }
    private var entries: [String: (version: Date, text: String)] = [:]
    private var generation = UUID()

    /*
     MARK: - Actions
     */

    func limitAccess(to ids: Set<String>) {
        guard
            !entries.isEmpty || UserDefaults.standard.bool(forKey: Self.enabledKey)
        else { return }

        generation = UUID()
        entries = entries.filter { ids.contains($0.key) }
    }

    func clear() {
        generation = UUID()
        entries.removeAll()
    }

    func build(_ items: [PhotoItem], updateAction: @MainActor @Sendable (Int, Int) async -> Void) async {
        let token = UUID()
        generation = token
        var indexed = 0
        for (position, item) in items.enumerated() {
            guard
                generation == token,
                !Task.isCancelled
            else { return }

            let version = item.asset.modificationDate ?? .distantPast
            if entries[item.id]?.version != version {
                let result = await PhotoText.read(item, includeCodes: false)
                guard
                    generation == token,
                    !Task.isCancelled
                else { return }

                entries[item.id] = result.map { (version, String($0.lines.prefix(6000))) }
            }
            if entries[item.id]?.text.isEmpty == false { indexed += 1 }
            await updateAction(position + 1, indexed)
        }
    }

    func matches(_ phrase: String, in items: [PhotoItem]) -> Set<String> {
        guard
            UserDefaults.standard.bool(forKey: Self.enabledKey),
            !entries.isEmpty
        else { return [] }

        var ids = Set<String>()
        for item in items {
            if Task.isCancelled { break }
            if
                let entry = entries[item.id],
                entry.version == (item.asset.modificationDate ?? .distantPast),
                entry.text.localizedStandardContains(phrase)
            {
                ids.insert(item.id)
            }
        }
        return ids
    }
}
