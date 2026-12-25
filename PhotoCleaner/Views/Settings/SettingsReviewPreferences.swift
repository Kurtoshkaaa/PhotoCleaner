import SwiftUI

struct SettingsReviewPreferences: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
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
        SettingsGlassGroup(title: "Swiping") {
            SettingsToggle(symbol: "arrow.left.arrow.right", color: .purple, title: "Reverse swipes",
                           detail: isSwipeReversed ? "Left to keep, right for trash." : "Right to keep, left for trash.",
                           isOn: $isSwipeReversed)
            SettingsDivider()
            SwipeControls()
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

        /*
         */

        SettingsGlassGroup(title: "Daily progress") {
            countPicker("Daily goal", symbol: "target", color: .pink,
                        values: [5, 10, 20, 30, 50, 100], selection: $dailyGoal)
                .onChange(of: dailyGoal) { library.updateWidgetGoal() }
            SettingsDivider()
            SettingsReminder()
        }

        SettingsGlassGroup(title: "Privacy") {
            PrivacyControls()
            SettingsDivider()
            NavigationLink {
                TextSearchSettings()
            } label: {
                SettingsRow(symbol: "text.viewfinder", color: .mint, title: "Search inside photos")
            }
            SettingsDivider()
            SettingsToggle(symbol: "chart.bar.fill", color: .teal, title: "Local usage stats",
                           detail: "Count onboarding and subscription events only on this device. Turn off to erase.",
                           isOn: $isMetricsEnabled)
                .onChange(of: isMetricsEnabled) {
                    if !isMetricsEnabled { ProductMetrics.clear() }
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

    /*
     MARK: - Body
     */

    var body: some View {
        List {
            Section("Onboarding") {
                row("Started", .onboardingStarted)
                row("Completed", .onboardingCompleted)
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
    private func row(_ title: LocalizedStringKey, _ event: ProductMetrics.Event) -> some View {
        LabeledContent(title, value: counts[event.rawValue, default: 0], format: .number)
    }
}
