import Foundation

nonisolated struct ComparisonPlan: Equatable {

    /*
     MARK: - Properties
     */

    let locked: Set<String>
    let marked: Set<String>
    let keep: Set<String>
    let review: Set<String>

    var hasKeeper: Bool { !locked.isEmpty || !keep.isEmpty }
    var canApply: Bool { hasKeeper && (!keep.isEmpty || !review.isEmpty) }

    /*
     MARK: - Init
     */

    init(members: Set<String>, protected: Set<String>, saved: Set<String>, marked: Set<String>,
         recommended: String, selection: Set<String>?) {
        locked = members.intersection(saved).union(members.intersection(protected))
        self.marked = members.intersection(marked)
        let available = members.subtracting(locked).subtracting(self.marked)
        let initial: Set<String> = locked.isEmpty ? [recommended] : []
        keep = available.intersection(selection ?? initial)
        review = available.subtracting(keep)
    }
}
