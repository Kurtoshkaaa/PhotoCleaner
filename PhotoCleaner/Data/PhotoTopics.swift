import Foundation

nonisolated enum PhotoTopics {

    /*
     MARK: - Properties
     */

    private static let labels: [String: Set<String>] = [
        "Animals": ["animal", "pet", "cat", "dog", "bird", "horse", "mammal", "fish", "wildlife"],
        "Dogs": ["dog", "puppy"],
        "Nature": ["nature", "tree", "plant", "flower", "forest", "mountain", "ocean", "beach", "landscape", "outdoor", "waterfall"],
        "Cars": ["car", "vehicle", "automobile", "truck", "sports_car"],
        "Food": ["food", "meal", "fruit", "dessert", "pizza", "vegetable", "dish", "bread"]
    ]
    private static let keywords = [
        "Chats": ["whatsapp", "telegram", "message", "mensaje", "сообщени", "написать", "última vez"],
        "Shopping": ["checkout", "order", "cart", "pedido", "carrito", "заказ", "корзин", "оплатить"],
        "Banking": ["balance", "bank", "debit", "transaction", "банк", "остаток", "перевод", "banco", "saldo", "transferencia"],
        "Bookings": ["booking", "reservation", "check-in", "брон", "бронир", "reserva", "hotel"],
        "Maps and addresses": ["directions", "street", "avenue", "maps", "маршрут", "улица", "calle", "avenida", "cómo llegar"],
        "Social media": ["instagram", "facebook", "tiktok", "followers", "seguidores", "подписчик", "reels"]
    ]

    /*
     MARK: - Helpers
     */

    static func subjects(_ values: [String]) -> [String] {
        let identifiers = Set(values.map { $0.lowercased() })
        return labels.compactMap { $0.value.isDisjoint(with: identifiers) ? nil : $0.key }.sorted()
    }

    static func screens(_ text: String, isTicket: Bool, now: Date = .now) -> [String] {
        var tags = keywords.compactMap { key, words in
            words.contains(where: text.contains) ? key : nil
        }.sorted()
        if isTicket && !tags.contains("Bookings") { tags.append("Bookings") }
        if
            tags.contains("Bookings"),
            let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue)
        {
            let dates = detector.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap(\.date)
            if
                let latest = dates.max(),
                latest < Calendar.current.startOfDay(for: now)
            {
                tags.append("Past dates")
            }
        }
        return tags.isEmpty ? ["Other screenshots"] : tags
    }
}
