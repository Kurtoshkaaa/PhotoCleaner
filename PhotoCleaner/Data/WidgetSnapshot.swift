import Foundation
import Photos
import UIKit
import WidgetKit

enum WidgetSnapshot {

    /*
     MARK: - Properties
     */

    static let memoryKey = "isMemoryWidgetEnabled"
    private static var defaults: UserDefaults? {
        guard
            let bundle = Bundle.main.bundleIdentifier
        else { return nil }

        return UserDefaults(suiteName: "group.\(bundle)")
    }

    /*
     MARK: - Actions
     */

    static func publish(report: WeeklyReview, progress: ReviewActivity, storage: StorageSnapshot?) {
        guard
            let defaults
        else { return }

        let values: [String: Int64] = ["weekCount": Int64(report.items.count), "weekBytes": report.volume.bytes,
                                       "streak": Int64(progress.streak), "free": storage?.free ?? 0, "total": storage?.total ?? 0]
        let previous = defaults.object(forKey: "snapshotDate") as? Date ?? .distantPast
        if !Calendar.current.isDateInToday(previous) || values.contains(where: { defaults.integer(forKey: $0.key) != $0.value }) {
            for (key, value) in values { defaults.set(value, forKey: key) }
            defaults.set(Date.now, forKey: "snapshotDate")
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    static func clear() {
        for key in ["weekCount", "weekBytes", "streak", "reviewed", "snapshotDate", "memory", "memoryDate"] {
            defaults?.removeObject(forKey: key)
        }
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func publishMemory(_ item: PhotoItem?) async {
        guard
            let defaults
        else { return }

        let enabled = UserDefaults.standard.bool(forKey: memoryKey)
        var image: Data?
        if
            enabled,
            let item
        {
            image = await MediaImageRequest<Data>().load { finish in
                let options = PHImageRequestOptions()
                options.deliveryMode = .highQualityFormat
                options.isNetworkAccessAllowed = false
                return PHImageManager.default().requestImage(for: item.asset, targetSize: CGSize(width: 480, height: 480),
                    contentMode: .aspectFill, options: options) { source, _ in
                    finish(source?.jpegData(compressionQuality: 0.78))
                }
            }
        }
        guard
            !Task.isCancelled,
            enabled == UserDefaults.standard.bool(forKey: memoryKey)
        else { return }

        defaults.set(image, forKey: "memory")
        defaults.set(Date.now, forKey: "memoryDate")
        defaults.set(enabled, forKey: memoryKey)
        WidgetCenter.shared.reloadTimelines(ofKind: "memories")
    }
}
