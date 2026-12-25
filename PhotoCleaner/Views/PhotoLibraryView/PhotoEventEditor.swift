import EventKit
import EventKitUI
import SwiftUI

struct PhotoEventEditor: UIViewControllerRepresentable {

    /*
     MARK: - Properties
     */

    let date: Date
    let closeAction: () -> Void

    /*
     MARK: - Body
     */

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let store = EKEventStore()
        let event = EKEvent(eventStore: store)
        event.title = String(localized: "Event from screenshot")
        event.startDate = date
        event.endDate = date.addingTimeInterval(3600)
        let editor = EKEventEditViewController()
        editor.eventStore = store
        editor.event = event
        editor.editViewDelegate = context.coordinator
        return editor
    }

    func updateUIViewController(_ controller: EKEventEditViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(closeAction: closeAction)
    }

    final class Coordinator: NSObject, EKEventEditViewDelegate {
        let closeAction: () -> Void

        init(closeAction: @escaping () -> Void) {
            self.closeAction = closeAction
        }

        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            closeAction()
        }
    }
}
