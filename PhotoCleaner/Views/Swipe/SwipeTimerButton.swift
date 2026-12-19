import SwiftUI

struct SwipeTimerButton: View {

    /*
     MARK: - Properties
     */

    let timerID: UUID
    let canRun: Bool
    @Binding var isPaused: Bool

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.cleanerTheme) private var theme
    @State private var deadline: ContinuousClock.Instant?

    private var shouldRun: Bool { canRun && scenePhase == .active && !isPaused }

    private var secondsLeft: Double {
        guard
            let deadline
        else { return library.session.timeRemaining ?? 0 }

        let parts = ContinuousClock.now.duration(to: deadline).components
        return max(0, Double(parts.seconds) + Double(parts.attoseconds) / 1e18)
    }

    /*
     MARK: - Body
     */

    var body: some View {
        Button {
            isPaused.toggle()
        } label: {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let seconds = Int(ceil(secondsLeft))
                let time = Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))

                HStack(spacing: 6) {
                    Image(systemName: isPaused ? "play.fill" : "pause.fill")
                    Text(time).monospacedDigit()
                }
                .font(.subheadline.bold())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(seconds > 10 ? theme.light : PhotoCleanerStyle.pink)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(isPaused ? "Resume timer" : "Pause timer")
                .accessibilityValue("\(seconds) seconds left")
            }
        }
        .photoControlStyle()
        .controlSize(.large)
        .onChange(of: shouldRun, initial: true) {
            if shouldRun {
                deadline = ContinuousClock.now.advanced(by: .seconds(library.session.timeRemaining ?? 0))
            } else {
                pause()
            }
        }
        .onDisappear(perform: pause)
        .task(id: deadline) { await expire() }
    }

    /*
     MARK: - Actions
     */

    private func pause() {
        guard
            deadline != nil,
            timerID == library.session.batch?.timerID
        else { return }

        library.updateTimeRemaining(secondsLeft)
        deadline = nil
        if scenePhase != .active {
            library.saveProgress(shouldDelay: false)
        }
    }

    private func expire() async {
        guard
            let deadline
        else { return }

        do {
            try await Task.sleep(until: deadline, clock: .continuous)
        } catch { return }

        guard
            !Task.isCancelled,
            timerID == library.session.batch?.timerID,
            deadline == self.deadline
        else { return }

        library.updateTimeRemaining(0)
    }
}
