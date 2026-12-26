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

    private static var canPublishMemory: Bool {
        !UserDefaults.standard.bool(forKey: AppPrivacy.reviewKey) &&
        !UserDefaults.standard.bool(forKey: AppPrivacy.collectionKey) &&
        UserDefaults.standard.bool(forKey: memoryKey)
    }

    /*
     MARK: - Actions
     */

    static func refreshPrivacy() {
        guard
            let defaults
        else { return }

        let isPrivate = UserDefaults.standard.bool(forKey: AppPrivacy.reviewKey)
        defaults.set(isPrivate, forKey: "privateReview")
        defaults.set(UserDefaults.standard.string(forKey: CleanerTheme.key), forKey: "theme")
        if !canPublishMemory {
            defaults.removeObject(forKey: "memory")
            defaults.removeObject(forKey: "memoryDate")
            defaults.set(false, forKey: memoryKey)
        }
        if isPrivate {
            clear()
        } else {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    static func publish(report: WeeklyReview, progress: ReviewActivity, storage: StorageSnapshot?,
                        challenge: DailyChallenge, newCount: Int) {
        guard
            let defaults,
            !UserDefaults.standard.bool(forKey: AppPrivacy.reviewKey)
        else { return }

        let values: [String: Int64] = ["monthTotal": Int64(challenge.monthTotal),
                                      "monthDone": Int64(challenge.monthReviewed), "newCount": Int64(newCount),
                                      "challengeCount": Int64(challenge.items.count), "weekCount": Int64(report.items.count), "weekBytes": report.volume.bytes,
                                       "streak": Int64(progress.streak), "free": storage?.free ?? 0, "total": storage?.total ?? 0]
        let previous = defaults.object(forKey: "snapshotDate") as? Date ?? .distantPast
        let hasChanged = values.contains { defaults.integer(forKey: $0.key) != $0.value }
        if
            defaults.string(forKey: "challengeTitle") != challenge.title ||
            !Calendar.current.isDateInToday(previous) ||
            hasChanged
        {
            for (key, value) in values { defaults.set(value, forKey: key) }
            defaults.set(challenge.title, forKey: "challengeTitle")
            defaults.set(Date.now, forKey: "snapshotDate")
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    static func clear() {
        for key in ["weekCount", "weekBytes", "streak", "reviewed", "snapshotDate", "free", "total", "monthTotal", "monthDone", "challengeCount", "challengeTitle", "newCount", "memory", "memoryDate"] {
            defaults?.removeObject(forKey: key)
        }
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func publishMemory(_ item: PhotoItem?) async {
        guard
            let defaults
        else { return }

        let enabled = canPublishMemory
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
            enabled == canPublishMemory
        else { return }

        defaults.set(image, forKey: "memory")
        defaults.set(Date.now, forKey: "memoryDate")
        defaults.set(enabled, forKey: memoryKey)
        WidgetCenter.shared.reloadTimelines(ofKind: "memories")
    }
}
