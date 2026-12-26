import SwiftUI

struct RootView: View {

    /*
     MARK: - Properties
     */

    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @AppStorage("swipeHaptic") private var haptic = SwipeHaptic.medium
    @AppStorage("widgetRoute") private var widgetRoute = ""
    @AppStorage(AppPrivacy.lockKey) private var isLocked = false
    @State private var needsUnlock = UserDefaults.standard.bool(forKey: AppPrivacy.lockKey)
    @AppStorage(FirstReviewView.key) private var isPlanPending = false
    @State private var planPreview: SmartCleanPlan?
    @State private var flying: PhotoItem?
    @StateObject private var viewModel = RootViewModel()
    @StateObject private var library = PhotosLibraryViewModel()
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.scenePhase) private var scenePhase

    /*
     MARK: - Body
     */

    var body: some View {
        ZStack {
            if isLocked && needsUnlock {
                PrivacyGate(needsUnlock: $needsUnlock)
            } else {
                GateContent
            }
        }
        .onChange(of: scenePhase, initial: true) {
            switch scenePhase {
            case .active:
                Task { await subscriptions.activate() }
            case .background:
                needsUnlock = isLocked
                planPreview = nil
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
    private var GateContent: some View {
        switch subscriptions.access {
        case .checking:
            ZStack {
                PhotoCleanerBackground()
                ProgressView("Checking subscription…")
            }
        case .locked:
            if isPlanPending {
                FirstReviewView { plan in
                    planPreview = plan
                    isPlanPending = false
                }
            } else {
                SubscriptionView(firstPlan: planPreview)
            }
        case .subscribed, .temporary, .disabled:
            ApplicationContent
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

            Tab("Swipe", systemImage: viewModel.sectionSelected == .swipe
                ? "rectangle.portrait.on.rectangle.portrait.angled.fill" : "rectangle.portrait.on.rectangle.portrait.angled", value: .swipe) {
                SwipeView()
            }

            Tab("Search", systemImage: "magnifyingglass", value: .search) {
                MediaSearchView()
            }

            Tab("Review", systemImage: library.session.idsMarked.isEmpty ? "trash" : "trash.circle.fill", value: .review) {
                ReviewView()
            }
            .badge(library.session.idsMarked.count)
        }
        .tabViewStyle(.tabBarOnly)
        .sensoryFeedback(.selection, trigger: viewModel.sectionSelected) { _, _ in haptic != .off }
        .animation(isMotionReduced ? nil : .snappy(duration: 0.25), value: library.session.idsMarked.count)
        .overlay {
            if let flying {
                TrashFlight(photo: flying)
                    .id(flying.id)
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

            flying = library.session.idsHistory.last.flatMap(library.getItem)
        }
        .overlay(alignment: .top) {
            if let message = library.notice {
                Label(message, systemImage: "checkmark.circle.fill")
                    .font(.subheadline.bold())
                    .padding(.horizontal, 18).padding(.vertical, 14)
                    .photoGlass(in: .capsule)
                    .allowsHitTesting(false)
                    .transition(isMotionReduced ? .opacity : .move(edge: .top).combined(with: .opacity))
                    .onAppear { AccessibilityNotification.Announcement(message).post() }
            }
        }
        .onChange(of: library.session.progress.level) { before, after in
            if before < after && !library.isLoading { library.showNotice(String(localized: "Level \(after)")) }
        }
        .animation(isMotionReduced ? nil : .snappy, value: library.notice)
        .task(id: flying?.id) {
            if flying != nil {
                try? await Task.sleep(for: .milliseconds(440))
                if !Task.isCancelled { flying = nil }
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
        .onAppear {
            isPlanPending = false
            planPreview = nil
            library.refresh()
        }
        .onChange(of: widgetRoute, initial: true) { openWidget() }
        .onChange(of: library.isLoading) {
            openWidget()
            if !library.isLoading { ReviewReminder.sync(library.session.later) }
        }
        .onChange(of: library.session.later) {
            if !library.isLoading { ReviewReminder.sync(library.session.later) }
        }
        .onChange(of: scenePhase) {
            if scenePhase == .active { library.refresh() }
        }
    }
    /*
     MARK: - Actions
     */

    private func openWidget() {
        guard
            !widgetRoute.isEmpty,
            !library.isLoading,
            subscriptions.access.canOpen
        else { return }

        viewModel.isSettingsPresented = false
        if widgetRoute == "quick" && !library.session.nextQuick.isEmpty {
            library.startQuick()
            viewModel.showSwipe()
        } else {
            viewModel.sectionSelected = .home
            viewModel.destination = widgetRoute
        }
        widgetRoute = ""
    }
}

private struct TrashFlight: View {

    /*
     MARK: - Properties
     */

    let photo: PhotoItem
    @State private var hasArrived = false

    /*
     MARK: - Body
     */

    var body: some View {
        GeometryReader { geometry in
            PhotoImage(photo: photo, style: .thumbnail)
                .frame(width: 66, height: 80)
                .clipShape(.rect(cornerRadius: 16))
                .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(.white, lineWidth: 2) }
                .rotationEffect(.degrees(hasArrived ? 16 : -9))
                .scaleEffect(hasArrived ? 0.45 : 1)
                .opacity(hasArrived ? 0 : 1)
                .position(x: geometry.size.width * (hasArrived ? 0.88 : 0.23),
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
