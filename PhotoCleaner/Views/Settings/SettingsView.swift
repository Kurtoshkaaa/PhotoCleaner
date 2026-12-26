import StoreKit
import SwiftUI

struct SettingsView: View {

    /*
     MARK: - Properties
     */

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.cleanerTheme) private var theme
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @StateObject private var viewModel = SettingsViewModel()
    @AppStorage("homeBlockOrder") private var order = ""
    @State private var isManagingSubscriptions = false
    @State private var isTourPresented = false
    @State private var sheet: SettingsDestination?
    @State private var query = ""

    private var search: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var shouldDisplayPro: Bool {
        SubscriptionConfiguration.isPaywallEnabled && (search.isEmpty ||
            SettingsDestination.getMatch(["PhotoCleaner Pro", "Subscriptions", "View plans", "Restore Purchases"],
                                         query: search) != nil)
    }

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if shouldDisplayPro {
                        SettingsProCard(openSubscriptionAction: openSubscription)
                    }

                    /*
                     */

                    let personal = SettingsDestination.personalization.filter { $0.matches(search) }
                    let cleanup = SettingsDestination.cleanup.filter { $0.matches(search) }
                    let privacy = SettingsDestination.privacyOptions.filter { $0.matches(search) }
                    let about = SettingsDestination.about.filter { $0.matches(search) }
                    if
                        !shouldDisplayPro,
                        personal.isEmpty,
                        cleanup.isEmpty,
                        privacy.isEmpty,
                        about.isEmpty
                    {
                        ContentUnavailableView.search(text: search)
                    }
                    group("Personalization", entries: personal)
                    group("Smart Clean", entries: cleanup)
                    group("Privacy", entries: privacy)
                    group("Support & about", entries: about)

                    /*
                     */

                    if search.isEmpty {
                        Text("PhotoCleaner · Version \(viewModel.applicationVersionTitle)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .background { PhotoCleanerBackground() }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") { dismiss() }
                        .labelStyle(.iconOnly)
                        .tint(theme.color)
                }
            }
            .sheet(item: $sheet) { selection in
                switch selection {
                case .home: HomeEditor(order: $order)
                case .rules: SavedRulesView()
                case .habits: HabitSuggestionsView()
                default: EmptyView()
                }
            }
            .fullScreenCover(isPresented: $isTourPresented) {
                OnboardingView(isReplay: true)
            }
            .manageSubscriptionsSheet(isPresented: $isManagingSubscriptions)
            .onChange(of: isManagingSubscriptions) {
                if !isManagingSubscriptions {
                    Task { await subscriptions.checkAccess() }
                }
            }
            .alert("Contact support", isPresented: $viewModel.isMailUnavailable) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Mail isn’t set up on this device. Email us at \(viewModel.supportEmail).")
            }
            .onChange(of: scenePhase, initial: true) {
                viewModel.setupPhotoAccessTitle()
            }
        }
        .environmentObject(viewModel)
    }

    @ViewBuilder
    private func group(_ title: LocalizedStringKey, entries: [SettingsDestination]) -> some View {
        if !entries.isEmpty {
            SettingsGlassGroup(title: title) {
                ForEach(entries) { entry in
                    if entry != entries.first { SettingsDivider() }
                    link(entry)
                }
            }
        }
    }

    @ViewBuilder
    private func link(_ entry: SettingsDestination) -> some View {
        let details = entry.getDetail(search) ?? (entry == .appearance ? theme.name : nil)
        let row = SettingsRow(symbol: entry.icon.symbol, color: entry.icon.tint, title: entry.title,
                              value: details, accessory: [.terms, .policy].contains(entry) ? "arrow.up.right" : "chevron.right")
        switch entry {
        case .home, .rules, .habits:
            Button { sheet = entry } label: { row }
        case .tour:
            Button { isTourPresented = true } label: { row }
                .accessibilityIdentifier("settings-tour")
        case .support:
            Button(action: viewModel.showSupportMail) { row }
        case .share:
            ShareLink(item: viewModel.shareTitle) { row }
        case .terms, .policy:
            Link(destination: entry == .terms ? ReleaseConfiguration.terms : ReleaseConfiguration.privacy) { row }
        default:
            NavigationLink {
                destination(entry)
            } label: {
                row
            }
            .accessibilityIdentifier("settings-\(entry.rawValue)")
        }
    }

    @ViewBuilder
    private func destination(_ entry: SettingsDestination) -> some View {
        if entry == .protection {
            ProtectionView()
        } else {
            ScrollView {
                VStack(spacing: 20) {
                    switch entry {
                    case .appearance: SettingsAppearanceView()
                    case .icon: SettingsIconView()
                    default: SettingsReviewPreferences(section: entry)
                    }
                }
                .padding(20)
            }
            .scrollIndicators(.hidden)
            .background { PhotoCleanerBackground() }
            .navigationTitle(entry.title)
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    /*
     MARK: - Actions
     */

    private func openSubscription() {
        if subscriptions.access == .subscribed {
            isManagingSubscriptions = true
        } else {
            dismiss()
            subscriptions.showPlans()
        }
    }
}

#Preview {
    SettingsView()
        .environmentObject(PhotosLibraryViewModel())
        .environmentObject(SubscriptionStore())
}
