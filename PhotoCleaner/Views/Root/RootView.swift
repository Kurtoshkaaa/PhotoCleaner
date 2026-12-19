import SwiftUI

struct RootView: View {

    /*
     MARK: - Properties
     */

    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @State private var isFlying = false
    @StateObject private var viewModel = RootViewModel()
    @StateObject private var library = PhotosLibraryViewModel()
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.scenePhase) private var scenePhase

    /*
     MARK: - Body
     */

    var body: some View {
        ZStack {
            switch subscriptions.access {
            case .checking:
                ZStack {
                    PhotoCleanerBackground()
                    ProgressView("Checking subscription…")
                }
            case .locked:
                SubscriptionView()
            case .subscribed, .temporary, .disabled:
                ApplicationContent
            }
        }
        .onChange(of: scenePhase, initial: true) {
            switch scenePhase {
            case .active:
                Task { await subscriptions.activate() }
            case .background:
                if subscriptions.access.canOpen {
                    library.suspendScan()
                    library.saveProgress(shouldDelay: false)
                }
                subscriptions.enterBackground()
            default:
                break
            }
        }
    }

    @ViewBuilder
    private var ApplicationContent: some View {
        TabView(selection: $viewModel.sectionSelected) {
            Tab("Home", systemImage: "house.fill", value: RootViewModel.Section.home) {
                HomeView()
            }

            Tab("Library", systemImage: "square.grid.2x2.fill", value: .library) {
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
        .animation(isMotionReduced ? nil : .snappy(duration: 0.25), value: library.session.idsMarked.count)
        .overlay {
            if isFlying {
                TrashFlight()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .onChange(of: library.session.idsMarked.count) { previous, current in
            guard
                !isMotionReduced,
                viewModel.sectionSelected == .swipe,
                current == previous + 1
            else { return }

            isFlying = true
        }
        .task(id: isFlying) {
            if isFlying {
                try? await Task.sleep(for: .milliseconds(440))
                isFlying = false
            }
        }
        .environmentObject(viewModel)
        .environmentObject(library)
        .tint(theme.light)
        .disabled(library.isDeleting || library.isFavoriting)
        .alert("PhotoCleaner", isPresented: Binding(
            get: { library.messageError != nil },
            set: { if !$0 { library.messageError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(library.messageError ?? "")
        }
        .sheet(isPresented: $viewModel.isSettingsPresented) {
            SettingsView()
                .environmentObject(library)
                .presentationDragIndicator(.visible)
        }
        .onAppear { library.refresh() }
        .onChange(of: scenePhase) {
            if scenePhase == .active { library.refresh() }
        }
    }
}

private struct TrashFlight: View {

    /*
     MARK: - Properties
     */

    @State private var hasArrived = false

    /*
     MARK: - Body
     */

    var body: some View {
        GeometryReader { geometry in
            Image(systemName: "trash.fill")
                .font(.headline)
                .padding(11)
                .background(PhotoCleanerStyle.coral, in: .circle)
                .scaleEffect(hasArrived ? 0.45 : 1)
                .opacity(hasArrived ? 0 : 1)
                .position(x: geometry.size.width * (hasArrived ? 0.84 : 0.23),
                          y: hasArrived ? geometry.size.height - 28 : geometry.size.height * 0.85)
                .onAppear {
                    withAnimation(.easeIn(duration: 0.4)) { hasArrived = true }
                }
        }
    }
}

#Preview {
    RootView()
        .environmentObject(SubscriptionStore())
}
