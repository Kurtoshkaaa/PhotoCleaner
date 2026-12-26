import Foundation

// Run with SwipeSession.swift and ReviewActivity.swift outside the application target.
@main
struct SwipeSessionChecks {

    /*
     MARK: - Checks
     */

    private static func checkLaterAndProtection() throws {
        var session = SwipeSession()
        let all = ["first", "later", "locked", "last"]
        session.updatePhotos(all, all: Set(all), protected: ["locked"])
        session.start(.init(title: "Quick Clean", ids: session.nextQuick, isQuick: true))
        let due = Date(timeIntervalSince1970: 1_800_000_000)
        session.postpone("later", until: due)
        session.postpone("locked", until: due)
        session.review(["locked"], decision: .trash)
        precondition(session.later == ["later": due])
        precondition(session.idsVisible == ["first", "last"] && session.idsMarked.isEmpty)
        let data = try JSONEncoder().encode(session)
        var restored = try JSONDecoder().decode(SwipeSession.self, from: data)
        restored.updatePhotos(all, all: Set(all), protected: ["locked"])
        restored.start(nil)
        precondition(restored.later == ["later": due] && !restored.ids.contains("later"))
        restored.returnLater(["later"])
        precondition(restored.ids.contains("later") && restored.later.isEmpty)
        restored.swipe("first", decision: .trash)
        restored.undo()
        restored.postpone("first", until: due)
        precondition(restored.idsVisible == ["later", "last"])
        precondition(restored.later == ["first": due] && restored.canUndo)
        restored.undo()
        precondition(restored.idsVisible.first == "first")
        restored.postpone("later", until: due)
        restored.review(["later"], decision: .keep)
        precondition(restored.later.isEmpty && restored.idsKept.contains("later"))
        restored.review(["last"], decision: .trash)
        restored.updatePhotos(all, all: Set(all), protected: ["last"])
        precondition(restored.idsMarked.isEmpty)
    }

    static func main() throws {
        try checkLaterAndProtection()
        try checkMixedUndo()
        try checkSeriesAndAlbums()
        try checkDeferredSelection()
        let photos = (1...26).map { "photo-\($0)" }
        let all = Set(photos + ["video"])
        let first = photos[0]
        let second = photos[1]
        let third = photos[2]
        var session = SwipeSession()
        session.updatePhotos(photos, all: all, protected: [first])
        precondition(session.nextQuick == Array(photos[1...20]))
        session.start(.init(title: "Quick Clean", ids: session.nextQuick, isQuick: true))
        precondition(session.idsVisible == Array(photos[1...3]))
        precondition(session.getRecentDecisions(limit: 5).isEmpty)
        session.skip(second)
        precondition(session.idsVisible.first == third && session.countReviewed == 0)
        session.swipe(third, decision: .trash)
        precondition(session.countMarked == 1 && session.progress.today == 1)
        precondition(session.getRecentDecisions(limit: 5) == [third])
        precondition(session.getRecentDecisions(limit: 5, onlyKept: true).isEmpty)
        session.undo()
        precondition(session.idsVisible.first == third && session.progress.today == 0)
        precondition(session.getRecentDecisions(limit: 5).isEmpty)
        session.review([third], decision: .keep)
        session.updatePhotos(photos, all: all, protected: [first, third])
        precondition(session.ids.count == 20 && session.countKept == 1)
        session.review([first, third, "unknown", "video"], decision: .trash)
        precondition(session.idsMarked == ["video"] && session.countMarked == 0)
        session.swipe(photos[3], decision: .trash)
        let saved = try JSONEncoder().encode(session)
        session = try JSONDecoder().decode(SwipeSession.self, from: saved)
        session.updatePhotos(photos, all: all, protected: [first, third])
        precondition(session.isQuick && session.countReviewed == 2 && session.ids.last == second)
        precondition(session.idsVisible.first == photos[4])
        session.undo()
        precondition(session.idsVisible.first == photos[3])
        session.start(.init(title: "Videos", ids: ["video"], isQuick: false))
        precondition(session.countMarked == 1 && session.nextQuick.last == second)
        precondition(session.getRecentDecisions(limit: 10) == ["video"])
        session.start(.init(title: "Quick Clean", ids: session.nextQuick, isQuick: true))
        while let id = session.idsVisible.first {
            session.swipe(id, decision: .keep)
        }
        precondition(session.countReviewed == 20 && session.countKept == 20)
        precondition(session.getRecentDecisions(limit: 3).last == second)
        precondition(session.getRecentDecisions(limit: 50).count == 20)
        precondition(session.getRecentDecisions(limit: 3, onlyKept: true).last == second)
        precondition(session.nextQuick == Array(photos.suffix(5)))
        precondition(session.progress.today == 21)
        session.startOver()
        precondition(!session.ids.contains(third) && session.idsMarked == ["video"])
        session.review([second], decision: .trash)
        session.updatePhotos(photos, all: Set(photos), protected: [second])
        precondition(session.idsMarked.isEmpty && session.countMarked == 0)

        let legacy = Data(#"{"idsKept":["photo-2"],"idsMarked":["photo-1"],"history":["photo-1","photo-2"]}"#.utf8)
        var restored = try JSONDecoder().decode(SwipeSession.self, from: legacy)
        restored.updatePhotos(photos, all: all, protected: [first])
        precondition(restored.idsMarked.isEmpty && restored.countKept == 1)
        precondition(restored.idsHistory == [second] && restored.undoDecision == .keep)
        restored.undo()
        precondition(restored.idsVisible.first == second && !restored.canUndo && restored.idsHistory.isEmpty)

        try checkDecisionHistory(photos)
        try checkDuplicateProtection()
        try checkTimedSession(photos)
        checkSwipePreferences(photos)

        var activity = ReviewActivity()
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now)!
        activity.record([first, second], now: yesterday)
        activity.record([third])
        activity.record([third])
        precondition(activity.streak == 2 && activity.total == 3 && activity.today == 1)
        activity.undo(third)
        precondition(activity.streak == 1 && activity.total == 2)
        let archivedDay = activity.getNewReviews([], now: yesterday).day
        activity.undo([first], day: archivedDay)
        precondition(activity.count(on: yesterday) == 1 && activity.today == 0)
        print("Passed Quick Clean, skip, mixed undo, restoration, decision history, duplicate protection, cross-session review, timing, preferences, favorites and daily activity")
    }

    private static func checkSeriesAndAlbums() throws {
        var session = SwipeSession()
        let ids = ["a", "b", "c", "d", "locked", "e"]
        session.updatePhotos(ids, all: Set(ids), protected: ["locked"])
        session.start(.init(title: "Subset", ids: ["a", "b", "d", "e"], isQuick: false))
        session.swipe("a", decision: .trash)
        precondition(session.markSingle?.identifier == "a" && session.markSingle?.isAdded == true)
        let revision = session.revisionMarked
        session.review(["a"], decision: .keep)
        precondition(session.revisionMarked != revision && session.markSingle?.isAdded == false)
        session.undo()
        precondition(session.markSingle == nil && session.idsMarked == ["a"])
        precondition(!session.finishBattle(["b", "locked"], keeping: ["b"], anchor: "b"))
        precondition(!session.finishBattle(["b", "c"], keeping: [], anchor: "b"))
        precondition(!session.finishBattle(["a", "b"], keeping: ["b"], anchor: "b"))
        session.postpone("d", until: .distantFuture)
        precondition(!session.finishBattle(["b", "d"], keeping: ["b"], anchor: "b"))
        session.undo()
        precondition(session.finishBattle(["b", "c", "d"], keeping: ["b", "c"], anchor: "b"))
        precondition(session.idsVisible == ["e"] && session.idsMarked == ["a", "d"])
        precondition(session.lastSwipe == "b" && session.countKept == 1 && session.progress.total == 4)
        session.keepInAlbum("e", addedTo: "album")
        precondition(session.albumToUndo?.albumID == "album" && session.albumToUndo?.id == "e")
        let data = try JSONEncoder().encode(session)
        session = try JSONDecoder().decode(SwipeSession.self, from: data)
        session.updatePhotos(ids, all: Set(ids), protected: ["locked", "e"])
        precondition(session.albumToUndo?.albumID == "album")
        session.undo()
        session.updatePhotos(ids, all: Set(ids), protected: ["locked"])
        precondition(session.idsVisible == ["e"] && session.albumToUndo == nil)
        session.keepInAlbum("e", addedTo: nil)
        precondition(session.idsKept.contains("e") && session.albumToUndo == nil)
        session.undo()
        session.undo()
        precondition(session.idsVisible == ["b", "d", "e"] && session.idsMarked == ["a"])
        precondition(session.idsKept.isEmpty && session.progress.total == 1 && session.lastSwipe == "a")
    }

    private static func checkDeferredSelection() throws {
        var session = SwipeSession()
        let ids = ["a", "b", "c", "d", "e", "f"]
        session.updatePhotos(ids, all: Set(ids), protected: ["f"])
        session.start(.init(title: "Quick Clean", ids: ids, isQuick: true))
        session.swipe("a", decision: .trash)
        session.swipe("b", decision: .keep)
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        session.postpone("e", until: date)
        let copy = SwipeSession.DuplicateMatch(version: date, survivorID: "b", survivorVersion: date)
        session.queueForReview(["c"], matches: ["c": copy])
        let history = session.idsHistory
        session.deferReview(Set(ids), until: .distantFuture)
        precondition(session.idsMarked.isEmpty && session.idsSessionMarked.isEmpty)
        precondition(session.idsHistory == ["b"] && session.idsKept == ["b"])
        precondition(session.duplicateMatches?["c"] == nil)
        precondition(session.later.keys.sorted() == ["a", "c", "d", "e"] && session.idsVisible.isEmpty)
        var restored = try JSONDecoder().decode(SwipeSession.self, from: JSONEncoder().encode(session))
        restored.updatePhotos(ids, all: Set(ids), protected: ["f"])
        restored.undo()
        precondition(restored.idsSessionMarked.isEmpty && restored.idsMarked == ["a", "c"])
        precondition(restored.idsHistory == history && restored.duplicateMatches?["c"]?.survivorID == "b")
        session.undo()
        precondition(session.idsMarked == ["a", "c"] && session.idsSessionMarked == ["a", "c"])
        precondition(session.later == ["e": date] && session.idsHistory == history && session.idsVisible == ["d"])
        precondition(session.progress.today == 3)
    }

    private static func checkMixedUndo() throws {
        let photos = ["a", "b", "c", "d"]
        let version = Date(timeIntervalSince1970: 1_700_000_000)
        var session = SwipeSession()
        session.updatePhotos(photos, all: Set(photos), protected: [])
        session.start(.init(title: "Quick Clean", ids: photos, isQuick: true))
        session.swipe("a", decision: .trash)
        session.postpone("b", until: .now)
        session.skip("c")
        session.markFavorite("d", version: version)
        precondition(session.idsSessionMarked == ["a"])

        let saved = try JSONEncoder().encode(session)
        session = try JSONDecoder().decode(SwipeSession.self, from: saved)
        session.updatePhotos(photos, all: Set(photos), protected: ["d"])
        precondition(session.idsSessionMarked.isEmpty && session.idsMarked == ["a"])
        precondition(session.favoriteToUndo?.id == "d" && session.favoriteToUndo?.version == version)
        session.undo()
        session.updatePhotos(photos, all: Set(photos), protected: [])
        precondition(session.idsVisible == ["d", "c"] && session.lastSwipe == "c")
        session.undo()
        precondition(session.idsVisible == ["c", "d"] && session.lastSwipe == "b")
        session.undo()
        precondition(session.idsVisible == ["b", "c", "d"] && session.nextQuick == photos)
        precondition(session.idsMarked == ["a"] && session.progress.today == 1)
        session.review(["b"], decision: .trash)
        precondition(!session.canDelete([], isSessionOnly: true))
        precondition(!session.canDelete(["a"], isSessionOnly: true))
        precondition(session.canDelete(["b"], isSessionOnly: true))
        precondition(!session.canDelete(["b"], isSessionOnly: false))
        precondition(!session.canDelete(["a", "b"], isSessionOnly: true))
        precondition(session.canDelete(["a", "b"], isSessionOnly: false))
        var afterDeletion = session
        afterDeletion.updatePhotos(["a", "c", "d"], all: ["a", "c", "d"], protected: [])
        precondition(afterDeletion.idsMarked == ["a"] && afterDeletion.idsSessionMarked.isEmpty)
        precondition(!afterDeletion.canDelete(["b"], isSessionOnly: true))
        session.review(["a", "b", "c"], decision: .keep)
        precondition(session.idsSessionMarked.isEmpty && session.idsKept == ["a", "b", "c"])
        session.undo()
        precondition(session.idsSessionMarked == ["b"] && session.idsMarked == ["a", "b"])
        precondition(session.idsKept.isEmpty && session.progress.today == 2)
        session.undo()
        session.undo()
        precondition(!session.canUndo && session.idsVisible.first == "a" && session.progress.today == 0)
        session.swipe("a", decision: .keep)
        session.startOver()
        session.swipe("a", decision: .trash)
        session.undo()
        precondition(session.progress.today == 1)
        session.review(["a", "b"], decision: .keep)
        precondition(session.progress.today == 2)
        session.undo()
        precondition(session.progress.today == 1)
    }

    private static func checkDuplicateProtection() throws {
        let photos = ["first", "copy", "other", "manual"]
        let all = Set(photos)
        let versions = Dictionary(uniqueKeysWithValues: photos.enumerated().map {
            ($0.element, Date(timeIntervalSinceReferenceDate: Double($0.offset)))
        })
        var session = SwipeSession()
        session.updatePhotos(photos, all: all, protected: [])
        session.review(["other"], decision: .trash)
        let groups = [["first", "copy", "other"]]
        let selected: Set<String> = ["copy", "manual"]
        precondition(session.getDuplicateMatches(for: ["copy"], removing: ["copy", "first"], groups: groups, versions: versions) == nil)
        precondition(session.getDuplicateMatches(for: ["manual"], removing: selected, groups: groups, versions: versions) == nil)
        precondition(session.getDuplicateMatches(for: ["copy"], removing: selected, groups: groups, versions: [:]) == nil)
        precondition(session.getDuplicateMatches(for: ["other"], removing: ["other"], groups: groups, versions: versions) == nil)
        let matches = session.getDuplicateMatches(for: ["copy"], removing: selected, groups: groups, versions: versions)!
        precondition(matches["copy"]?.survivorID == "first")
        precondition(matches["copy"]?.isCurrent("copy") { versions[$0] } == true)
        session.queueForReview(selected, matches: matches)
        let saved = try JSONEncoder().encode(session)
        session = try JSONDecoder().decode(SwipeSession.self, from: saved)
        session.updatePhotos(photos, all: all, protected: [])
        precondition(session.idsMarked == ["copy", "manual", "other"])
        precondition(session.getStaleCopies { versions[$0] }.isEmpty)
        for identifier in ["first", "copy"] {
            var changed = versions
            changed[identifier] = nil
            precondition(session.getStaleCopies { changed[$0] } == ["copy"])
            changed[identifier] = Date.now
            precondition(session.getStaleCopies { changed[$0] } == ["copy"])
        }
        var kept = session
        kept.review(["copy"], decision: .keep)
        precondition(kept.getStaleCopies { _ in nil }.isEmpty)
        kept.undo()
        precondition(kept.getStaleCopies { _ in nil } == ["copy"])
        precondition(kept.idsSessionMarked.isEmpty)
        kept.review(["copy"], decision: .keep)
        precondition(kept.getDuplicateMatches(for: ["copy"], removing: selected, groups: groups, versions: versions) == nil)
        var protected = session
        protected.updatePhotos(photos, all: all, protected: ["copy"])
        precondition(protected.getStaleCopies { _ in nil }.isEmpty)
        precondition(protected.getDuplicateMatches(for: ["copy"], removing: selected, groups: groups, versions: versions) == nil)
        var deleted = session
        deleted.updatePhotos(["first"], all: ["first"], protected: [])
        precondition(deleted.idsMarked.isEmpty && deleted.getStaleCopies { _ in nil }.isEmpty)
        session.startOver()
        session.review(["first"], decision: .trash)
        let stale = session.getStaleCopies { versions[$0] }
        precondition(stale == ["copy"])
        precondition(session.getStaleCopies(removing: ["manual"]) { versions[$0] }.isEmpty)
        precondition(session.getStaleCopies(removing: ["first"]) { versions[$0] } == ["copy"])
        precondition(session.getStaleCopies(removing: ["copy"]) { versions[$0] } == ["copy"])
        session.clearStaleCopies(stale)
        precondition(session.idsMarked == ["manual", "other", "first"] && session.countMarked == 3)
        precondition(session.idsVisible == ["copy"] && !session.idsHistory.contains("copy"))
    }

    private static func checkTimedSession(_ photos: [String]) throws {
        var session = SwipeSession()
        let all = Set(photos)
        session.updatePhotos(photos, all: all, protected: [])
        session.start(.init(title: "60 Seconds", ids: photos, isQuick: false, isTimed: true))
        let timerID = session.batch?.timerID
        precondition(session.timeRemaining == 60 && timerID != nil)
        session.swipe(photos[0], decision: .keep)
        session.updateTimeRemaining(37.25)
        let data = try JSONEncoder().encode(session)
        var saved = try JSONDecoder().decode(SwipeSession.self, from: data)
        saved.updatePhotos(photos, all: all, protected: [])
        precondition(saved.timeRemaining == 37.25 && saved.batch?.timerID == timerID)
        saved.updateTimeRemaining(40)
        precondition(saved.timeRemaining == 37.25)
        saved.updateTimeRemaining(-1)
        saved.swipe(photos[1], decision: .trash)
        precondition(saved.isTimeUp && saved.idsVisible.isEmpty && saved.idsUpcoming.isEmpty)
        precondition(saved.idsKept == [photos[0]] && saved.idsMarked.isEmpty)
        saved.start(nil)
        saved.updateTimeRemaining(0)
        precondition(saved.timeRemaining == nil && saved.idsVisible.first == photos[1])
    }

    private static func checkSwipePreferences(_ photos: [String]) {
        var session = SwipeSession()
        session.updatePhotos(photos, all: Set(photos), protected: [])
        precondition(session.getNextQuick(count: 10).count == 10)
        precondition(session.getNextQuick(count: 15).count == 20)
        precondition(session.getNextQuick(count: 50).count == photos.count)
        session.start(.init(title: "Quick Clean", ids: session.getNextQuick(count: 10), isQuick: true))
        precondition(session.getNextQuick(count: 30).count == 10)
        for reversed in [false, true] {
            let keep = SwipeSession.Decision.getChoice(isRight: !reversed, isReversed: reversed)
            let trash = SwipeSession.Decision.getChoice(isRight: reversed, isReversed: reversed)
            precondition(keep == .keep && keep.goesRight(isReversed: reversed) == !reversed)
            precondition(trash == .trash && trash.goesRight(isReversed: reversed) == reversed)
        }
    }

    private static func checkDecisionHistory(_ photos: [String]) throws {
        let all = Set(photos)
        let first = photos[0]
        let second = photos[1]
        var session = SwipeSession()
        session.updatePhotos(photos, all: all, protected: [])
        for identifier in photos {
            session.swipe(identifier, decision: .keep)
        }
        precondition(session.idsHistory == photos && session.undoDecision == .keep)
        session.review([first], decision: .trash)
        precondition(session.countKept == 25 && session.countMarked == 1)
        precondition(session.progress.today == 26 && session.idsHistory == photos)
        session.undo()
        precondition(session.countMarked == 0 && session.countKept == photos.count)
        precondition(session.idsHistory == photos && session.progress.today == 26)
        session.review([first], decision: .trash)
        session.undo()
        session.undo()
        precondition(session.idsHistory == Array(photos.dropLast()) && session.countReviewed == 25)
        session.start(.init(title: "Pair", ids: [first, second], isQuick: false))
        precondition(!session.canUndo && session.idsHistory.count == 25)
        session.review([first], decision: .trash)

        let data = try JSONEncoder().encode(session)
        var saved = try JSONDecoder().decode(SwipeSession.self, from: data)
        saved.updatePhotos(photos, all: all, protected: [])
        precondition(saved.idsHistory == session.idsHistory)
        saved.review([first, second], decision: .trash)
        saved.updatePhotos(photos, all: all.subtracting([first]), protected: [second])
        precondition(!saved.idsHistory.contains(first) && !saved.idsHistory.contains(second))
        precondition(saved.idsMarked.isEmpty)
        saved.start(nil)
        saved.startOver()
        precondition(saved.idsHistory.isEmpty)

        let legacy = Data(#"{"idsKept":["photo-2","photo-3"],"idsMarked":["photo-1"],"history":["photo-3","photo-1"]}"#.utf8)
        var restored = try JSONDecoder().decode(SwipeSession.self, from: legacy)
        restored.updatePhotos(photos, all: all, protected: [])
        precondition(restored.idsHistory == [second, photos[2], first] && restored.undoDecision == .trash)
        restored.undo()
        precondition(restored.idsHistory == [second, photos[2]] && restored.undoDecision == .keep)
    }
}
