import Foundation

nonisolated struct ReviewActivity: Codable {

    /*
     MARK: - Properties
     */

    private var counts: [String: Int] = [:]
    private var dateCurrent = ""
    private var reviewedToday = Set<String>()

    var bestDay: Int { counts.values.max() ?? 0 }
    var level: Int { 1 + total / 100 }
    var total: Int { counts.values.reduce(0, +) }
    var today: Int { count(on: .now) }
    var todayKey: String { Self.makeKey(.now) }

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

    // The same item can be reviewed more than once today after starting over.
    // An undo may also occur after midnight, when reviewedToday has rolled over.
    func getNewDay(for identifier: String, now: Date = .now) -> String? {
        let key = Self.makeKey(now)
        return key == dateCurrent && reviewedToday.contains(identifier) ? nil : key
    }

    func getNewReviews(_ ids: Set<String>, now: Date = .now) -> (day: String, ids: Set<String>) {
        let key = Self.makeKey(now)
        return (key, key == dateCurrent ? ids.subtracting(reviewedToday) : ids)
    }

    mutating func undo(_ ids: Set<String>, day: String?) {
        guard
            let day,
            !ids.isEmpty
        else { return }

        if dateCurrent == day {
            reviewedToday.subtract(ids)
            counts[day] = reviewedToday.count
        } else {
            counts[day] = max(0, counts[day, default: 0] - ids.count)
        }
    }

    /*
     MARK: - Helpers
     */

    func reviewed(in interval: DateInterval) -> Int {
        var date = interval.start
        var total = 0
        while date < interval.end {
            total += count(on: date)
            guard
                let next = Calendar.current.date(byAdding: .day, value: 1, to: date),
                next > date
            else { break }

            date = next
        }
        return total
    }

    func count(on date: Date) -> Int {
        counts[Self.makeKey(date)] ?? 0
    }

    private static func makeKey(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return "\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
    }
}
