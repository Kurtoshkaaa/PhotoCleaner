import Foundation

enum ReleaseConfiguration {

    /*
     MARK: - Properties
     */

    // Replace the placeholders together when the publisher supplies the App Store listing and legal pages.
    static let appleID = ""
    static let terms = URL(string: "https://google.com")!
    static let privacy = URL(string: "https://google.com")!
    static let supportEmail = "kurtoshka1993@gmail.com"

    static var storeURL: URL? {
        guard
            let number = UInt64(appleID),
            number > 0
        else { return nil }

        return URL(string: "https://apps.apple.com/app/id\(number)")
    }
}
