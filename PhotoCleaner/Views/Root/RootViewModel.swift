import Combine

@MainActor
final class RootViewModel: ObservableObject {

    /*
     MARK: - Properties
     */

    enum Section {
        case home, library, swipe, search, review
    }

    @Published var sectionSelected: Section = .home
    @Published var destination = ""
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
