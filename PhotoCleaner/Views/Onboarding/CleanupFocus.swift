import SwiftUI

enum CleanupFocus: String, CaseIterable, Identifiable {

    /*
     MARK: - Properties
     */

    case space, similar, videos, screenshots, organize

    static let key = "cleanupFocus"
    static var saved: Self {
        Self(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .space
    }

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .space: "I need more space"
        case .similar: "Too many similar photos"
        case .videos: "Videos take up too much space"
        case .screenshots: "Screenshots are piling up"
        case .organize: "I want a tidy library"
        }
    }

    var symbol: String {
        switch self {
        case .space: "internaldrive.fill"
        case .similar: "photo.stack.fill"
        case .videos: "video.fill"
        case .screenshots: "viewfinder"
        case .organize: "sparkles"
        }
    }

    var tint: Color {
        switch self {
        case .space: .indigo
        case .similar: .pink
        case .videos: .blue
        case .screenshots: .orange
        case .organize: .teal
        }
    }

    var steps: [OnboardingState] {
        let demos: [OnboardingState] = switch self {
        case .space: [.smartClean, .swiping, .compression]
        case .similar: [.battle, .swiping, .smartClean]
        case .videos: [.compression, .smartClean, .swiping]
        case .screenshots: [.screenshots, .swiping, .smartClean]
        case .organize: [.swiping, .smartClean, .compression]
        }
        return [.goal] + demos + [.permissions]
    }

    var benefits: [Benefit] {
        switch self {
        case .space:
            [.findCopies, .swipe, .compress]
        case .similar:
            [.battle, .findCopies, .protect]
        case .videos:
            [.findVideos, .compare, .compress]
        case .screenshots:
            [.sort, .read, .protect]
        case .organize:
            [.swipe, .new, .protect]
        }
    }

    enum Benefit: String {
        case findCopies = "Find duplicates and similar shots"
        case swipe = "Sort photos with unlimited swipes"
        case compress = "Compress photos and videos"
        case battle = "Pick your best shot in Photo Battles"
        case protect = "Protect favorites and albums"
        case sort = "Group screenshots by topic"
        case read = "Copy text and open links"
        case findVideos = "Find the largest videos"
        case compare = "Compare clips and trim a copy"
        case new = "Review only new arrivals"

        var symbol: String {
            switch self {
            case .findCopies: "square.on.square"
            case .swipe: "rectangle.stack.fill"
            case .compress: "arrow.down.right.and.arrow.up.left"
            case .battle: "rectangle.split.2x1.fill"
            case .protect: "heart.fill"
            case .sort: "viewfinder"
            case .read: "text.viewfinder"
            case .findVideos: "video.fill"
            case .compare: "scissors"
            case .new: "photo.badge.plus"
            }
        }
    }
}
