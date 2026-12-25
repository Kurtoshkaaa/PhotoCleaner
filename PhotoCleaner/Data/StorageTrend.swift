import Foundation

nonisolated struct StorageTrend {

    /*
     MARK: - Properties
     */

    struct Reading: Codable, Identifiable, Equatable {
        let id: Date
        let sizes: [String: Int64]
    }

    let days: [CleanupLedger.Day]
    let growth: [(key: String, bytes: Int64)]
    let daysRemaining: Int?

    /*
     MARK: - Init
     */

    init(ledger: CleanupLedger, readings: [Reading], period: Int, now: Date = .now) {
        let calendar = Calendar.current
        let start = calendar.date(byAdding: .day, value: 1 - period, to: calendar.startOfDay(for: now)) ?? now
        days = ledger.days.filter { $0.id >= start && $0.id <= now && $0.free != nil }
        daysRemaining = Self.forecast(days)

        let samples = readings.filter { $0.id >= start && $0.id <= now }
        guard
            let first = samples.first,
            let last = samples.last,
            first.id < last.id
        else {
            growth = []
            return
        }

        var changes: [(key: String, bytes: Int64)] = []
        for (key, bytes) in last.sizes {
            if
                let initial = first.sizes[key],
                bytes > initial
            {
                changes.append((key, bytes - initial))
            }
        }
        growth = changes.sorted { $0.bytes > $1.bytes }
    }

    /*
     MARK: - Helpers
     */

    private static func forecast(_ days: [CleanupLedger.Day]) -> Int? {
        guard
            days.count >= 4,
            let first = days.first,
            let last = days.last,
            let free = last.free,
            let span = Calendar.current.dateComponents([.day], from: first.id, to: last.id).day,
            span >= 14
        else { return nil }

        // Ignore isolated jumps in the device's free space by using the median pairwise rate.
        let samples = days.suffix(30)
        var rates: [Double] = []
        for day in samples {
            guard
                let remaining = day.free
            else { continue }

            for previous in samples where previous.id < day.id {
                guard
                    let value = previous.free
                else { continue }

                rates.append(Double(value - remaining) * 86_400 / day.id.timeIntervalSince(previous.id))
            }
        }
        guard
            !rates.isEmpty
        else { return nil }

        rates.sort()
        let daily = rates[rates.count / 2]
        guard
            daily > 0,
            Double(free) / daily <= 365
        else { return nil }

        return max(1, Int(ceil(Double(free) / daily)))
    }
}
