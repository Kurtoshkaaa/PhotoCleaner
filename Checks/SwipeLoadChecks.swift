import Combine
import Foundation

// Compile with SwipeSession.swift and ReviewActivity.swift. Synthetic identifiers
// exercise the model and its published value semantics, not PhotoKit or rendering.
@main
struct SwipeLoadChecks {

    /*
     MARK: - Properties
     */

    private final class Library: ObservableObject {
        var session = SwipeSession() {
            didSet {
                if revisionMarked != session.revisionMarked {
                    revisionMarked = session.revisionMarked
                    if let change = session.markSingle {
                        countMarked += change.isAdded ? 1 : -1
                        precondition(session.idsMarked.contains(change.identifier) == change.isAdded)
                    } else {
                        countMarked = session.idsMarked.count
                    }
                }
                precondition(countMarked == session.idsMarked.count)
                changes &+= 1
            }
        }

        @Published var changes = 0
        private var revisionMarked = 0
        private var countMarked = 0
    }

    /*
     MARK: - Actions
     */

    static func main() throws {
        for count in [10_000, 50_000, 100_000] {
            try run(count: count)
        }
    }

    private static func run(count: Int) throws {
        let photos = (0..<count).map { "73C941DE-9347-4501-95C0-\(1_000_000_000_000 + $0)/L0/001" }
        let identifiers = Set(photos)
        let library = Library()
        var observed = 0
        let observer = library.$changes.sink { observed = $0 }
        defer { observer.cancel() }
        let loading = measure {
            library.session.updatePhotos(photos, all: identifiers, protected: [])
        }

        let countSwipes = 1_000
        var forward = [Double]()
        var backward = [Double]()
        for index in 0..<countSwipes {
            forward.append(measure {
                let current = library.session.idsVisible.first
                precondition(current == photos[index])
                library.session.swipe(photos[index], decision: index.isMultiple(of: 2) ? .trash : .keep)
                precondition(library.session.idsUpcoming.first == photos[index + 1])
            })
        }
        precondition(library.session.idsSessionMarked.count == 500 && library.session.countKept == 500)

        let data = try JSONEncoder().encode(library.session)
        let restoring = try measure {
            var saved = try JSONDecoder().decode(SwipeSession.self, from: data)
            saved.updatePhotos(photos, all: identifiers, protected: [])
            library.session = saved
        }
        precondition(library.session.idsSessionMarked.isEmpty && library.session.idsMarked.count == 500)
        let selection = library.session.idsMarked.union(photos[countSwipes..<(countSwipes + 500)])
        let deferred = measure {
            library.session.deferReview(selection, until: .distantFuture)
            precondition(library.session.idsMarked.isEmpty && library.session.later.count == selection.count)
            library.session.undo()
        }
        precondition(library.session.idsMarked.count == 500 && library.session.idsSessionMarked.isEmpty)
        precondition(library.session.idsHistory == Array(photos.prefix(countSwipes)))
        for index in (0..<countSwipes).reversed() {
            backward.append(measure {
                library.session.undo()
                precondition(library.session.idsVisible.first == photos[index])
            })
        }
        precondition(!library.session.canUndo && library.session.countReviewed == 0 && library.session.progress.today == 0)

        let reviewed = count - countSwipes
        library.session.review(Set(photos.prefix(reviewed)), decision: .keep)
        let tail = (reviewed..<(reviewed + 40)).map { index in
            measure {
                library.session.swipe(photos[index], decision: .keep)
                precondition(library.session.idsVisible.first == photos[index + 1])
            }
        }
        precondition(library.changes >= 2 * countSwipes && observed == library.changes)
        print("\(count) IDs (ms) load \(loading), restore \(restoring), defer + undo \(deferred)")
        print("p95 (ms) swipe \(getPercentile(forward)), undo \(getPercentile(backward)), near end \(getPercentile(tail))")
    }

    /*
     MARK: - Helpers
     */

    private static func measure(_ action: () throws -> Void) rethrows -> Double {
        let start = ContinuousClock.now
        try action()
        let duration = start.duration(to: .now).components
        return Double(duration.seconds) * 1_000 + Double(duration.attoseconds) / 1e15
    }

    private static func getPercentile(_ samples: [Double]) -> Double {
        samples.sorted()[samples.count * 95 / 100]
    }
}
