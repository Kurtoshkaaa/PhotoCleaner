import SwiftUI

enum SettingsDestination: String, Identifiable {

    /*
     MARK: - Properties
     */

    case appearance = "Appearance"
    case gestures = "Swipes & gestures"
    case home = "Customize Home"
    case icon = "App icon"
    case protection = "Protection"
    case rules = "Smart rules"
    case progress = "Goals & reminders"
    case habits = "Cleanup habits"
    case library = "Library & storage"
    case privacy = "Privacy & access"
    case statistics = "Local usage stats"
    case tour = "Feature tour"
    case support = "Support"
    case share = "Share the app"
    case terms = "Terms of Use"
    case policy = "Privacy Policy"

    static var personalization: [Self] {
        [.appearance, .gestures, .home] + (UIApplication.shared.supportsAlternateIcons ? [.icon] : [])
    }
    static let cleanup: [Self] = [.protection, .rules, .progress, .habits, .library]
    static let privacyOptions: [Self] = [.privacy, .statistics]
    static let about: [Self] = [.tour, .support, .share, .terms, .policy]

    var id: String { rawValue }
    var title: LocalizedStringKey { LocalizedStringKey(rawValue) }

    var icon: (symbol: String, tint: Color) {
        switch self {
        case .appearance: ("paintpalette.fill", .purple)
        case .gestures: ("hand.draw.fill", .indigo)
        case .home: ("house.fill", .pink)
        case .icon: ("app.badge.fill", .blue)
        case .protection: ("checkmark.shield.fill", .teal)
        case .rules: ("wand.and.stars", .indigo)
        case .progress: ("bell.fill", .orange)
        case .habits: ("sparkles", .mint)
        case .library: ("internaldrive.fill", .blue)
        case .privacy: ("lock.fill", .green)
        case .statistics: ("chart.bar.fill", .teal)
        case .tour: ("play.rectangle.fill", .purple)
        case .support: ("envelope.fill", .teal)
        case .share: ("square.and.arrow.up", .blue)
        case .terms: ("doc.text.fill", .indigo)
        case .policy: ("hand.raised.fill", .purple)
        }
    }

    private var keywords: [String] {
        switch self {
        case .appearance:
            ["Theme", "Liquid Glass", "Glass intensity", "Light theme", "Dark", "System"] + CleanerTheme.allCases.map(\.rawValue)
        case .gestures:
            ["Swiping", "Swipe up", "Swipe down", "Haptics", "Reverse swipes", "Decision filmstrip", "Quick Clean", "Controls"]
        case .home: ["Your goal", "Quick actions", "Home"]
        case .protection: ["Favorites", "Protect favorites", "Albums", "Live Photos", "Last 7 days", "RAW"]
        case .rules: ["Create rule", "Edit rule"]
        case .progress: ["Daily reminder", "Daily progress", "Daily goal", "Notifications"]
        case .habits: ["Learn from my choices"]
        case .library: ["Scan iCloud originals", "Confirm deletion", "Analysis cache", "Resources", "Pause scans to save battery"]
        case .privacy:
            ["Privacy", "App lock", "Hide in app switcher", "Private review", "Lock protected photos", "Search inside photos",
             "Photos in the Memories widget", "Photo access", "Face ID", "Touch ID"]
        case .statistics: ["Usage summary"]
        case .tour: ["Onboarding"]
        case .support: ["Contact support"]
        default: []
        }
    }

    /*
     MARK: - Helpers
     */

    static func getMatch(_ keys: [String], query: String) -> String? {
        guard
            !query.isEmpty
        else { return nil }

        for key in keys {
            let title = String(localized: String.LocalizationValue(key))
            if title.localizedStandardContains(query) || key.localizedStandardContains(query) {
                return title
            }
        }
        return nil
    }

    func matches(_ query: String) -> Bool {
        query.isEmpty || Self.getMatch([rawValue] + keywords, query: query) != nil
    }

    func getDetail(_ query: String) -> String? {
        guard
            !query.isEmpty,
            Self.getMatch([rawValue], query: query) == nil
        else { return nil }

        return Self.getMatch(keywords, query: query)
    }
}
