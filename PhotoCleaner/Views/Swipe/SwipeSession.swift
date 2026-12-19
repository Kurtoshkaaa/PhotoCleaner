import Foundation

nonisolated struct SwipeSession: Codable {

    /*
     MARK: - Properties
     */

    enum Decision {
        case trash, keep
    }

    struct Batch: Codable {
        let title: String
        var ids: [String]
        let isQuick: Bool
    }

    // New persisted properties are optional to keep pre-collection saves readable.
    private enum CodingKeys: CodingKey {
        case idsKept, idsMarked, history, batch, idsDeferred, activity, quick
    }

    private(set) var idsKept = Set<String>()
    private(set) var idsMarked = Set<String>()
    private(set) var batch: Batch?
    private(set) var quick: Batch?
    private(set) var activity: ReviewActivity?
    private(set) var ids: [String] = []
    private(set) var indexCurrent = 0

    private var idsDeferred: [String]?
    private var history: [String] = []
    private var available = Set<String>()
    private var idsDefault: [String] = []
    private var excluded = Set<String>()
    private var membership = Set<String>()

    var title: String { batch?.title ?? "All photos" }
    var countReviewed: Int { countKept + countMarked }
    private(set) var countKept = 0
    private(set) var countMarked = 0
    var canUndo: Bool { !history.isEmpty }
    var canSkip: Bool { idsVisible.count > 1 }
    var isQuick: Bool { batch?.isQuick == true }
    var progress: ReviewActivity { activity ?? ReviewActivity() }

    var idsVisible: [String] {
        Array(ids.dropFirst(indexCurrent).lazy.filter { !isReviewed($0) }.prefix(2))
    }

    var idsUpcoming: [String] {
        Array(ids.dropFirst(indexCurrent).lazy.filter { !isReviewed($0) }.prefix(4))
    }

    var nextQuick: [String] {
        if
            let quick,
            quick.ids.contains(where: { !isReviewed($0) })
        {
            return quick.ids
        }
        return Array(idsDefault.lazy.filter { !isReviewed($0) }.prefix(20))
    }

    /*
     MARK: - Actions
     */

    mutating func updatePhotos(_ identifiers: [String], all: Set<String>, protected: Set<String>) {
        available = all
        idsDefault = identifiers.filter { !protected.contains($0) }
        excluded = protected
        idsKept.formIntersection(all)
        idsMarked.formIntersection(all)
        idsMarked.subtract(protected)
        batch?.ids.removeAll { !all.contains($0) }
        let kept = idsKept
        quick?.ids.removeAll { !all.contains($0) || (protected.contains($0) && !kept.contains($0)) }
        rebuildOrder()
    }

    mutating func start(_ selection: Batch?) {
        batch = selection
        if selection?.isQuick == true {
            quick = selection
        }
        history.removeAll()
        idsDeferred = nil
        rebuildOrder()
    }

    mutating func skip(_ identifier: String) {
        guard
            canSkip,
            ids[indexCurrent] == identifier
        else { return }

        var deferred = idsDeferred ?? []
        deferred.removeAll { $0 == identifier }
        deferred.append(identifier)
        idsDeferred = deferred
        ids.remove(at: indexCurrent)
        ids.append(identifier)
        if isQuick {
            quick?.ids = ids
            batch?.ids = ids
        }
        advance()
    }

    mutating func swipe(_ identifier: String, decision: Decision) {
        guard
            ids.indices.contains(indexCurrent),
            ids[indexCurrent] == identifier
        else { return }

        history.append(identifier)
        applyDecision(decision, to: [identifier])
    }

    mutating func review(_ selection: Set<String>, decision: Decision) {
        let valid = selection.intersection(available)
        history.removeAll { valid.contains($0) }
        applyDecision(decision, to: valid)
    }

    mutating func undo() {
        guard
            let identifier = history.popLast(),
            let index = ids.firstIndex(of: identifier)
        else { return }

        if idsMarked.remove(identifier) != nil { countMarked -= 1 }
        if idsKept.remove(identifier) != nil { countKept -= 1 }
        activity?.undo(identifier)
        indexCurrent = min(indexCurrent, index)
    }

    mutating func startOver() {
        // Starting another pass never empties the shared review queue.
        idsKept.subtract(membership)
        if isQuick {
            let protected = excluded
            quick?.ids.removeAll { protected.contains($0) }
            batch?.ids.removeAll { protected.contains($0) }
        }
        history.removeAll()
        idsDeferred = nil
        rebuildOrder()
    }

    func isReviewed(_ identifier: String) -> Bool {
        idsKept.contains(identifier) || idsMarked.contains(identifier)
    }

    /*
     MARK: - Helpers
     */

    private mutating func rebuildOrder() {
        let order = (batch?.ids ?? idsDefault).filter { available.contains($0) && (!excluded.contains($0) || idsKept.contains($0)) }
        membership = Set(order)
        let deferred = (idsDeferred ?? []).filter { membership.contains($0) }
        let later = Set(deferred)
        ids = order.filter { !later.contains($0) } + deferred
        history.removeAll { !membership.contains($0) || excluded.contains($0) }
        countKept = idsKept.intersection(membership).count
        countMarked = idsMarked.intersection(membership).count
        indexCurrent = 0
        advance()
    }

    private mutating func applyDecision(_ decision: Decision, to selection: Set<String>) {
        let valid = decision == .trash ? selection.subtracting(excluded) : selection
        let fresh = valid.subtracting(idsMarked).subtracting(idsKept)
        if !fresh.isEmpty {
            if activity == nil { activity = ReviewActivity() }
            activity?.record(fresh)
        }

        for identifier in valid where membership.contains(identifier) {
            if idsKept.contains(identifier) { countKept -= 1 }
            if idsMarked.contains(identifier) { countMarked -= 1 }
            if decision == .keep { countKept += 1 } else { countMarked += 1 }
        }
        switch decision {
        case .trash:
            idsKept.subtract(valid)
            idsMarked.formUnion(valid)
        case .keep:
            idsMarked.subtract(valid)
            idsKept.formUnion(valid)
        }
        advance()
    }

    private mutating func advance() {
        while
            indexCurrent < ids.count,
            isReviewed(ids[indexCurrent])
        {
            indexCurrent += 1
        }
    }
}
