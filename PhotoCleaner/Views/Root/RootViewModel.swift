import Combine

@MainActor
final class RootViewModel: ObservableObject {

    /*
     MARK: - Properties
     */

    enum Section {
        case library, swipe, review
    }

    let trackingAuthorization = TrackingAuthorization()

    @Published var sectionSelected: Section = .swipe
    @Published var isSettingsPresented = false

    /*
     MARK: - Actions
     */

    func showReview() {
        sectionSelected = .review
    }

    func showSwipe() {
        sectionSelected = .swipe
    }
}
