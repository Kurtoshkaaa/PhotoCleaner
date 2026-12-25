import AppIntents
import Foundation
import WidgetKit

struct SwitchWeeklyMetric: AppIntent {

    /*
     MARK: - Properties
     */

    static var title: LocalizedStringResource { "Switch weekly metric" }
    static var isDiscoverable: Bool { false }

    /*
     MARK: - Actions
     */

    func perform() async throws -> some IntentResult {
        if
            let parent = Bundle.main.object(forInfoDictionaryKey: "ParentBundleIdentifier") as? String,
            let defaults = UserDefaults(suiteName: "group.\(parent)")
        {
            defaults.set(!defaults.bool(forKey: "weeklyShowsSize"), forKey: "weeklyShowsSize")
            WidgetCenter.shared.reloadTimelines(ofKind: "week")
        }
        return .result()
    }
}
