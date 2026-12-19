import Foundation

nonisolated struct SwipeSession: Codable {

    /*
     MARK: - Properties
     */

    enum Decision {
        case trash, keep
    }

    // Rebuild the order and cursor from the accessible library on each launch.
    private enum CodingKeys: CodingKey {
        case idsKept, idsMarked, history
    }

    private(set) var idsKept = Set<String>()
    private(set) var idsMarked = Set<String>()
    private(set) var indexCurrent = 0

    private var ids: [String] = []
    private var history: [String] = []

    var countReviewed: Int {
        idsKept.count + idsMarked.count
    }

    var canUndo: Bool {
        !history.isEmpty
    }

    var indicesVisible: [Int] {
        Array(ids.indices.dropFirst(indexCurrent).lazy.filter { !isReviewed(ids[$0]) }.prefix(2))
    }

    /*
     MARK: - Actions
     */

    mutating func updatePhotos(_ ids: [String]) {
        self.ids = ids
        let available = Set(ids)
        idsKept.formIntersection(available)
        idsMarked.formIntersection(available)
        history.removeAll { !available.contains($0) }
        indexCurrent = 0
        advance()
    }

    mutating func swipe(_ id: String, decision: Decision) {
        guard
            ids.indices.contains(indexCurrent),
            ids[indexCurrent] == id
        else { return }

        history.append(id)
        applyDecision(decision, to: [id])
    }

    mutating func review(_ selection: Set<String>, decision: Decision) {
        let selectionAvailable = selection.intersection(ids)
        history.removeAll { selectionAvailable.contains($0) }
        applyDecision(decision, to: selectionAvailable)
    }

    mutating func undo() {
        guard
            let id = history.popLast(),
            let index = ids.firstIndex(of: id)
        else { return }

        idsMarked.remove(id)
        idsKept.remove(id)
        indexCurrent = min(indexCurrent, index)
    }

    mutating func startOver() {
        history.removeAll()
        idsMarked.removeAll()
        idsKept.removeAll()
        indexCurrent = 0
    }

    /*
     MARK: - Helpers
     */

    private mutating func applyDecision(_ decision: Decision, to selection: Set<String>) {
        switch decision {
        case .trash:
            idsKept.subtract(selection)
            idsMarked.formUnion(selection)
        case .keep:
            idsMarked.subtract(selection)
            idsKept.formUnion(selection)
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

    private func isReviewed(_ id: String) -> Bool {
        idsKept.contains(id) || idsMarked.contains(id)
    }
}
