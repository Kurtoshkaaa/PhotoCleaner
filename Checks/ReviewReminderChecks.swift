import Foundation

@main
struct ReviewReminderChecks {

    /*
     MARK: - Checks
     */

    @MainActor
    static func main() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let components = DateComponents(year: 2026, month: 3, day: 7, hour: 12)
        let now = calendar.date(from: components)!
        let nextDay = calendar.date(byAdding: .day, value: 1, to: now)!
        let sameDayEvening = nextDay.addingTimeInterval(3_600)
        let later = calendar.date(byAdding: .day, value: 30, to: now)!
        let moments = ReviewReminder.getMoments(
            [now.addingTimeInterval(-100), now, later, nextDay, sameDayEvening, nextDay],
            now: now, calendar: calendar
        )
        precondition(moments == [sameDayEvening, later])
        precondition(ReviewReminder.getMoments([], now: now, calendar: calendar).isEmpty)
        let many = (1...45).compactMap { calendar.date(byAdding: .day, value: $0, to: now) }
        precondition(ReviewReminder.getMoments(many.reversed(), now: now, calendar: calendar) == Array(many.prefix(30)))
        print("Review reminder ordering, expiry, DST, deduplication and cap passed")
    }
}
