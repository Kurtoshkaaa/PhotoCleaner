import Foundation

nonisolated struct MonthlyStats {

    /*
     MARK: - Properties
     */

    let reviewed: Int
    let peak: (day: Date, count: Int)?
    let removed: Int
    let savings: Int64
    let largest: (key: String, bytes: Int64)?

    /*
     MARK: - Init
     */

    init(interval: DateInterval, progress: ReviewActivity, ledger: CleanupLedger, readings: [StorageTrend.Reading]) {
        let calendar = Calendar.current
        var day = interval.start
        var total = 0
        var peakDay: (day: Date, count: Int)?
        while day < interval.end {
            let count = progress.count(on: day)
            total += count
            if count > (peakDay?.count ?? 0) { peakDay = (day, count) }

            guard
                let next = calendar.date(byAdding: .day, value: 1, to: day),
                next > day
            else { break }

            day = next
        }
        reviewed = total
        peak = peakDay

        // DateInterval.contains includes midnight at the start of the next month.
        let dates = interval.start..<interval.end
        let days = ledger.days.filter { dates.contains($0.id) }
        removed = days.reduce(0) { $0 + $1.count }
        savings = days.reduce(0) { $0 + $1.removed }

        let reading = readings.last { dates.contains($0.id) }
        let sizes = reading?.sizes.filter { $0.value > 0 }
        if let entry = sizes?.max(by: { $0.value == $1.value ? $0.key > $1.key : $0.value < $1.value }) {
            largest = (entry.key, entry.value)
        } else {
            largest = nil
        }
    }
}
