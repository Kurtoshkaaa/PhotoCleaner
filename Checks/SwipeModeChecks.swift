import Foundation

// Compile with SwipeMode.swift outside the application target.
@main
struct SwipeModeChecks {

    /*
     MARK: - Checks
     */

    static func main() {
        let calendar = Calendar(identifier: .gregorian)
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 12))!
        let month = calendar.dateInterval(of: .month, for: date)!
        let older = calendar.date(byAdding: .year, value: -1, to: date)!
        let items: [SwipeMode.Candidate] = [
            .init(id: "today", date: date, bytes: nil, isVideo: false, isScreenshot: true),
            .init(id: "clip", date: date, bytes: 40, isVideo: true, isScreenshot: false),
            .init(id: "older", date: older, bytes: 12, isVideo: false, isScreenshot: true),
            .init(id: "start", date: month.start, bytes: 2, isVideo: false, isScreenshot: false),
            .init(id: "next", date: month.end, bytes: 25, isVideo: false, isScreenshot: false),
            .init(id: "unknown", date: nil, bytes: nil, isVideo: true, isScreenshot: false)
        ]
        func identifiers(_ mode: SwipeMode) -> [String] {
            mode.getItems(items, now: date, calendar: calendar).map(\.id)
        }

        precondition(identifiers(.timed) == ["today", "older", "start", "next"])
        precondition(identifiers(.random).sorted() == identifiers(.timed).sorted())
        precondition(identifiers(.month) == ["today", "start"])
        precondition(identifiers(.timeMachine) == ["older"])
        precondition(identifiers(.spaceSaver) == ["clip", "next", "older", "start"])
        precondition(identifiers(.screenshots) == ["older", "today"])
        precondition(identifiers(.videos) == ["clip", "unknown"])
        precondition(SwipeMode.allCases.allSatisfy { $0.getItems([]).isEmpty })
        print("Passed seven swipe modes, month boundaries, old screenshots, unknown sizes and empty sessions")
    }
}
