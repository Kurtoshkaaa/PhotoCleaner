import Foundation

nonisolated struct PhotoBattle {

    /*
     MARK: - Properties
     */

    private struct Round {
        let incumbent: String
        let winner: String
        let shouldKeepBoth: Bool
    }

    private let identifiers: [String]
    private var rounds: [Round] = []

    var hasUndo: Bool { !rounds.isEmpty }
    var isFinished: Bool { rounds.count == identifiers.count - 1 }
    var number: Int { rounds.count + 1 }
    var count: Int { identifiers.count - 1 }
    var winner: String { rounds.last?.winner ?? identifiers[0] }
    var pair: [String] { isFinished ? [] : [winner, identifiers[number]] }

    var finalists: Set<String> {
        var saved = Set([winner])
        for round in rounds where round.shouldKeepBoth {
            saved.insert(round.incumbent)
            saved.insert(round.winner)
        }
        return saved
    }

    /*
     MARK: - Init
     */

    init?(identifiers: [String]) {
        guard
            identifiers.count >= 2,
            Set(identifiers).count == identifiers.count
        else { return nil }

        self.identifiers = identifiers
    }

    /*
     MARK: - Actions
     */

    mutating func choose(_ identifier: String, round: Int) {
        guard
            number == round,
            pair.contains(identifier)
        else { return }

        rounds.append(Round(incumbent: winner, winner: identifier, shouldKeepBoth: false))
    }

    // Both photos stay in the final selection, even if the new champion later loses.
    mutating func keepBoth(round: Int) {
        guard
            !isFinished,
            number == round
        else { return }

        rounds.append(Round(incumbent: winner, winner: identifiers[number], shouldKeepBoth: true))
    }

    mutating func undo() {
        _ = rounds.popLast()
    }
}
