import Foundation

nonisolated struct PhotoBattle {

    /*
     MARK: - Properties
     */

    static let draftKey = "photoBattleDraft"

    private struct Draft: Codable {
        let participants: [String]
        let versions: [String: Date]
        let rounds: [Round]
        let extras: Set<String>
    }

    private struct Round: Codable, Equatable {
        let incumbent: String
        let winner: String
        let shouldKeepBoth: Bool
    }

    let identifiers: [String]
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

    /*
     MARK: - Drafts
     */

    func getDraft(versions: [String: Date], extras: Set<String>) -> Data? {
        guard
            hasUndo,
            Set(versions.keys) == Set(identifiers)
        else { return nil }

        let draft = Draft(participants: identifiers, versions: versions, rounds: rounds, extras: extras)
        return try? JSONEncoder().encode(draft)
    }

    static func getParticipants(_ data: Data) -> [String] {
        (try? JSONDecoder().decode(Draft.self, from: data))?.participants ?? []
    }

    // Replay validated choices instead of decoding a game with unchecked indexes.
    static func restore(_ data: Data, versions: [String: Date]) -> (game: Self, extras: Set<String>)? {
        guard
            let draft = try? JSONDecoder().decode(Draft.self, from: data),
            let first = draft.participants.first,
            versions[first] != nil,
            versions == draft.versions,
            Set(versions.keys) == Set(draft.participants),
            !draft.rounds.isEmpty,
            var game = PhotoBattle(identifiers: draft.participants),
            draft.rounds.count <= game.count,
            draft.extras.isSubset(of: draft.participants)
        else { return nil }

        for round in draft.rounds {
            if round.shouldKeepBoth {
                game.keepBoth(round: game.number)
            } else {
                game.choose(round.winner, round: game.number)
            }
        }
        guard
            game.rounds == draft.rounds,
            game.isFinished || draft.extras.isEmpty
        else { return nil }

        return (game, draft.extras)
    }
}
