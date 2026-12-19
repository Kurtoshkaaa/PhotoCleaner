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

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @AppStorage("cleanerTheme") private var theme = CleanerTheme.purple
    @State private var icon = UIApplication.shared.alternateIconName ?? CleanerTheme.purple.rawValue
    @State private var messageIcon: String?
    @State private var isChangingIcon = false

    @StateObject
    private var viewModel = SettingsViewModel()
    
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
                VStack(spacing: 24.0.scaled) {
                    if SubscriptionConfiguration.isPaywallEnabled {
                        SettingsGlassGroup {
                            SettingsActionRow(
                                icon: .system("crown.fill"),
                                title: "PhotoCleaner Pro",
                                trailingTitle: subscriptions.planActive?.title ?? "View plans",
                                action: openSubscription
                            )
                            if let summary = subscriptions.renewalSummary {
                                Text(summary)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.bottom, 14)
                            }
                        }
                    }

                    SettingsGlassGroup {
                        SettingsToggleRow(
                            icon: .system("square.2.layers.3d"),
                            title: "Liquid Glass",
                            isOn: $isGlassEnabled
                        )

                        if isTransparencyReduced {
                            Text("Reduce Transparency is on. PhotoCleaner will use solid controls until you turn it off in Accessibility.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.bottom, 14)
                        }
                        SettingsDivider()

                        Menu {
                            Picker("Theme", selection: $theme) {
                                ForEach(CleanerTheme.allCases) { option in
                                    Label(option.rawValue, systemImage: "circle.fill")
                                        .tint(option.color)
                                        .tag(option)
                                }
                            }
                        } label: {
                            SettingsRowContent(icon: .system("paintpalette.fill"), title: "Theme", trailingTitle: theme.rawValue, showsChevron: true)
                        }

                        if UIApplication.shared.supportsAlternateIcons {
                            SettingsDivider()
                            Menu {
                                ForEach(CleanerTheme.allCases) { option in
                                    Button(option.rawValue, systemImage: icon == option.rawValue ? "checkmark" : "app") {
                                        changeIcon(option)
                                    }
                                }
                            } label: {
                                SettingsRowContent(icon: .system("app.fill"), title: "App icon", trailingTitle: icon, showsChevron: true)
                            }
                            .disabled(isChangingIcon)
                        }
                    }

                    SettingsGlassGroup {
                        SettingsToggleRow(
                            icon: .system("heart.fill"),
                            title: "Protect favorites",
                            isOn: $library.isProtectingFavorites
                        )
                        Text("Skip favorites in Swipe and keep them out of Review.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.bottom, 14)
                    }

                    SettingsGlassGroup {
                        SettingsActionRow(
                            icon: .asset("SupportIcon"),
                            title: "Support",
                            action: {
                                viewModel.showSupportMail()
                            }
                        )
                        
                        SettingsDivider()
                        
                        ShareLink(item: viewModel.shareTitle) {
                            SettingsRowContent(
                                icon: .asset("ShareIcon"),
                                title: "Share the app",
                                trailingTitle: nil,
                                showsChevron: true
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    
                    SettingsGlassGroup {
                        SettingsActionRow(
                            icon: .system("photo.stack.fill"),
                            title: "Photo Access",
                            trailingTitle: viewModel.photoAccessTitle,
                            action: {
                                viewModel.openApplicationSettings()
                            }
                        )
                        
                        SettingsDivider()
                        
                        SettingsToggleRow(
                            icon: .system("trash.slash.fill"),
                            title: "Confirm deletion",
                            isOn: $shouldConfirmDelete
                        )
                    }
                    
                    SettingsGlassGroup {
                        SettingsActionRow(
                            icon: .asset("TermsIcon"),
                            title: "Terms of Use",
                            action: {
                                viewModel.openURL(urlString: "https://google.com")
                            }
                        )
                        
                        SettingsDivider()
                        
                        SettingsActionRow(
                            icon: .asset("PrivacyIcon"),
                            title: "Privacy Policy",
                            action: {
                                viewModel.openURL(urlString: "https://google.com")
                            }
                        )
                    }
                    
                    SettingsGlassGroup {
                        SettingsRowContent(
                            icon: .system("info.circle.fill"),
                            title: "App Version",
                            trailingTitle: viewModel.applicationVersionTitle,
                            showsChevron: false
                        )
                    }
                }
                .padding(.top, 8.0.scaled)
                .padding(.bottom, 34.0.scaled)
                .padding(.horizontal, 24.0.scaled)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background {
                PhotoCleanerBackground()
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: { dismiss() })
                }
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
            .onChange(of: scenePhase, initial: true) {
                viewModel.setupPhotoAccessTitle()
            }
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

private struct SettingsGlassGroup<Content: View>: View {
    
    /*
     MARK: - Properties
     */
    
    @ViewBuilder
    var content: Content
    
    /*
     MARK: - Body
     */
    
    var body: some View {
        VStack(spacing: 0.0) {
            content
        }
        .padding(.horizontal, 20.0.scaled)
        .photoGlass(in: .rect(cornerRadius: 20))
    }
}

private struct SettingsActionRow: View {
    
    /*
     MARK: - Properties
     */
    
    var icon: SettingsRowIcon
    var title: String
    var trailingTitle: String?
    var action: () -> Void
    
    /*
     MARK: - Body
     */
    
    var body: some View {
        Button(action: action) {
            SettingsRowContent(
                icon: icon,
                title: title,
                trailingTitle: trailingTitle,
                showsChevron: true
            )
        }
        .buttonStyle(.plain)
    }
}

private struct SettingsToggleRow: View {
    
    /*
     MARK: - Properties
     */
    
    var icon: SettingsRowIcon
    var title: String
    
    @Environment(\.cleanerTheme) private var theme
    @Binding
    var isOn: Bool
    
    /*
     MARK: - Body
     */
    
    var body: some View {
        HStack(spacing: 8.0.scaled) {
            SettingsRowIconView(icon: icon)
            
            Toggle(title, isOn: $isOn)
                .font(.body)
                .tint(theme.color)
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }
}

private struct SettingsRowContent: View {
    
    /*
     MARK: - Properties
     */
    
    var icon: SettingsRowIcon
    var title: String
    var trailingTitle: String?
    var showsChevron: Bool
    
    /*
     MARK: - Body
     */
    
    var body: some View {
        HStack(spacing: 8.0.scaled) {
            SettingsRowIconView(icon: icon)
            
            Text(title)
                .foregroundStyle(.color1)
                .font(.system(size: 17.0.scaled, weight: .regular))
            
            Spacer(minLength: 12.0.scaled)
            
            if let trailingTitle {
                Text(trailingTitle)
                    .foregroundStyle(.color1.opacity(0.58))
                    .font(.system(size: 13.0.scaled, weight: .medium))
                    .lineLimit(1)
            }
            
            if showsChevron {
                Image("ChevronIcon")
                    .resizable()
                    .foregroundStyle(.color1.opacity(0.45))
                    .frame(width: 24.0.scaled, height: 24.0.scaled)
            }
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }
}

private struct SettingsRowIconView: View {
    
    /*
     MARK: - Properties
     */
    
    var icon: SettingsRowIcon
    
    /*
     MARK: - Body
     */
    
    var body: some View {
        switch icon {
        case .asset(let name):
            Image(name)
                .resizable()
                .foregroundStyle(.color1)
                .frame(width: 24.0.scaled, height: 24.0.scaled)
        case .system(let name):
            Image(systemName: name)
                .foregroundStyle(.color1)
                .font(.system(size: 20.0.scaled, weight: .semibold))
                .frame(width: 24.0.scaled, height: 24.0.scaled)
        }
    }
}

private struct SettingsDivider: View {
    
    /*
     MARK: - Body
     */
    
    var body: some View {
        Rectangle()
            .fill(.color1.opacity(0.1))
            .frame(height: 1.0.scaled)
    }
}

private enum SettingsRowIcon {
    case asset(String),
         system(String)
}

#Preview {
    SettingsView()
        .environmentObject(PhotosLibraryViewModel())
        .environmentObject(SubscriptionStore())
}
