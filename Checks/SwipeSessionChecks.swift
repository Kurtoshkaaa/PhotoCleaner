import Foundation

// Run with SwipeSession.swift and ReviewActivity.swift outside the application target.
@main
struct SwipeSessionChecks {

    /*
     MARK: - Checks
     */

    static func main() throws {
        let photos = (1...26).map { "photo-\($0)" }
        let all = Set(photos + ["video"])
        let first = photos[0]
        let second = photos[1]
        let third = photos[2]
        var session = SwipeSession()
        session.updatePhotos(photos, all: all, protected: [first])
        precondition(session.nextQuick == Array(photos[1...20]))
        session.start(.init(title: "Quick Clean", ids: session.nextQuick, isQuick: true))
        session.skip(second)
        precondition(session.idsVisible.first == third && session.countReviewed == 0)
        session.swipe(third, decision: .trash)
        precondition(session.countMarked == 1 && session.progress.today == 1)
        session.undo()
        precondition(session.idsVisible.first == third && session.progress.today == 0)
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
        session.start(.init(title: "Quick Clean", ids: session.nextQuick, isQuick: true))
        while let id = session.idsVisible.first {
            session.swipe(id, decision: .keep)
        }
        precondition(session.countReviewed == 20 && session.countKept == 20)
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
        restored.undo()
        precondition(restored.idsVisible.first == second && !restored.canUndo)

        var activity = ReviewActivity()
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now)!
        activity.record([first, second], now: yesterday)
        activity.record([third])
        activity.record([third])
        precondition(activity.streak == 2 && activity.total == 3 && activity.today == 1)
        activity.undo(third)
        precondition(activity.streak == 1 && activity.total == 2)
        print("Passed Quick Clean, skip, undo, restoration, cross-session review, favorites and daily activity")
    }
}
