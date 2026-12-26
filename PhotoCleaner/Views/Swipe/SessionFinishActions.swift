import SwiftUI

struct SessionFinishActions: View {

    /*
     MARK: - Options
     */

    private enum Option: Hashable {
        case review, quick(Int), timed, collection, history, restart
    }

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel
    let chooseSessionAction: () -> Void
    let openHistoryAction: () -> Void
    let undoAction: () -> Void

    private var session: SwipeSession { library.session }

    private var options: [Option] {
        var result: [Option] = []
        if !session.idsMarked.isEmpty { result.append(.review) }
        if session.isQuick {
            let countNext = session.nextQuick.count
            if countNext > 0 { result.append(.quick(countNext)) }
        }
        if
            session.isTimeUp,
            session.countReviewed < session.ids.count
        {
            result.append(.timed)
        }
        result.append(.collection)
        if !session.idsHistory.isEmpty { result.append(.history) }
        if session.countKept > 0 { result.append(.restart) }
        return result
    }

    /*
     MARK: - Body
     */

    var body: some View {
        let choices = options
        VStack(spacing: 10) {
            if let primary = choices.first {
                optionButton(for: primary)
                    .buttonStyle(PhotoActionStyle())
                    .multilineTextAlignment(.center)
            }

            /*
             */

            HStack(spacing: 12) {
                if
                    session.canUndo,
                    !session.isTimeUp
                {
                    Button(action: undoAction) {
                        ViewThatFits(in: .horizontal) {
                            Label("Undo last swipe", systemImage: "arrow.uturn.backward").fixedSize()
                            Image(systemName: "arrow.uturn.backward")
                        }
                    }
                    .accessibilityLabel("Undo last swipe")
                    .photoControlStyle()
                }
                if choices.count > 1 {
                    Menu {
                        ForEach(choices.dropFirst(), id: \.self) { choice in
                            optionButton(for: choice)
                        }
                    } label: {
                        Label("More actions", systemImage: "ellipsis")
                            .labelStyle(.iconOnly)
                            .frame(width: 44, height: 44)
                            .photoGlass(in: .circle, isInteractive: true)
                    }
                    .accessibilityIdentifier("swipe-finish-more")
                }
            }
            .controlSize(.large)
        }
    }

    @ViewBuilder
    private func optionButton(for option: Option) -> some View {
        switch option {
        case .review:
            Button("Review trash", systemImage: "trash", action: navigation.showReview)
        case .quick(let count):
            Button("Next \(count) photos", systemImage: "bolt.fill", action: library.startQuick)
        case .timed:
            Button("Another minute", systemImage: "timer") {
                library.startTimedSession(session.ids.filter { !session.isReviewed($0) })
            }
        case .collection:
            Button("Change collection", systemImage: "line.3.horizontal.decrease", action: chooseSessionAction)
        case .history:
            Button("Decision history", systemImage: "clock.arrow.circlepath", action: openHistoryAction)
        case .restart:
            Button("Start over", systemImage: "arrow.clockwise", action: library.startOver)
        }
    }
}
