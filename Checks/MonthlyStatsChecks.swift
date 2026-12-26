import Foundation

@main
struct MonthlyStatsChecks {

    /*
     MARK: - Checks
     */

    static func main() {
        let calendar = Calendar.current
        guard
            let first = calendar.date(from: DateComponents(year: 2024, month: 2, day: 1)),
            let interval = calendar.dateInterval(of: .month, for: first),
            let last = calendar.date(byAdding: .day, value: -1, to: interval.end)
        else { preconditionFailure() }

        var progress = ReviewActivity()
        var ledger = CleanupLedger()
        let empty = MonthlyStats(interval: interval, progress: progress, ledger: ledger, readings: [])
        precondition(empty.peak == nil && empty.largest == nil && empty.savings == 0)

        progress.record(["A"], now: first)
        progress.record(["B", "C"], now: last)
        progress.record(["A", "B", "C"], now: interval.end)
        ledger.record(free: nil, removed: 18, count: 1, date: first)
        ledger.record(free: nil, removed: 2, count: 2, date: last)
        ledger.record(free: nil, removed: 40, count: 4, date: interval.end)
        let readings = [
            StorageTrend.Reading(id: first, sizes: ["photos": 8, "videos": 5]),
            StorageTrend.Reading(id: last, sizes: ["photos": 4, "videos": 5]),
            StorageTrend.Reading(id: interval.end, sizes: ["photos": 80])
        ]
        let summary = MonthlyStats(interval: interval, progress: progress, ledger: ledger, readings: readings)
        precondition(summary.reviewed == 3 && summary.peak?.day == last && summary.peak?.count == 2)
        precondition(summary.removed == 3 && summary.savings == 20)
        precondition(summary.largest?.key == "videos" && summary.largest?.bytes == 5)
        print("Monthly stats checks passed")
    }
}
