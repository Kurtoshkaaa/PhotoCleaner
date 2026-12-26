import Foundation
import UserNotifications

@MainActor
enum ReviewReminder {

    /*
     MARK: - Properties
     */

    nonisolated static let prefix = "photoCleaner.revisit."
    static let key = "remindDeferred"
    private static var task: Task<Void, Never>?

    /*
     MARK: - Actions
     */

    static func enable() async -> Bool {
        let allowed = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        return allowed == true
    }

    static func sync(_ dates: [String: Date]) {
        task?.cancel()
        let isEnabled = UserDefaults.standard.bool(forKey: key)
        task = Task {
            let center = UNUserNotificationCenter.current()
            let pending = await center.pendingNotificationRequests()
            guard
                !Task.isCancelled
            else { return }

            let requests = pending.filter { $0.identifier.hasPrefix(prefix) }
            let moments = isEnabled ? getMoments(Array(dates.values)) : []
            let identifiers = Set(moments.map { prefix + String(Int($0.timeIntervalSince1970)) })
            let existing = Set(requests.map(\.identifier))
            center.removePendingNotificationRequests(withIdentifiers: Array(existing.subtracting(identifiers)))
            for date in moments {
                if Task.isCancelled { return }
                let identifier = prefix + String(Int(date.timeIntervalSince1970))
                if existing.contains(identifier) { continue }
                let content = UNMutableNotificationContent()
                content.title = NSString.localizedUserNotificationString(forKey: "Review later", arguments: nil)
                content.body = NSString.localizedUserNotificationString(forKey: "Your saved items are ready to review. Nothing has been deleted.", arguments: nil)
                content.sound = .default
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
                try? await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
            }
        }
    }

    // One reminder per day, after the last item becomes due.
    static func getMoments(_ dates: [Date], now: Date = .now, calendar: Calendar = .current) -> [Date] {
        var latest = [Date: Date]()
        for date in dates where date > now {
            let day = calendar.startOfDay(for: date)
            latest[day] = max(date, latest[day] ?? date)
        }
        return Array(latest.values.sorted().prefix(30))
    }
}
