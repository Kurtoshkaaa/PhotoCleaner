//
//  PhotoCleanerApp.swift
//  PhotoCleaner
//
//  Created by Alexey Kurto on 24.09.25.
//

import SwiftUI
import UserNotifications

@main
struct PhotoCleanerApp: App {
    
    /*
     MARK: - Properties
     */
    
    @StateObject
    private var viewModel = PhotoCleanerAppViewModel()

    @StateObject private var subscriptions = SubscriptionStore()
    @Environment(\.scenePhase) private var scenePhase
    
    /*
     MARK: - Init
     */

    init() {
        UNUserNotificationCenter.current().delegate = CleanerNotifications.shared
    }

    /*
     MARK: - Body
     */
    
    var body: some Scene {
        WindowGroup {
            ZStack {
                switch viewModel.state {
                case .loading:
                    SplashView(startAction: viewModel.startIfReady)
                        .zIndex(1)
                        .transition(.opacity.animation(.easeInOut(duration: 0.3)))
                case .onboarding:
                    OnboardingView()
                        .task { subscriptions.prepareOptions() }
                case .main:
                    RootView()
                        .environmentObject(viewModel)
                }
            }
            .background(PhotoCleanerStyle.background.ignoresSafeArea())
            .environmentObject(subscriptions)
            .modifier(PhotoGlassPreferences())
            .modifier(SwitcherPrivacy())
            .scrollIndicators(.hidden)
            .task { await CleaningActivity.clearInterrupted() }
            .onChange(of: scenePhase, initial: true) {
                if scenePhase == .active { ProductMetrics.visit() }
            }
            .onOpenURL { url in
                if
                    url.scheme == "photocleaner-kurto",
                    let route = url.host,
                    ["quick", "calendar", "challenge", "daily", "storage", "week", "memories", "streak", "new", "battle", "rules", "compress"].contains(route)
                {
                    UserDefaults.standard.set(route, forKey: "widgetRoute")
                }
            }
            .task { await subscriptions.observeTransactions() }
            .task { await subscriptions.observeStatus() }
            .animation(
                .easeInOut(duration: 0.2),
                value: viewModel.state
            )
        }
    }
}
