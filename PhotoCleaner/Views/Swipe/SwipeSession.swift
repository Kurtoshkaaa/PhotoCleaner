import Foundation

nonisolated struct SwipeSession: Codable {

    /*
     MARK: - Properties
     */

    enum Decision {
        case trash, keep

        static func getChoice(isRight: Bool, isReversed: Bool) -> Self {
            isRight != isReversed ? .keep : .trash
        }

        func goesRight(isReversed: Bool) -> Bool {
            (self == .keep) != isReversed
        }
    }

    struct Batch: Codable {
        let title: String
        let titleKey: String?
        var ids: [String]
        let isQuick: Bool
        let timerID: UUID?
        var timeRemaining: Double?

        init(title: String, ids: [String], isQuick: Bool, isTimed: Bool = false, titleKey: String? = nil) {
            self.title = title
            self.titleKey = titleKey
            self.ids = ids
            self.isQuick = isQuick
            timerID = isTimed ? UUID() : nil
            timeRemaining = isTimed ? 60 : nil
        }
    }

    // Persist the two versions that the scan identified as identical. The
    // scan cache can be evicted while a review is still pending.
    struct DuplicateMatch: Codable {
        let version: Date
        let survivorID: String
        let survivorVersion: Date

        func isCurrent(_ identifier: String, getVersionAction: (String) -> Date?) -> Bool {
            identifier != survivorID && getVersionAction(identifier) == version && getVersionAction(survivorID) == survivorVersion
        }
    }

    // New persisted properties are optional to keep pre-collection saves readable.
    private enum CodingKeys: CodingKey {
        case idsKept, idsMarked, history, batch, idsDeferred, activity, quick, idsReviewed, duplicateMatches
    }

    private(set) var idsKept = Set<String>()
    private(set) var idsMarked = Set<String>()
    private(set) var duplicateMatches: [String: DuplicateMatch]?
    private(set) var batch: Batch?
    private(set) var quick: Batch?
    private(set) var activity: ReviewActivity?
    private(set) var ids: [String] = []
    private(set) var indexCurrent = 0

    private var idsDeferred: [String]?
    // The undo stack belongs to the active batch. The decision list spans batches.
    private var history: [String] = []
    private var idsReviewed: [String]?
    private var available = Set<String>()
    private var idsDefault: [String] = []
    private var excluded = Set<String>()
    private var membership = Set<String>()

    var title: String {
        if isQuick { return String(localized: "Quick Clean") }
        if timeRemaining != nil { return String(localized: "60 Seconds") }
        if let key = batch?.titleKey {
            return String(localized: String.LocalizationValue(key))
        }
        return batch?.title ?? String(localized: "All photos")
    }
    var countReviewed: Int { countKept + countMarked }
    private(set) var countKept = 0
    private(set) var countMarked = 0
    var canUndo: Bool { !history.isEmpty }
    var idsHistory: [String] { idsReviewed ?? history }
    var undoDecision: Decision? {
        guard
            let identifier = history.last
        else { return nil }

        return idsMarked.contains(identifier) ? .trash : .keep
    }
    var canSkip: Bool { idsVisible.count > 1 }
    var isQuick: Bool { batch?.isQuick == true }
    var timeRemaining: Double? { batch?.timeRemaining }
    var isTimeUp: Bool { timeRemaining == 0 }
    var progress: ReviewActivity { activity ?? ReviewActivity() }

    var idsVisible: [String] {
        isTimeUp ? [] : Array(ids.dropFirst(indexCurrent).lazy.filter { !isReviewed($0) }.prefix(2))
    }

    var idsUpcoming: [String] {
        isTimeUp ? [] : Array(ids.dropFirst(indexCurrent).lazy.filter { !isReviewed($0) }.prefix(4))
    }

    var nextQuick: [String] {
        getNextQuick(count: UserDefaults.standard.integer(forKey: "quickCleanCount"))
    }

    func getNextQuick(count: Int) -> [String] {
        if
            let quick,
            quick.ids.contains(where: { !isReviewed($0) })
        {
            return quick.ids
        }
        let size = [10, 20, 30, 50].contains(count) ? count : 20
        return Array(idsDefault.lazy.filter { !isReviewed($0) }.prefix(size))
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
        duplicateMatches = duplicateMatches?.filter { idsMarked.contains($0.key) }
        if idsReviewed == nil {
            // Older saves only recorded order within the current batch.
            let older = idsKept.union(idsMarked).subtracting(history)
            idsReviewed = older.sorted() + history
        }
        pruneHistory()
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

    mutating func updateTimeRemaining(_ seconds: Double) {
        guard
            let timeRemaining,
            seconds.isFinite,
            seconds < timeRemaining
        else { return }

        batch?.timeRemaining = max(0, seconds)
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
            !isTimeUp,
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
        duplicateMatches?[identifier] = nil
        if idsKept.remove(identifier) != nil { countKept -= 1 }
        if let position = idsReviewed?.lastIndex(of: identifier) {
            idsReviewed?.remove(at: position)
        }
        activity?.undo(identifier)
        indexCurrent = min(indexCurrent, index)
    }

    mutating func startOver() {
        // Starting another pass never empties the shared review queue.
        idsKept.subtract(membership)
        pruneHistory()
        if timeRemaining != nil { batch?.timeRemaining = 60 }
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
     MARK: - Duplicate protection
     */

    func getDuplicateMatches(
        for copies: Set<String>, removing selection: Set<String>, groups: [[String]], versions: [String: Date]
    ) -> [String: DuplicateMatch]? {
        if copies.isEmpty { return [:] }
        guard
            copies.isSubset(of: selection),
            copies.isSubset(of: available),
            copies.isDisjoint(with: idsKept),
            copies.isDisjoint(with: idsMarked),
            copies.isDisjoint(with: excluded)
        else { return nil }

        let removing = idsMarked.union(selection)
        var matches: [String: DuplicateMatch] = [:]
        for group in groups {
            let targets = group.filter(copies.contains)
            if targets.isEmpty { continue }
            let survivors = group.filter { !removing.contains($0) && available.contains($0) }
            let preferred = survivors.first(where: idsKept.contains) ?? survivors.first(where: excluded.contains)
            guard
                let survivor = preferred ?? survivors.first,
                let survivorVersion = versions[survivor]
            else { return nil }

            for identifier in targets {
                guard
                    let version = versions[identifier]
                else { return nil }

                matches[identifier] = DuplicateMatch(version: version, survivorID: survivor, survivorVersion: survivorVersion)
            }
        }
        return matches.count == copies.count ? matches : nil
    }

    mutating func queueForReview(_ selection: Set<String>, matches: [String: DuplicateMatch]) {
        review(selection, decision: .trash)
        for (identifier, match) in matches where idsMarked.contains(identifier) {
            if duplicateMatches == nil { duplicateMatches = [:] }
            duplicateMatches?[identifier] = match
        }
    }

    func getStaleCopies(getVersionAction: (String) -> Date?) -> Set<String> {
        var stale = Set<String>()
        for (identifier, match) in duplicateMatches ?? [:] {
            if
                idsMarked.contains(match.survivorID) ||
                !match.isCurrent(identifier, getVersionAction: getVersionAction)
            {
                stale.insert(identifier)
            }
        }
        return stale
    }

    mutating func clearStaleCopies(_ identifiers: Set<String>) {
        for identifier in identifiers where duplicateMatches?[identifier] != nil {
            duplicateMatches?[identifier] = nil
            idsMarked.remove(identifier)
        }
        pruneHistory()
        rebuildOrder()
    }

    /*
     MARK: - Helpers
     */

    private mutating func pruneHistory() {
        let kept = idsKept
        let marked = idsMarked
        idsReviewed?.removeAll { !kept.contains($0) && !marked.contains($0) }
    }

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
            idsReviewed?.append(contentsOf: fresh.sorted())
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
            for identifier in valid { duplicateMatches?[identifier] = nil }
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
