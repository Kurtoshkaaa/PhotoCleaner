import Foundation

@main
struct PhotoBattleChecks {

    /*
     MARK: - Actions
     */

    static func main() {
        precondition(PhotoBattle(identifiers: []) == nil)
        precondition(PhotoBattle(identifiers: ["only"]) == nil)
        precondition(PhotoBattle(identifiers: ["copy", "copy"]) == nil)
        guard
            var battle = PhotoBattle(identifiers: ["first", "second", "third", "fourth"])
        else { preconditionFailure() }

        battle.undo()
        battle.choose("third", round: 1)
        precondition(battle.pair == ["first", "second"] && !battle.hasUndo)
        battle.choose("second", round: 1)
        battle.choose("second", round: 1)
        precondition(battle.pair == ["second", "third"] && battle.number == 2)
        battle.keepBoth(round: 2)
        precondition(battle.pair == ["third", "fourth"])
        let versions = Dictionary(uniqueKeysWithValues: battle.identifiers.map { ($0, Date(timeIntervalSinceReferenceDate: 815_293_661.3)) })
        guard
            let draft = battle.getDraft(versions: versions, extras: []),
            let restored = PhotoBattle.restore(draft, versions: versions)
        else { preconditionFailure() }

        precondition(restored.game.pair == battle.pair && restored.game.finalists == battle.finalists)
        precondition(PhotoBattle.getParticipants(draft) == battle.identifiers)
        var changed = versions
        changed["third"] = .now
        precondition(PhotoBattle.restore(draft, versions: changed) == nil)
        changed.removeValue(forKey: "third")
        precondition(PhotoBattle.restore(draft, versions: changed) == nil)
        precondition(PhotoBattle.restore(Data([0, 2, 3]), versions: versions) == nil)
        battle.choose("fourth", round: 3)
        guard
            let finals = battle.getDraft(versions: versions, extras: ["first"]),
            let result = PhotoBattle.restore(finals, versions: versions)
        else { preconditionFailure() }

        precondition(result.game.isFinished && result.extras == ["first"])
        precondition(result.game.finalists == battle.finalists)
        precondition(battle.isFinished && battle.pair.isEmpty)
        precondition(battle.finalists == ["second", "third", "fourth"])
        battle.undo()
        battle.undo()
        precondition(battle.pair == ["second", "third"] && battle.finalists == ["second"])
        battle.choose("second", round: 2)
        battle.choose("second", round: 3)
        battle.keepBoth(round: 4)
        precondition(battle.isFinished && battle.finalists == ["second"])
        print("Photo Battles checks passed")
    }
}
