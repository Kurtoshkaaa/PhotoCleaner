import SwiftUI

enum HomeTool: String, Identifiable, CaseIterable {

    /*
     MARK: - Properties
     */

    case battle, duplicates, similar, blurry, large, modes, new, deferred
    case albums, events, wrapped, compress, videos, allVideos, live
    case rules, screenshots, oldScreens, screenshotTimeline, textIndex, habits, storage, safeShare, protection

    static let pinsKey = "homeToolPins"
    static let pinLimit = 4
    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .battle: "Photo Battles"
        case .duplicates: "Duplicates"
        case .similar: "Similar photos"
        case .blurry: "Blurry photos"
        case .large: "Large videos"
        case .modes: "Swipe modes"
        case .new: "Only new"
        case .deferred: "Review later"
        case .albums: "Magic albums"
        case .events: "Events & trips"
        case .wrapped: "Monthly recap"
        case .compress: "Compress"
        case .videos: "Compare videos"
        case .allVideos: "All videos"
        case .live: "Live Photos"
        case .rules: "Smart Rules"
        case .screenshots: "Screenshots"
        case .oldScreens: "Old screenshots"
        case .screenshotTimeline: "Screenshot timeline"
        case .textIndex: "Search inside photos"
        case .habits: "Cleanup habits"
        case .storage: "Storage insights"
        case .safeShare: "Safe Share"
        case .protection: "Protection"
        }
    }

    var symbol: String {
        switch self {
        case .battle: "trophy.fill"
        case .duplicates: "square.on.square.fill"
        case .similar: "photo.stack.fill"
        case .blurry: "camera.filters"
        case .large: "video.fill"
        case .modes: "rectangle.portrait.on.rectangle.portrait"
        case .new: "photo.badge.plus"
        case .deferred: "clock.badge"
        case .albums: "sparkles.rectangle.stack.fill"
        case .events: "map.fill"
        case .wrapped: "chart.bar.xaxis"
        case .compress: "arrow.down.right.and.arrow.up.left"
        case .videos: "film.stack.fill"
        case .allVideos: "play.rectangle.fill"
        case .live: "livephoto"
        case .rules: "slider.horizontal.3"
        case .screenshots: "camera.viewfinder"
        case .oldScreens: "clock.arrow.circlepath"
        case .screenshotTimeline: "calendar.badge.clock"
        case .textIndex: "text.viewfinder"
        case .habits: "wand.and.stars"
        case .storage: "internaldrive.fill"
        case .safeShare: "lock.shield.fill"
        case .protection: "checkmark.shield.fill"
        }
    }

    var color: Color {
        switch self {
        case .battle, .live, .screenshotTimeline, .deferred: .pink
        case .wrapped, .rules, .modes, .blurry: .indigo
        case .albums, .new, .similar, .habits: .purple
        case .events, .screenshots, .large, .oldScreens: .orange
        case .compress, .protection, .safeShare, .textIndex: .teal
        case .videos, .allVideos, .duplicates, .storage: .blue
        }
    }

    /*
     MARK: - Helpers
     */

    static func getPins(_ value: String, focus: CleanupFocus) -> [Self] {
        var pins: [Self] = []
        for key in value.split(separator: "|") {
            if
                let tool = Self(rawValue: String(key)),
                !pins.contains(tool)
            {
                pins.append(tool)
                if pins.count == pinLimit { break }
            }
        }
        if !pins.isEmpty { return pins }
        switch focus {
        case .space: return [.battle, .compress, .duplicates, .rules]
        case .similar: return [.similar, .duplicates, .blurry, .albums]
        case .videos: return [.compress, .videos, .storage, .safeShare]
        case .screenshots: return [.screenshotTimeline, .textIndex, .rules, .safeShare]
        case .organize: return [.new, .albums, .events, .modes]
        }
    }
}

enum ToolGroup: String, CaseIterable {

    /*
     MARK: - Properties
     */

    case clean, organize, compress, smart, privacy

    var title: LocalizedStringKey {
        switch self {
        case .clean: "Clean up"
        case .organize: "Organize"
        case .compress: "Compression"
        case .smart: "Smart tools"
        case .privacy: "Privacy"
        }
    }

    var tools: [HomeTool] {
        switch self {
        case .clean: [.battle, .duplicates, .similar, .blurry, .large, .modes, .new, .deferred]
        case .organize: [.albums, .events, .wrapped]
        case .compress: [.compress, .videos, .allVideos, .live]
        case .smart: [.rules, .screenshots, .oldScreens, .screenshotTimeline, .textIndex, .habits, .storage]
        case .privacy: [.safeShare, .protection]
        }
    }
}
