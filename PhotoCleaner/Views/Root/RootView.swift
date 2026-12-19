import SwiftUI
import Photos

struct RootView: View {

    /*
     MARK: - Properties
     */

    @StateObject private var viewModel = RootViewModel()
    @StateObject private var library = PhotosLibraryViewModel()
    @Environment(\.scenePhase) private var scenePhase

    /*
     MARK: - Body
     */

    var body: some View {
        TabView(selection: $viewModel.sectionSelected) {
            Tab("Library", systemImage: "square.grid.2x2.fill", value: RootViewModel.Section.library) {
                PhotosLibraryView()
            }

            Tab("Swipe", systemImage: "rectangle.portrait.on.rectangle.portrait.angled.fill", value: .swipe) {
                SwipeView()
            }

            Tab("Review", systemImage: "trash.fill", value: .review) {
                ReviewView()
            }
            .badge(library.session.idsMarked.count)
        }
        .environmentObject(viewModel)
        .environmentObject(library)
        .tint(PhotoCleanerStyle.lavender)
        .disabled(library.isDeleting)
        .sheet(isPresented: $viewModel.isSettingsPresented) {
            SettingsView()
                .presentationDragIndicator(.visible)
        }
        .onChange(of: library.status) {
            if
                library.status == .authorized || library.status == .limited
            {
                viewModel.trackingAuthorization.handleSessionReady()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            viewModel.trackingAuthorization.handleApplicationDidBecomeActive()
        }
        .onChange(of: scenePhase, initial: true) {
            if scenePhase == .active {
                library.refresh()
            } else if scenePhase == .background {
                viewModel.trackingAuthorization.handleApplicationDidEnterBackground()
                library.saveProgress(shouldDelay: false)
            }
        }
    }
}

#Preview {
    RootView()
}
