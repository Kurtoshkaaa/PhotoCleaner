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

    // Keep the common swipe compact, and store only the changes to a batch.
    private enum Action: Codable {
        case swipe(String, day: String?)
        case favorite(String, version: Date, day: String?)
        case postpone(String, indexQuick: Int?)
        case move(String, indexDeferred: Int?, indexQuick: Int?)
        case review(Changes)

        var identifier: String? {
            switch self {
            case let .swipe(id, _), let .favorite(id, _, _), let .postpone(id, _), let .move(id, _, _): id
            case .review(let changes): changes.ids.first
            }
        }

        func involves(_ ids: Set<String>) -> Bool {
            if case .review(let changes) = self { return !ids.isDisjoint(with: changes.ids) }
            return identifier.map(ids.contains) ?? false
        }
    }

    private struct Changes: Codable {
        let ids: Set<String>
        let activityDay: String?
        let activityAdded: Set<String>?
        let kept: Set<String>
        let marked: Set<String>
        let matches: [String: DuplicateMatch]
        let later: [String: Date]
        // A restored queue always predates this app launch.
        var markedThisSession = Set<String>()

        private enum CodingKeys: CodingKey {
            case ids, activityDay, activityAdded, kept, marked, matches, later
        }
    }

    // New persisted properties are optional to keep pre-collection saves readable.
    private enum CodingKeys: CodingKey {
        case idsKept, idsMarked, history, actions, batch, idsDeferred, postponed, activity, quick, idsReviewed, duplicateMatches
    }

    private(set) var idsKept = Set<String>()
    private(set) var idsMarked = Set<String>()
    private(set) var idsSessionMarked = Set<String>()
    private(set) var duplicateMatches: [String: DuplicateMatch]?
    private(set) var batch: Batch?
    private(set) var quick: Batch?
    private(set) var activity: ReviewActivity?
    private(set) var ids: [String] = []
    private(set) var indexCurrent = 0

    private var postponed: [String: Date]?
    var later: [String: Date] { postponed ?? [:] }

    private var idsDeferred: [String]?
    // The undo stack belongs to the active batch. The decision list spans batches.
    private var history: [String] = [] // IDs from older saves, migrated on first refresh.
    private var actions: [Action]?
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
    var lastSwipe: String? { actions?.last?.identifier }
    var canUndo: Bool { lastSwipe != nil }
    var favoriteToUndo: (id: String, version: Date)? {
        guard
            case .favorite(let identifier, let version, _) = actions?.last
        else { return nil }

        return (identifier, version)
    }
    var idsHistory: [String] { idsReviewed ?? history }
    var undoDecision: Decision? {
        guard
            let identifier = lastSwipe
        else { return nil }

        return idsMarked.contains(identifier) ? .trash : .keep
    }
    var canSkip: Bool { idsVisible.count > 1 }
    var isQuick: Bool { batch?.isQuick == true }
    var timeRemaining: Double? { batch?.timeRemaining }
    var isTimeUp: Bool { timeRemaining == 0 }
    var progress: ReviewActivity { activity ?? ReviewActivity() }

    var idsVisible: [String] {
        isTimeUp ? [] : Array(ids.dropFirst(indexCurrent).lazy.filter { !isReviewed($0) }.prefix(3))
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
        return Array(idsDefault.lazy.filter { !isReviewed($0) && postponed?[$0] == nil }.prefix(size))
    }

    /*
     MARK: - Actions
     */

    mutating func updatePhotos(_ identifiers: [String], all: Set<String>, protected: Set<String>) {
        available = all
        postponed = postponed?.filter { all.contains($0.key) }
        idsDefault = identifiers.filter { !protected.contains($0) }
        excluded = protected
        idsKept.formIntersection(all)
        idsMarked.formIntersection(all)
        idsMarked.subtract(protected)
        idsSessionMarked.formIntersection(idsMarked)
        duplicateMatches = duplicateMatches?.filter { idsMarked.contains($0.key) }
        if idsReviewed == nil {
            // Older saves only recorded order within the current batch.
            let older = idsKept.union(idsMarked).subtracting(history)
            idsReviewed = older.sorted() + history
        }
        if actions == nil {
            let day = progress.todayKey
            actions = history.filter(isReviewed).map { .swipe($0, day: day) }
            history.removeAll()
        }
        actions?.removeAll { action in
            switch action {
            case .review(let changes):
                return !changes.ids.isSubset(of: all) || !changes.ids.isDisjoint(with: protected)
            case .favorite(let identifier, _, _):
                return !all.contains(identifier)
            default:
                guard
                    let identifier = action.identifier
                else { return true }

                return !all.contains(identifier) || protected.contains(identifier)
            }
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
        actions = []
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

    mutating func postpone(_ identifier: String, until date: Date) {
        guard
            available.contains(identifier),
            !excluded.contains(identifier),
            postponed?[identifier] == nil,
            !isReviewed(identifier)
        else { return }

        actions?.append(.postpone(identifier, indexQuick: quick?.ids.firstIndex(of: identifier)))
        if postponed == nil { postponed = [:] }
        postponed?[identifier] = date
        quick?.ids.removeAll { $0 == identifier }
        if
            ids.indices.contains(indexCurrent),
            ids[indexCurrent] == identifier
        {
            ids.remove(at: indexCurrent)
            membership.remove(identifier)
            advance()
        } else {
            rebuildOrder()
        }
    }

    mutating func returnLater(_ selection: Set<String>) {
        actions?.removeAll {
            if case .postpone(let identifier, _) = $0 { return selection.contains(identifier) }
            return false
        }
        for identifier in selection { postponed?[identifier] = nil }
        rebuildOrder()
    }

    mutating func skip(_ identifier: String) {
        guard
            canSkip,
            ids[indexCurrent] == identifier
        else { return }

        var deferred = idsDeferred ?? []
        let indexQuick = isQuick ? quick?.ids.firstIndex(of: identifier) : nil
        actions?.append(.move(identifier, indexDeferred: deferred.firstIndex(of: identifier), indexQuick: indexQuick))
        deferred.removeAll { $0 == identifier }
        deferred.append(identifier)
        idsDeferred = deferred
        ids.remove(at: indexCurrent)
        ids.append(identifier)
        if isQuick {
            quick?.ids = ids
        }
        advance()
    }

    mutating func swipe(_ identifier: String, decision: Decision) {
        guard
            !isTimeUp,
            ids.indices.contains(indexCurrent),
            ids[indexCurrent] == identifier
        else { return }

        let day = progress.getNewDay(for: identifier)
        actions?.append(.swipe(identifier, day: day))
        applyDecision(decision, to: [identifier])
    }

    mutating func markFavorite(_ identifier: String, version: Date) {
        guard
            available.contains(identifier),
            !isReviewed(identifier)
        else { return }

        let day = progress.getNewDay(for: identifier)
        actions?.append(.favorite(identifier, version: version, day: day))
        applyDecision(.keep, to: [identifier])
    }

    mutating func review(_ selection: Set<String>, decision: Decision) {
        var valid = selection.intersection(available)
        valid.subtract(decision == .keep ? idsKept : idsMarked)
        if decision == .trash { valid.subtract(excluded) }
        guard
            !valid.isEmpty
        else { return }

        let fresh = valid.subtracting(idsMarked).subtracting(idsKept)
        let activity = progress.getNewReviews(fresh)
        let changes = Changes(ids: valid, activityDay: activity.day, activityAdded: activity.ids,
                              kept: valid.intersection(idsKept), marked: valid.intersection(idsMarked),
                              matches: duplicateMatches?.filter { valid.contains($0.key) } ?? [:],
                              later: postponed?.filter { valid.contains($0.key) } ?? [:],
                              markedThisSession: valid.intersection(idsSessionMarked))
        actions?.append(.review(changes))
        applyDecision(decision, to: valid)
    }

    mutating func undo() {
        guard
            let action = actions?.popLast()
        else { return }

        switch action {
        case .move(let identifier, let indexDeferred, let indexQuick):
            idsDeferred?.removeAll { $0 == identifier }
            if let indexDeferred {
                let position = min(indexDeferred, idsDeferred?.count ?? 0)
                idsDeferred?.insert(identifier, at: position)
            }
            restoreQuick(identifier, at: indexQuick)
        case .postpone(let identifier, let indexQuick):
            postponed?[identifier] = nil
            restoreQuick(identifier, at: indexQuick)
        case .review(let changes):
            idsKept.subtract(changes.ids)
            idsMarked.subtract(changes.ids)
            idsSessionMarked.subtract(changes.ids)
            idsKept.formUnion(changes.kept)
            idsMarked.formUnion(changes.marked.subtracting(excluded))
            idsSessionMarked.formUnion(changes.markedThisSession.intersection(idsMarked))
            for identifier in changes.ids {
                duplicateMatches?[identifier] = changes.matches[identifier]
            }
            activity?.undo(changes.activityAdded ?? [], day: changes.activityDay)
            for (identifier, date) in changes.later { postponed?[identifier] = date }
            pruneHistory()
        case .swipe(let identifier, let day), .favorite(let identifier, _, let day):
            if idsMarked.remove(identifier) != nil { countMarked -= 1 }
            idsSessionMarked.remove(identifier)
            duplicateMatches?[identifier] = nil
            if idsKept.remove(identifier) != nil { countKept -= 1 }
            if let position = idsReviewed?.lastIndex(of: identifier) {
                idsReviewed?.remove(at: position)
            }
            activity?.undo([identifier], day: day)
            if
                !excluded.contains(identifier),
                let index = ids.prefix(indexCurrent).lastIndex(of: identifier)
            {
                indexCurrent = index
                return
            }
        }
        rebuildOrder()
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
        actions = []
        idsDeferred = nil
        rebuildOrder()
    }

    func isReviewed(_ identifier: String) -> Bool {
        idsKept.contains(identifier) || idsMarked.contains(identifier)
    }

    func canDelete(_ selection: Set<String>, isSessionOnly: Bool) -> Bool {
        !selection.isEmpty && selection == (isSessionOnly ? idsSessionMarked : idsMarked)
            && selection.isSubset(of: idsMarked) && selection.isDisjoint(with: excluded)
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

    func getStaleCopies(removing selection: Set<String>? = nil, getVersionAction: (String) -> Date?) -> Set<String> {
        var stale = Set<String>()
        for (identifier, match) in duplicateMatches ?? [:] {
            if
                let selection,
                !selection.contains(identifier),
                !selection.contains(match.survivorID)
            { continue }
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
        actions?.removeAll { $0.involves(identifiers) }
        for identifier in identifiers where duplicateMatches?[identifier] != nil {
            duplicateMatches?[identifier] = nil
            idsMarked.remove(identifier)
            idsSessionMarked.remove(identifier)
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

    private mutating func restoreQuick(_ identifier: String, at index: Int?) {
        guard
            let index,
            var batch = quick
        else { return }

        batch.ids.removeAll { $0 == identifier }
        batch.ids.insert(identifier, at: min(index, batch.ids.count))
        quick = batch
    }

    private mutating func rebuildOrder() {
        let order = (batch?.ids ?? idsDefault).filter { postponed?[$0] == nil && available.contains($0) && (!excluded.contains($0) || idsKept.contains($0)) }
        membership = Set(order)
        let deferred = (idsDeferred ?? []).filter { membership.contains($0) }
        let later = Set(deferred)
        ids = order.filter { !later.contains($0) } + deferred
        countKept = idsKept.intersection(membership).count
        countMarked = idsMarked.intersection(membership).count
        indexCurrent = 0
        advance()
    }

    private mutating func applyDecision(_ decision: Decision, to selection: Set<String>) {
        let valid = decision == .trash ? selection.subtracting(excluded) : selection
        if postponed?.isEmpty == false {
            for identifier in valid { postponed?[identifier] = nil }
        }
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
            idsSessionMarked.formUnion(valid)
        case .keep:
            idsMarked.subtract(valid)
            idsSessionMarked.subtract(valid)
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
