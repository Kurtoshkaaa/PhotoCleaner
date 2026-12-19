//
//  PhotoCleanerApp.swift
//  PhotoCleaner
//
//  Created by Alexey Kurto on 24.09.25.
//

import SwiftUI

@main
struct PhotoCleanerApp: App {
    
    /*
     MARK: - Properties
     */
    
    @StateObject
    private var viewModel = PhotoCleanerAppViewModel()
    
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
                case .main:
                    RootView()
                        .environmentObject(viewModel)
                }
            }
            .background(PhotoCleanerStyle.background.ignoresSafeArea())
            .modifier(PhotoGlassPreferences())
            .animation(
                .easeInOut(duration: 0.2),
                value: viewModel.state
            )
        }
    }
}
