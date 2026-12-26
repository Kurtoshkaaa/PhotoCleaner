import SwiftUI

struct SettingsReviewPreferences: View {

    /*
     MARK: - Properties
     */

    let section: SettingsDestination
    @EnvironmentObject private var viewModel: SettingsViewModel
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @AppStorage(WidgetSnapshot.memoryKey) private var isMemoryWidgetEnabled = false
    @AppStorage(AppPrivacy.reviewKey) private var isPrivateReview = false
    @AppStorage(AppPrivacy.collectionKey) private var isCollectionLocked = false
    @AppStorage("photoCleanerAskBeforeDeletingMarkedPhotos") private var shouldConfirmDelete = true
    @AppStorage("swipeFilmstrip") private var isFilmstripEnabled = true
    @AppStorage("quickCleanCount") private var quickCleanCount = 20
    @AppStorage("dailyReviewGoal") private var dailyGoal = 20
    @AppStorage("swipeReversed") private var isSwipeReversed = false
    @AppStorage("swipeHaptic") private var haptic = "medium"
    @AppStorage(ProductMetrics.keyEnabled) private var isMetricsEnabled = true

    private let choicesHaptic = ["off", "light", "medium", "strong"]

    /*
     MARK: - Body
     */

    var body: some View {
        switch section {
        case .gestures: Gestures
        case .progress: Progress
        case .privacy: Privacy
        case .statistics: Statistics
        case .library: Library
        default: EmptyView()
        }
    }

    @ViewBuilder
    private var Gestures: some View {
        SwipePracticeCard()
        SettingsGlassGroup(title: "Swiping") {
            SettingsToggle(symbol: "arrow.left.arrow.right", color: .purple, title: "Reverse swipes",
                           detail: isSwipeReversed ? "Left to keep, right for trash." : "Right to keep, left for trash.",
                           isOn: $isSwipeReversed)
            SettingsDivider()
            SwipeControls()
            SettingsDivider()
            SettingsToggle(symbol: "film", color: .teal, title: "Decision filmstrip",
                           detail: "See past decisions and upcoming photos under the current card.",
                           isOn: $isFilmstripEnabled)
            SettingsDivider()
            Menu {
                Picker("Haptics", selection: $haptic) {
                    ForEach(choicesHaptic, id: \.self) { option in
                        Text(LocalizedStringKey(option.capitalized)).tag(option)
                    }
                }
            } label: {
                SettingsRow(symbol: "waveform", color: .indigo, title: "Haptics",
                            value: String(localized: String.LocalizationValue(haptic.capitalized)), accessory: "chevron.up.chevron.down")
            }
            SettingsDivider()
            countPicker("Quick Clean", symbol: "bolt.fill", color: .orange,
                        values: [10, 20, 30, 50], selection: $quickCleanCount)
        }
    }

    @ViewBuilder
    private var Progress: some View {
        SettingsGlassGroup(title: "Daily progress") {
            countPicker("Daily goal", symbol: "target", color: .pink,
                        values: [5, 10, 20, 30, 50, 100], selection: $dailyGoal)
                .onChange(of: dailyGoal) { library.updateWidgetGoal() }
            SettingsDivider()
            SettingsReminder()
        }
    }

    @ViewBuilder
    private var Library: some View {
        SettingsGlassGroup(title: "Photos") {
            SettingsToggle(symbol: "trash.fill", color: .orange, title: "Confirm deletion", isOn: $shouldConfirmDelete)
            SettingsDivider()
            SettingsToggle(symbol: "icloud.and.arrow.down.fill", color: .blue, title: "Scan iCloud originals",
                           detail: "Allow scans to download missing originals. This can use mobile data and storage.",
                           isOn: $library.isCloudScanEnabled)
        }
        ResourcePreferences()
    }

    @ViewBuilder
    private var Privacy: some View {
        SettingsGlassGroup(title: "Privacy") {
            PrivacyControls()
        }
        SettingsGlassGroup(title: "Photos") {
            Button(action: viewModel.openApplicationSettings) {
                SettingsRow(symbol: "photo.on.rectangle.angled", color: .blue, title: "Photo access",
                            value: viewModel.photoAccessTitle, accessory: "arrow.up.right")
            }
            SettingsDivider()
            SettingsToggle(symbol: "photo.on.rectangle", color: .purple, title: "Photos in the Memories widget",
                           detail: isPrivateReview || isCollectionLocked
                            ? "Photos are hidden while Private review or the protected photo lock is on."
                            : "Show a photo from this day on the Home Screen.",
                           isOn: isPrivateReview || isCollectionLocked ? .constant(false) : $isMemoryWidgetEnabled)
                .disabled(isPrivateReview || isCollectionLocked)
                .onChange(of: isMemoryWidgetEnabled) { library.updateMemoryWidget() }
            SettingsDivider()
            NavigationLink {
                TextSearchSettings()
            } label: {
                SettingsRow(symbol: "text.viewfinder", color: .mint, title: "Search inside photos")
            }
        }
    }

    @ViewBuilder
    private var Statistics: some View {
        SettingsGlassGroup(title: "Privacy") {
            SettingsToggle(symbol: "chart.bar.fill", color: .teal, title: "Local usage stats",
                           detail: "Track feature use and milestones on this device. Turn off to erase.",
                           isOn: $isMetricsEnabled)
                .onChange(of: isMetricsEnabled) {
                    if isMetricsEnabled { ProductMetrics.visit() } else { ProductMetrics.clear() }
                }
            if isMetricsEnabled {
                SettingsDivider()
                NavigationLink {
                    UsageSummary()
                } label: {
                    SettingsRow(symbol: "chart.pie.fill", color: .blue, title: "Usage summary")
                }
            }
        }
    }

    /*
     MARK: - Helpers
     */

    @ViewBuilder
    private func countPicker(
        _ title: LocalizedStringKey, symbol: String, color: Color, values: [Int], selection: Binding<Int>
    ) -> some View {
        Menu {
            Picker(title, selection: selection) {
                ForEach(values, id: \.self) { value in
                    Text(value, format: .number).tag(value)
                }
            }
        } label: {
            SettingsRow(symbol: symbol, color: color, title: title,
                        value: selection.wrappedValue.formatted(), accessory: "chevron.up.chevron.down")
        }
    }
}

private struct UsageSummary: View {

    /*
     MARK: - Properties
     */

    private let counts = ProductMetrics.counts()
    private var tools: [HomeTool] {
        counts.keys.filter { $0.hasPrefix("tool.") }
            .sorted { counts[$0, default: 0] > counts[$1, default: 0] }
            .compactMap { HomeTool(rawValue: String($0.dropFirst(5))) }
    }

    /*
     MARK: - Body
     */

    var body: some View {
        List {
            Section("Onboarding") {
                row("Started", .onboardingStarted)
                row("Completed", .onboardingCompleted)
            }
            Section("Your activity") {
                elapsed("First swipe", .firstSwipe)
                elapsed("First cleanup", .cleanupCompleted)
                row("Completed cleanups", .cleanupCompleted)
                row("Finished battles", .battleCompleted)
                row("Undos", .undo)
                row("Returned the next day", .returnDayOne)
                row("Returned on day 7", .returnDaySeven)
            }
            if !tools.isEmpty || counts["tool.visual"] != nil {
                Section("Most used tools") {
                    if let uses = counts["tool.visual"] {
                        LabeledContent("Find similar", value: uses, format: .number)
                    }
                    ForEach(tools, id: \.rawValue) { tool in
                        LabeledContent {
                            Text(counts["tool." + tool.rawValue, default: 0], format: .number)
                        } label: {
                            Label(tool.title, systemImage: tool.symbol).foregroundStyle(tool.color)
                        }
                    }
                }
            }
            Section("Subscriptions") {
                row("Paywall views", .paywallShown)
                row("Purchase attempts", .purchaseStarted)
                row("Confirmed at checkout", .purchaseVerified)
                row("Cancelled", .purchaseCancelled)
                row("Pending at checkout", .purchasePending)
                let visits = counts[ProductMetrics.Event.paywallShown.rawValue, default: 0]
                if visits > 0 {
                    let total = counts[ProductMetrics.Event.purchaseVerified.rawValue, default: 0]
                    LabeledContent("Purchases per view", value: Double(total) / Double(visits), format: .percent.precision(.fractionLength(1)))
                }
            }
        }
        .navigationTitle("Usage summary")
        .navigationBarTitleDisplayMode(.inline)
        .scrollContentBackground(.hidden)
        .background { PhotoCleanerBackground() }
    }

    @ViewBuilder
    private func elapsed(_ title: LocalizedStringKey, _ event: ProductMetrics.Event) -> some View {
        if let duration = counts["seconds." + event.rawValue] {
            LabeledContent(title, value: Duration.seconds(duration).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated)))
        }
    }

    @ViewBuilder
    private func row(_ title: LocalizedStringKey, _ event: ProductMetrics.Event) -> some View {
        LabeledContent(title, value: counts[event.rawValue, default: 0], format: .number)
    }
}
