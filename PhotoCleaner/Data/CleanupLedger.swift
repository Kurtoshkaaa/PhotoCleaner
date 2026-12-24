import Foundation

nonisolated struct CleanupLedger: Codable {

    /*
     MARK: - Properties
     */

    struct Day: Codable, Identifiable {
        let id: Date
        var free: Int64?
        var removed: Int64 = 0
        var count = 0
    }

    static let key = "cleanupLedger"
    private(set) var days: [Day] = []
    private(set) var target: Int64 = 0
    private(set) var completed: Int64 = 0
    private(set) var total: Int64 = 0

    var hasGoal: Bool { target > 0 }
    var isComplete: Bool { hasGoal && completed >= target }

    /*
     MARK: - Actions
     */

    mutating func startGoal(_ bytes: Int64) {
        target = max(0, bytes)
        completed = 0
    }

    mutating func record(free: Int64?, removed: Int64 = 0, count: Int = 0, date: Date = .now) {
        let day = Calendar.current.startOfDay(for: date)
        if days.last?.id != day {
            days.append(Day(id: day))
            if days.count > 366 { days.removeFirst() }
        }
        let index = days.count - 1
        if let free { days[index].free = free }
        days[index].removed += removed
        days[index].count += count
        total += removed
        if hasGoal { completed += removed }
    }

    static func load() -> Self {
        guard
            let data = UserDefaults.standard.data(forKey: key),
            let ledger = try? JSONDecoder().decode(Self.self, from: data)
        else { return Self() }

        return ledger
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
}
