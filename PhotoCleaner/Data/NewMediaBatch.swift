import Foundation
import UserNotifications

nonisolated struct NewMediaBatch {

    /*
     MARK: - Properties
     */

    static let key = "newMediaThreshold"
    static let identifier = "photoCleaner.newMedia"
    private static let keyNotified = "newMediaNotifiedThreshold"
    var items: [PhotoItem] = []
    var photos = 0
    var screenshots = 0
    var videos = 0
    var duplicates = 0
    var volume = MediaVolume([])

    /*
     MARK: - Actions
     */

    @MainActor
    func updateReminder() async {
        let center = UNUserNotificationCenter.current()
        let defaults = UserDefaults.standard
        let threshold = defaults.integer(forKey: Self.key)
        guard
            threshold > 0,
            items.count >= threshold
        else {
            Self.cancelReminder()
            return
        }

        guard
            defaults.integer(forKey: Self.keyNotified) != threshold
        else { return }

        let content = UNMutableNotificationContent()
        content.title = NSString.localizedUserNotificationString(forKey: "Only new", arguments: nil)
        content.body = NSString.localizedUserNotificationString(forKey: "New photos and videos are ready to review.", arguments: nil)
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 3600, repeats: false)
        let request = UNNotificationRequest(identifier: Self.identifier, content: content, trigger: trigger)
        defaults.set(threshold, forKey: Self.keyNotified)
        do {
            try await center.add(request)
            if defaults.integer(forKey: Self.key) == 0 {
                Self.cancelReminder()
            }
        } catch {
            defaults.removeObject(forKey: Self.keyNotified)
        }
    }

    @MainActor
    static func cancelReminder() {
        let defaults = UserDefaults.standard
        guard
            defaults.integer(forKey: Self.keyNotified) > 0
        else { return }

        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.identifier])
        defaults.removeObject(forKey: Self.keyNotified)
    }
}
