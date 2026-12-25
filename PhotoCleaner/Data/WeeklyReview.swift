import Photos
import UserNotifications

nonisolated struct WeeklyReview {

    /*
     MARK: - Properties
     */

    static let key = "weeklyReviewEnabled"
    static let identifier = "photoCleaner.weeklyReview"
    var photos = 0
    var videos = 0
    var screenshots = 0
    var copies = 0
    var items: [PhotoItem] = []
    var volume = MediaVolume([])

    /*
     MARK: - Helpers
     */

    @concurrent
    static func prepare(catalog: MediaCatalog, session: SwipeSession, shouldProtect: Bool) async -> Self {
        var report = Self()
        let copies = Set(catalog.groups[.duplicates, default: []].flatMap { $0.items.dropFirst().map(\.id) })
        for identifier in catalog.idsRecent {
            if Task.isCancelled { return Self() }
            guard
                let item = catalog.byID[identifier]
            else { continue }

            if item.isVideo { report.videos += 1 } else { report.photos += 1 }
            if item.isScreenshot { report.screenshots += 1 }
            if copies.contains(item.id) { report.copies += 1 }
            if
                !session.isReviewed(item.id),
                !catalog.idsProtected.contains(item.id),
                session.later[item.id] == nil,
                !shouldProtect || !item.isFavorite
            {
                report.items.append(item)
            }
        }
        report.items.sort { ($0.bytes ?? 0) > ($1.bytes ?? 0) }
        report.volume = MediaVolume(report.items)
        return report
    }

    func updateReminder() async {
        let center = UNUserNotificationCenter.current()
        let defaults = UserDefaults.standard
        guard
            defaults.bool(forKey: Self.key),
            !items.isEmpty
        else {
            center.removePendingNotificationRequests(withIdentifiers: [Self.identifier])
            return
        }

        let calendar = Calendar.current
        let now = Date.now
        guard
            let start = calendar.dateInterval(of: .weekOfYear, for: now)?.start,
            let day = calendar.date(byAdding: .day, value: 6, to: start),
            let evening = calendar.date(bySettingHour: 18, minute: 0, second: 0, of: day),
            evening > now
        else { return }

        let content = UNMutableNotificationContent()
        content.title = NSString.localizedUserNotificationString(forKey: "Your weekly cleanup", arguments: nil)
        content.body = NSString.localizedUserNotificationString(forKey: "New files are ready for review. See your weekly report.", arguments: nil)
        let date = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: evening)
        let trigger = UNCalendarNotificationTrigger(dateMatching: date, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: Self.identifier, content: content, trigger: trigger))
    }
}
