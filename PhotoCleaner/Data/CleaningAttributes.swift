import ActivityKit
import Foundation

nonisolated struct CleaningAttributes: ActivityAttributes {

    /*
     MARK: - Properties
     */

    struct ContentState: Codable, Hashable {
        var processed: Int
        var fraction: Double
        var bytes: Int64
        var seconds: Int?
        var isPaused: Bool
    }

    let isCompression: Bool
    let total: Int
}
