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
     MARK: -
     */
    
    @StateObject
    private var viewModel = PhotoCleanerAppViewModel()
    
    /*
     MARK: -
     */
    
    var body: some Scene {
        WindowGroup {
            Group {
                switch viewModel.state {
                case .loading:
                    SplashView()
                        .onAppear(perform: viewModel.process)
                case .onboarding:
                    OnboardingView()
                case .main:
                    RootView()
                        .environmentObject(viewModel)
                }
            }
            .modifier(PhotoGlassPreferences())
            .animation(
                .easeInOut(duration: 0.2),
                value: viewModel.state
            )
        }
    }
}
