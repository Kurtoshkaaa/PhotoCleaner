import AppIntents
import Foundation
import UserNotifications

nonisolated struct QuickCleanIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Quick Clean"
    static let supportedModes: IntentModes = .foreground

    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set("quick", forKey: "widgetRoute")
        return .result()
    }
}

nonisolated struct ReviewNewPhotosIntent: AppIntent {
    static let title: LocalizedStringResource = "Review new photos"
    static let supportedModes: IntentModes = .foreground

    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set("new", forKey: "widgetRoute")
        return .result()
    }
}

nonisolated struct ChooseBestIntent: AppIntent {
    static let title: LocalizedStringResource = "Choose the best shot"
    static let supportedModes: IntentModes = .foreground

    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set("battle", forKey: "widgetRoute")
        return .result()
    }
}

nonisolated struct CleanerShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: QuickCleanIntent(),
                    phrases: ["Start Quick Clean in \(.applicationName)"],
                    shortTitle: "Quick Clean", systemImageName: "bolt.fill")
        AppShortcut(intent: ReviewNewPhotosIntent(),
                    phrases: ["Review new photos in \(.applicationName)"],
                    shortTitle: "Only new", systemImageName: "photo.badge.plus")
        AppShortcut(intent: ChooseBestIntent(),
                    phrases: ["Choose the best shot in \(.applicationName)"],
                    shortTitle: "Photo Battles", systemImageName: "rectangle.split.2x1.fill")
    }
}

nonisolated final class CleanerNotifications: NSObject, UNUserNotificationCenterDelegate {

    static let shared = CleanerNotifications()

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard
            response.actionIdentifier == UNNotificationDefaultActionIdentifier
        else { return }

        let route: String
        switch response.notification.request.identifier {
        case NewMediaBatch.identifier: route = "new"
        case WeeklyReview.identifier: route = "week"
        case "photoCleaner.dailyReview": route = "quick"
        case let identifier where identifier.hasPrefix(ReviewReminder.prefix): route = "deferred"
        default: return
        }
        UserDefaults.standard.set(route, forKey: "widgetRoute")
    }
}
