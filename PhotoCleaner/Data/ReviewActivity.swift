import Foundation

nonisolated struct ReviewActivity: Codable {

    /*
     MARK: - Properties
     */

    private var counts: [String: Int] = [:]
    private var dateCurrent = ""
    private var reviewedToday = Set<String>()

    var total: Int { counts.values.reduce(0, +) }
    var today: Int { count(on: .now) }

    var streak: Int {
        let calendar = Calendar.current
        var day = calendar.startOfDay(for: Date())
        var countDays = 0
        if today == 0 {
            day = calendar.date(byAdding: .day, value: -1, to: day) ?? day
        }
        while
            count(on: day) > 0,
            let previous = calendar.date(byAdding: .day, value: -1, to: day)
        {
            countDays += 1
            day = previous
        }
        return countDays
    }

    /*
     MARK: - Actions
     */

    mutating func record(_ identifiers: Set<String>, now: Date = .now) {
        let key = Self.makeKey(now)
        if dateCurrent != key {
            dateCurrent = key
            reviewedToday.removeAll()
        }
        reviewedToday.formUnion(identifiers)
        counts[key] = reviewedToday.count
    }

    mutating func undo(_ identifier: String) {
        guard
            dateCurrent == Self.makeKey(.now)
        else { return }

        reviewedToday.remove(identifier)
        counts[dateCurrent] = reviewedToday.count
    }

    /*
     MARK: - Helpers
     */

    func count(on date: Date) -> Int {
        counts[Self.makeKey(date)] ?? 0
    }

    private static func makeKey(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return "\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
    }
}
