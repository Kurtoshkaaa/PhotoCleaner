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
        battle.choose("fourth", round: 3)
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
