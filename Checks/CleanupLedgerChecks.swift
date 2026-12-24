import Foundation

// Run with PhotoCleaner/Data/CleanupLedger.swift outside the application target.
@main
struct CleanupLedgerChecks {

    /*
     MARK: - Checks
     */

    static func main() throws {
        var ledger = CleanupLedger()
        let first = Date(timeIntervalSince1970: 1_770_000_000)
        ledger.record(free: 400, removed: 40, count: 1, date: first)
        ledger.startGoal(100)
        ledger.record(free: 500, date: first)
        precondition(ledger.completed == 0 && ledger.days.count == 1)
        ledger.record(free: 500, removed: 70, count: 2, date: first)
        precondition(!ledger.isComplete && ledger.days[0].count == 3)
        ledger.record(free: nil, removed: 35, count: 1, date: first.addingTimeInterval(90_000))
        precondition(ledger.isComplete && ledger.days.count == 2)
        let encoded = try JSONEncoder().encode(ledger)
        var restored = try JSONDecoder().decode(CleanupLedger.self, from: encoded)
        precondition(restored.isComplete && restored.total == 145 && restored.completed == 105)
        restored.startGoal(0)
        precondition(!restored.hasGoal && restored.completed == 0 && restored.total == 145)
        print("Cleanup ledger checks passed")
    }
}
