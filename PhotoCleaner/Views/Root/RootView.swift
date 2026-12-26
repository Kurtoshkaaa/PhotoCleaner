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
    @AppStorage(AppPrivacy.reviewKey) private var isPrivateReview = false
    @AppStorage(AppPrivacy.collectionKey) private var isCollectionLocked = false
    private let mediaAccess = ProtectedMediaAccess.shared
    @State private var needsUnlock = UserDefaults.standard.bool(forKey: AppPrivacy.lockKey)
    @AppStorage(FirstReviewView.key) private var isPlanPending = false
    @State private var planPreview: SmartCleanPlan?
    @State private var isActivationVisible = false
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
        .overlay(alignment: .top) {
            if
                isActivationVisible,
                subscriptions.access == .subscribed,
                !needsUnlock
            {
                Activation
            }
        }
        .onChange(of: subscriptions.access) { previous, current in
            withAnimation(isMotionReduced ? nil : .snappy) {
                isActivationVisible = previous == .locked && current == .subscribed
            }
        }
        .environment(\.isPrivateReview, isPrivateReview)
        .environment(\.isProtectionLocked, isCollectionLocked && !mediaAccess.isUnlocked)
        .environment(\.protectionIDs, library.catalog.idsProtected)
        .environment(\.shouldLockFavorites, library.isProtectingFavorites)
        .onChange(of: isPrivateReview) {
            AdaptivePalette.shared.reset()
            WidgetSnapshot.refreshPrivacy()
            library.updateMemoryWidget()
            if isPrivateReview {
                mediaAccess.lock()
                Task { await CleaningActivity.clearInterrupted() }
            } else {
                library.updateWidgetGoal()
                library.refresh()
            }
        }
        .onChange(of: isCollectionLocked) {
            WidgetSnapshot.refreshPrivacy()
            library.updateMemoryWidget()
        }
        .onChange(of: theme, initial: true) { WidgetSnapshot.refreshPrivacy() }
        .onChange(of: scenePhase, initial: true) {
            switch scenePhase {
            case .active:
                Task { await subscriptions.activate() }
            case .background:
                mediaAccess.lock()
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
    private var Activation: some View {
        Label("PhotoCleaner Pro is active", systemImage: "checkmark.seal.fill")
            .font(.headline.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .photoGlass(in: .capsule, tint: theme.color)
            .padding()
            .transition(isMotionReduced ? .opacity : .scale(scale: 0.85).combined(with: .opacity))
            .allowsHitTesting(false)
            .task {
                AccessibilityNotification.Announcement(String(localized: "PhotoCleaner Pro is active")).post()
                try? await Task.sleep(for: .seconds(2))
                guard
                    !Task.isCancelled
                else { return }

                withAnimation(isMotionReduced ? nil : .easeOut) {
                    isActivationVisible = false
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
                .environmentObject(viewModel)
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
