import Foundation

nonisolated enum SwipeMode: String, CaseIterable, Identifiable {

    /*
     MARK: - Properties
     */

    case timed = "60 Seconds"
    case random = "Random"
    case month = "This Month"
    case timeMachine = "Time Machine"
    case spaceSaver = "Space Saver"
    case screenshots = "Screenshot Detox"
    case videos = "Video Cleanup"

    struct Candidate {
        let id: String
        let date: Date?
        let bytes: Int64?
        let isVideo: Bool
        let isScreenshot: Bool
    }

    var id: String { rawValue }
    var title: String { String(localized: String.LocalizationValue(rawValue)) }

    /*
     MARK: - Helpers
     */

    func getItems(_ candidates: [Candidate], now: Date = .now, calendar: Calendar = .current) -> [Candidate] {
        switch self {
        case .timed:
            return candidates.filter { !$0.isVideo }
        case .random:
            return candidates.filter { !$0.isVideo }.shuffled()
        case .month:
            let month = calendar.dateInterval(of: .month, for: now)
            return candidates.filter { candidate in
                guard
                    !candidate.isVideo,
                    let date = candidate.date,
                    let month
                else { return false }

                return date >= month.start && date < month.end
            }
        case .timeMachine:
            let year = calendar.dateInterval(of: .year, for: now)?.start ?? now
            return candidates
                .filter { !$0.isVideo && ($0.date ?? now) < year }
                .sorted { ($0.date ?? .distantFuture) < ($1.date ?? .distantFuture) }
        case .spaceSaver:
            return candidates
                .filter { ($0.bytes ?? 0) > 0 }
                .sorted { ($0.bytes ?? 0) > ($1.bytes ?? 0) }
        case .screenshots:
            return candidates
                .filter { $0.isScreenshot && !$0.isVideo }
                .sorted { ($0.date ?? .distantFuture) < ($1.date ?? .distantFuture) }
        case .videos:
            return candidates
                .filter(\.isVideo)
                .sorted { ($0.bytes ?? 0) > ($1.bytes ?? 0) }
        }
    }
}
