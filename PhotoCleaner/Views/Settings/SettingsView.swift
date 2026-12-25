//
//  SettingsView.swift
//  PhotoCleaner
//
//  Created by Alexey Kurto on 25.09.25.
//

import StoreKit
import SwiftUI

struct SettingsView: View {

    /*
     MARK: - Properties
     */

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    @EnvironmentObject private var subscriptions: SubscriptionStore
    @State private var isManagingSubscriptions = false
    @State private var isTourPresented = false

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @AppStorage("cleanerTheme") private var theme = CleanerTheme.purple
    @State private var icon = UIApplication.shared.alternateIconName ?? CleanerTheme.purple.rawValue
    @State private var messageIcon: String?
    @State private var isChangingIcon = false

    @StateObject
    private var viewModel = SettingsViewModel()

    @AppStorage(WidgetSnapshot.memoryKey) private var isMemoryWidgetEnabled = false
    @AppStorage(PhotoGlassPreferences.key) private var isGlassEnabled = true
    @Environment(\.accessibilityReduceTransparency) private var isTransparencyReduced

    @AppStorage("photoCleanerAskBeforeDeletingMarkedPhotos")
    private var shouldConfirmDelete: Bool = true

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if SubscriptionConfiguration.isPaywallEnabled {
                        SettingsProCard(openSubscriptionAction: openSubscription)
                    }

                    /*
                     */

                    Appearance
                    Photos
                    SettingsReviewPreferences()
                        .environmentObject(viewModel)
                    About
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 24)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background { PhotoCleanerBackground() }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") { dismiss() }
                        .labelStyle(.iconOnly)
                        .tint(theme.color)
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
            .alert("Couldn’t change the icon", isPresented: Binding(
                get: { messageIcon != nil },
                set: { if !$0 { messageIcon = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(messageIcon ?? "")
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
    }

    @ViewBuilder
    private var Appearance: some View {
        SettingsGlassGroup(title: "Appearance") {
            SettingsAppearancePicker()
            SettingsDivider()
            SettingsThemePicker(theme: $theme)

            if UIApplication.shared.supportsAlternateIcons {
                SettingsDivider()
                SettingsIconPicker(icon: icon, changeIconAction: changeIcon)
                    .disabled(isChangingIcon)
            }

            SettingsDivider()
            SettingsToggle(symbol: "square.2.layers.3d", color: .cyan, title: "Liquid Glass",
                           detail: isTransparencyReduced ? "Reduce Transparency is on. Turn it off in Accessibility to see glass effects." : nil,
                           isOn: $isGlassEnabled)
        }
    }

    @ViewBuilder
    private var Photos: some View {
        SettingsGlassGroup(title: "Photos") {
            Button(action: viewModel.openApplicationSettings) {
                SettingsRow(symbol: "photo.on.rectangle.angled", color: .blue, title: "Photo access",
                            value: viewModel.photoAccessTitle, accessory: "arrow.up.right")
            }

            SettingsDivider()
            NavigationLink {
                ProtectionView()
            } label: {
                SettingsRow(symbol: "checkmark.shield.fill", color: .teal, title: "Protection", value: "", accessory: "chevron.right")
            }
            SettingsDivider()
            SettingsToggle(symbol: "heart.fill", color: PhotoCleanerStyle.pink, title: "Protect favorites",
                           detail: "Skip favorites in Swipe and Review.", isOn: $library.isProtectingFavorites)

            SettingsDivider()
            SettingsToggle(symbol: "photo.on.rectangle", color: .purple, title: "Photos in the Memories widget",
                           detail: "Show a photo from this day on the Home Screen.", isOn: $isMemoryWidgetEnabled)
                .onChange(of: isMemoryWidgetEnabled) { library.updateMemoryWidget() }
            SettingsDivider()
            SettingsToggle(symbol: "trash.fill", color: .orange, title: "Confirm deletion", isOn: $shouldConfirmDelete)

            SettingsDivider()
            SettingsToggle(symbol: "icloud.and.arrow.down.fill", color: .blue, title: "Scan iCloud originals",
                           detail: "Allow scans to download missing originals. This can use mobile data and storage.",
                           isOn: $library.isCloudScanEnabled)
        }
    }

    @ViewBuilder
    private var About: some View {
        VStack(spacing: 16) {
            SettingsGlassGroup(title: "Support & about") {
                Button { isTourPresented = true } label: {
                    SettingsRow(symbol: "play.rectangle.fill", color: theme.color, title: "Feature tour")
                }
                .accessibilityIdentifier("settings-tour")

                SettingsDivider()
                Button(action: viewModel.showSupportMail) {
                    SettingsRow(symbol: "envelope.fill", color: .teal, title: "Support")
                }

                SettingsDivider()
                ShareLink(item: viewModel.shareTitle) {
                    SettingsRow(symbol: "square.and.arrow.up", color: .blue, title: "Share the app")
                }

                SettingsDivider()
                Button { viewModel.openURL(urlString: ReleaseConfiguration.terms.absoluteString) } label: {
                    SettingsRow(symbol: "doc.text.fill", color: .indigo, title: "Terms of Use", accessory: "arrow.up.right")
                }

                SettingsDivider()
                Button { viewModel.openURL(urlString: ReleaseConfiguration.privacy.absoluteString) } label: {
                    SettingsRow(symbol: "hand.raised.fill", color: .purple, title: "Privacy Policy", accessory: "arrow.up.right")
                }
            }

            Text("PhotoCleaner · Version \(viewModel.applicationVersionTitle)")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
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

    private func changeIcon(_ choice: CleanerTheme) {
        guard
            !isChangingIcon,
            icon != choice.rawValue
        else { return }

        isChangingIcon = true
        Task {
            defer { isChangingIcon = false }
            do {
                try await UIApplication.shared.setAlternateIconName(choice == .purple ? nil : choice.rawValue)
                icon = choice.rawValue
            } catch {
                messageIcon = error.localizedDescription
            }
        }
    }
}

#Preview {
    SettingsView()
        .environmentObject(PhotosLibraryViewModel())
        .environmentObject(SubscriptionStore())
}
