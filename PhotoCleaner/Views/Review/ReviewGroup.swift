import Foundation

enum ReviewGroup: String, CaseIterable {
    case copies = "Duplicates"
    case screenshots = "Screenshots"
    case videos = "Videos"
    case photos = "Photos"

    /*
     MARK: - Helpers
     */

    static func sections(_ items: [PhotoItem], copies: Set<String>, bySize: Bool) -> [MediaSection] {
        let grouped = Dictionary(grouping: items) { item -> Self in
            if copies.contains(item.id) { return .copies }
            if item.isScreenshot { return .screenshots }
            return item.isVideo ? .videos : .photos
        }
        return allCases.compactMap { kind in
            guard
                var group = grouped[kind]
            else { return nil }

            if bySize { group.sort { ($0.bytes ?? 0) > ($1.bytes ?? 0) } }
            let name = String(localized: String.LocalizationValue(kind.rawValue))
            return MediaSection(id: kind.rawValue, title: "\(name) · \(MediaVolume(group).title)", items: group)
        }
    }
}
