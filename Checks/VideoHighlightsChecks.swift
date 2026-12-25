import Foundation

@main
struct VideoHighlightsChecks {

    /*
     MARK: - Actions
     */

    static func main() {
        let dark = [UInt8](repeating: 6, count: 32)
        let light = [UInt8](repeating: 200, count: 32)
        let mid = [UInt8](repeating: 110, count: 32)
        let clip = VideoHighlights(samples: [dark, dark, mid, light, mid, light, light, light], duration: 8)
        precondition(clip.sections.count == 2 && clip.trim == 2..<5)
        precondition(clip.sections.first?.kind == .dark && clip.sections.last?.kind == .still)
        let empty = VideoHighlights(samples: [dark, [], dark], duration: 1)
        precondition(empty.sections.isEmpty && !empty.isAccidental)
        let pocket = VideoHighlights(samples: [dark, dark, dark], duration: 2)
        precondition(pocket.trim == nil && pocket.isAccidental)
        let normal = VideoHighlights(samples: [light, mid, light, mid, light], duration: 10)
        precondition(normal.sections.isEmpty && !normal.isAccidental && normal.trim == nil)
        print("Video highlight checks passed")
    }
}
