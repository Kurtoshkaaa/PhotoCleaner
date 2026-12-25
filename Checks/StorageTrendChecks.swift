import Foundation

@main
struct StorageTrendChecks {

    /*
     MARK: - Checks
     */

    static func main() {
        var ledger = CleanupLedger()
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_770_000_000))
        let end = calendar.date(byAdding: .day, value: 21, to: start)!
        for step in 0...3 {
            let day = calendar.date(byAdding: .day, value: step * 7, to: start)!
            ledger.record(free: Int64(100 - 7 * step), date: day)
        }
        let readings = [
            StorageTrend.Reading(id: start, sizes: ["photos": 40, "videos": 60, "screens": 60]),
            StorageTrend.Reading(id: end, sizes: ["photos": 42, "videos": 70, "screens": 58])
        ]
        let month = StorageTrend(ledger: ledger, readings: readings, period: 30, now: end)
        precondition(month.days.count == 4)
        precondition(month.growth.map(\.key) == ["videos", "photos"])
        precondition((78...80).contains(month.daysRemaining ?? 0))
        let week = StorageTrend(ledger: ledger, readings: readings, period: 7, now: end)
        precondition(week.days.count == 1 && week.daysRemaining == nil && week.growth.isEmpty)
        let empty = StorageTrend(ledger: CleanupLedger(), readings: [], period: 365, now: end)
        precondition(empty.daysRemaining == nil && empty.growth.isEmpty)
        print("Storage history, periods and forecast passed")
    }
}
