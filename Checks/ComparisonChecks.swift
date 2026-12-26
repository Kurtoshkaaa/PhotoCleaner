import CoreGraphics

// Run with ComparisonPlan.swift and ComparisonZoom.swift outside the app target.
@main
struct ComparisonChecks {

    /*
     MARK: - Checks
     */

    static func main() {
        let ids: Set<String> = ["original", "copy", "another", "saved", "favorite", "marked"]
        let protected = ComparisonPlan(members: ids, protected: ["favorite"], saved: ["saved"], marked: ["marked"],
                                       recommended: "saved", selection: ["original", "copy", "marked", "unrelated"])
        precondition(protected.locked == ["favorite", "saved"])
        precondition(protected.keep == ["original", "copy"])
        precondition(protected.review == ["another"])
        precondition(protected.canApply)

        let none = ComparisonPlan(members: ids, protected: [], saved: [], marked: [],
                                  recommended: "original", selection: [])
        precondition(!none.canApply)
        let initial = ComparisonPlan(members: ids, protected: [], saved: [], marked: [],
                                     recommended: "original", selection: nil)
        precondition(initial.keep == ["original"] && initial.review.count == 5)
        let all = ComparisonPlan(members: ids, protected: [], saved: [], marked: [],
                                 recommended: "original", selection: ids)
        precondition(all.canApply && all.review.isEmpty)
        let processed = ComparisonPlan(members: ids, protected: ["favorite"], saved: ["saved"],
                                       marked: ["original", "copy", "another", "marked"],
                                       recommended: "favorite", selection: nil)
        precondition(!processed.canApply)

        let pane = CGSize(width: 160, height: 220)
        let portrait = CGSize(width: 1000, height: 2000)
        let landscape = CGSize(width: 3000, height: 1500)
        let zoom = ComparisonZoom().zoomed(by: 2, around: CGPoint(x: 100, y: 125), image: portrait, in: pane)
        let offset = zoom.getOffset(image: portrait, in: pane)
        precondition(abs(offset.width + 20) < 0.001 && abs(offset.height + 15) < 0.001)
        precondition(zoom.getOffset(image: landscape, in: pane).height == 0)
        let panned = zoom.panned(by: CGSize(width: 500, height: -500), image: portrait, in: pane)
        let clamped = panned.getOffset(image: portrait, in: pane)
        precondition(abs(clamped.width - 30) < 0.001 && abs(clamped.height + 110) < 0.001)
        let reset = panned.zoomed(by: 0.1, around: .zero, image: portrait, in: pane)
        precondition(reset.scale == 1 && reset.getOffset(image: landscape, in: pane) == .zero)
        let face = CGRect(x: 0.3, y: 0.4, width: 0.1, height: 0.1)
        let focus = ComparisonZoom.focused(on: face)
        precondition(focus.scale == 5)
        let aligned = focus.getOffset(image: portrait, in: pane)
        let second = focus.getOffset(image: portrait, in: pane, correction: CGSize(width: 0.05, height: -0.1))
        precondition(abs(aligned.width - 82.5) < 0.01 && abs(aligned.height - 55) < 0.01)
        precondition(abs(second.width - 55) < 0.01 && abs(second.height - 165) < 0.01)
        print("Comparison checks passed")
    }
}
