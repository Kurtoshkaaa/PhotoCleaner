import Foundation

// Run with PhotoCleaner/Data/SmartCleanSelection.swift outside the application target.
@main
struct SmartCleanChecks {

    /*
     MARK: - Checks
     */

    static func main() {
        var plan = SmartCleanSelection(
            keeping: ["kept"], marked: ["trash"], favorites: ["fav", "fav2"], protectFavorites: true
        )
        precondition(plan.extraCopies(in: ["a", "b", "c"]) == ["b", "c"])
        precondition(plan.extraCopies(in: ["trash", "only"]) == [])
        precondition(plan.extraCopies(in: ["other", "kept"]) == ["other"])
        precondition(plan.extraCopies(in: ["pair", "fav", "fav2"]) == ["pair"])
        precondition(plan.collect(["fav", "trash", "kept", "only", "a", "b", "c", "new", "new"]) == ["new"])
        precondition(plan.collect(["new", "other", "pair"]).isEmpty)

        var overlaps = SmartCleanSelection(keeping: [], marked: [], favorites: [], protectFavorites: true)
        precondition(overlaps.extraCopies(in: ["first", "duplicate"]) == ["duplicate"])
        precondition(overlaps.extraCopies(in: ["best", "first", "similar"]) == ["similar"])
        precondition(overlaps.collect(["similar", "first", "best", "duplicate"]).isEmpty)
        var optOut = SmartCleanSelection(keeping: [], marked: [], favorites: ["star"], protectFavorites: false)
        precondition(optOut.extraCopies(in: ["extra", "star"]) == ["extra"])
        print("10 smart clean checks passed")
    }
}
