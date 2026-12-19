//
//  OnboardingState.swift
//  PhotoCleaner
//
//  Created by Alexey Kurto on 24.09.25.
//

import SwiftUI
import RealmSwift
import Combine
import Photos

enum OnboardingState: Int, CaseIterable {
    case welcome = 1,
         permissions,
         final
    
    var title: String {
        switch self {
        case .welcome:
            return "Keep the good ones"
        case .permissions:
            return "Choose your photos"
        case .final:
            return "Ready to swipe"
        }
    }

    var description: String {
        switch self {
        case .welcome:
            return "Swipe right to keep a photo or left to send it to the review list."
        case .permissions:
            return "Give PhotoCleaner access to your whole library or just the photos you want to sort."
        case .final:
            return "Changed your mind? Undo the last swipe or open Review to rescue a photo before deleting."
        }
    }

    var buttonTitle: String {
        switch self {
        case .welcome:
            return "Continue"
        case .permissions:
            return "Choose access"
        case .final:
            return SubscriptionConfiguration.isPaywallEnabled ? "Continue" : "Start swiping"
        }
    }
    
    var imageName: String {
        switch self {
        case .welcome:
            return "OnboardingImageStep1"
        case .permissions:
            return "OnboardingImageStep2"
        case .final:
            return "OnboardingImageStep3"
        }
    }
}

@MainActor
final class OnboardingViewModel: ObservableObject {
    
    /*
     MARK: - Properties
     */

    @Published private(set) var state: OnboardingState = .welcome
    @Published private(set) var isRequestingAccess = false

    /*
     MARK: - Actions
     */

    func updateState() {
        switch state {
        case .welcome:
            state = .permissions
        case .permissions:
            requestPhotoAccess()
        case .final:
            finishOnboarding()
        }
    }

    private func requestPhotoAccess() {
        guard
            !isRequestingAccess
        else { return }

        isRequestingAccess = true
        Task {
            let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            isRequestingAccess = false
            switch status {
            case .authorized, .limited:
                state = .final
            default:
                finishOnboarding()
            }
        }
    }

    private func finishOnboarding() {
        try? Settings.current.realm?.safeWrite {
            Settings.current.isOnboardingCompleted = true
        }
    }
}
