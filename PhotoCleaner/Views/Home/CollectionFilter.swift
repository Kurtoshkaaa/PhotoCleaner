enum CollectionFilter: String, CaseIterable {
    case highlights = "Highlights"
    case photos = "Photos"
    case videos = "Videos"
    case text = "Text & codes"
    case all = "All collections"

    /*
     MARK: - Properties
     */

    var kinds: [CollectionKind] {
        switch self {
        case .highlights: [.similar, .duplicates, .screenshots, .large, .blurry, .largePhotos]
        case .photos: [.similar, .duplicates, .screenshots, .oldScreenshots, .largePhotos, .bursts, .blurry, .dark, .bright, .live, .older, .favorites]
        case .videos: [.large, .shortVideos, .recordings, .videos]
        case .text: [.documents, .receipts, .tickets, .codes, .memes]
        case .all: CollectionKind.allCases.filter { $0 != .photos && $0 != .memories }
        }
    }
}
