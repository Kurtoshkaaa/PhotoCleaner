import Foundation

nonisolated struct PhotoTextActions {

    /*
     MARK: - Properties
     */

    let text: String
    let codes: [String]
    let phones: [String]
    let addresses: [String]
    let links: [URL]
    let dates: [Date]
    let orders: [String]

    /*
     MARK: - Init
     */

    init(_ text: String, codes: [String]) {
        self.text = text
        self.codes = Self.unique(codes.filter { !$0.isEmpty })
        var phones = [String]()
        var addresses = [String]()
        var links = self.codes.compactMap(Self.webLink)
        var dates = [Date]()
        let types: NSTextCheckingResult.CheckingType = [.address, .phoneNumber, .link, .date]
        let detector = try? NSDataDetector(types: types.rawValue)
        let range = NSRange(text.startIndex..., in: text)
        for match in detector?.matches(in: text, range: range) ?? [] {
            if
                let number = match.phoneNumber,
                Self.callLink(number) != nil
            {
                phones.append(number)
            }
            if
                match.resultType == .address,
                let span = Range(match.range, in: text)
            {
                addresses.append(String(text[span]))
            }
            if
                let raw = match.url,
                let link = Self.webLink(raw.absoluteString)
            {
                links.append(link)
            }
            if let date = match.date { dates.append(date) }
        }

        let pattern = #"(?i)(?:order|pedido|заказ)(?:\s+(?:id|number|número|nº|номер))?[\s#№:.-]*([a-z0-9-]*[0-9][a-z0-9-]{2,})"#
        let expression = try? NSRegularExpression(pattern: pattern)
        let matches = expression?.matches(in: text, range: range) ?? []
        orders = Self.unique(matches.compactMap { match in
            guard
                let span = Range(match.range(at: 1), in: text)
            else { return nil }

            return String(text[span])
        })
        self.phones = Self.unique(phones)
        self.addresses = Self.unique(addresses)
        self.links = Self.unique(links)
        self.dates = Self.unique(dates)
    }

    /*
     MARK: - Helpers
     */

    static func webLink(_ value: String) -> URL? {
        guard
            let url = URL(string: value, encodingInvalidCharacters: false),
            let scheme = url.scheme?.lowercased(),
            scheme == "https" || scheme == "http",
            let host = url.host,
            !host.isEmpty,
            url.user == nil,
            url.password == nil
        else { return nil }

        return url
    }

    static func callLink(_ number: String) -> URL? {
        let digits = number.filter { $0.isASCII && $0.isNumber }
        guard
            (7...15).contains(digits.count),
            number.allSatisfy({ $0.isNumber || $0.isWhitespace || "+().-".contains($0) })
        else { return nil }

        return URL(string: "tel:" + (number.hasPrefix("+") ? "+" : "") + digits)
    }

    static func mapLink(_ address: String) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "maps.apple.com"
        components.queryItems = [URLQueryItem(name: "q", value: address)]
        return components.url
    }

    private static func unique<Value: Hashable>(_ values: [Value]) -> [Value] {
        var seen = Set<Value>()
        return values.filter { seen.insert($0).inserted }
    }
}
