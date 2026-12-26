import Foundation

enum ReleaseConfiguration {

    /*
     MARK: - Properties
     */

    private static let listing: [String: String] = {
        guard
            let url = Bundle.main.url(forResource: "Distribution", withExtension: "plist"),
            let data = try? Data(contentsOf: url),
            let values = try? PropertyListDecoder().decode([String: String].self, from: data)
        else { return [:] }

        return values
    }()

    static let appleID = listing["AppleID"] ?? ""
    static let terms = page("TermsURL")
    static let privacy = page("PrivacyURL")
    static let supportEmail = "kurtoshka1993@gmail.com"

    static var storeURL: URL? {
        guard
            let number = UInt64(appleID),
            number > 0
        else { return nil }

        return URL(string: "https://apps.apple.com/app/id\(number)")
    }

    /*
     MARK: - Helpers
     */

    private static func page(_ key: String) -> URL {
        guard
            let value = listing[key],
            let url = URL(string: value),
            url.scheme == "https",
            url.host != nil
        else { return URL(string: "https://google.com")! }

        return url
    }
}
