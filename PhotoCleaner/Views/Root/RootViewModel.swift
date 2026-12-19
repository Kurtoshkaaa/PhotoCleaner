import Combine

@MainActor
final class RootViewModel: ObservableObject {

    /*
     MARK: - Properties
     */

    enum Section {
        case home, library, swipe, review
    }

    @Published var sectionSelected: Section = .home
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
