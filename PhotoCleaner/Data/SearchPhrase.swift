import Foundation

// Parse only known expressions. Unrecognized words remain searchable in albums and indexed text.
nonisolated struct SearchPhrase {

    /*
     MARK: - Properties
     */

    enum Topic: String {
        case screenshots, recordings, tickets, receipts, videos, dogs, pets, photos, documents, food, cars, outdoors
    }

    private static let topics: [(Topic, String)] = [
        (.recordings, #"screen recordings?|запис[ьи] экрана|grabaciones? de pantalla|grabación de pantalla"#),
        (.screenshots, #"screenshots?|скриншот[а-я]*|снимк[аи] экрана|capturas?( de pantalla)?"#),
        (.tickets, #"tickets?|boarding passes|билет[а-я]*|billetes?|boletos?|entradas?"#),
        (.receipts, #"receipts?|чек[аиов]*|recibos?|facturas?"#),
        (.dogs, #"dogs?|соба[кч][а-я]*|perros?"#),
        (.pets, #"pets?|animals?|животн[а-я]*|mascotas?|animales"#),
        (.documents, #"documents?|документ[а-я]*|documentos?"#),
        (.food, #"food|еда|еды|comida"#),
        (.cars, #"cars?|машин[а-я]*|coches?|autos?"#),
        (.outdoors, #"nature|природ[а-я]*|naturaleza"#),
        (.videos, #"videos?|видео(ролики)?|ролики|vídeos?"#),
        (.photos, #"фото(графи[ийя])?|photos?|pictures?|fotos?"#)
    ]

    private static let months = [
        "january|январ[ьяе]|enero", "february|феврал[ьяе]|febrero", "march|март[ае]?|marzo",
        "april|апрел[ьяе]|abril", "may|ма[йяе]|mayo", "june|июн[ьяе]|junio",
        "july|июл[ьяе]|julio", "august|август[ае]?|agosto", "september|сентябр[ьяе]|septiembre",
        "october|октябр[ьяе]|octubre", "november|ноябр[ьяе]|noviembre", "december|декабр[ьяе]|diciembre"
    ]

    var topic: Topic?
    var megabytes: Int?
    var duration: Int?
    var days: Int?
    var interval: DateInterval?
    var remainder: String
    var hasConditions: Bool { topic != nil || megabytes != nil || duration != nil || days != nil || interval != nil }

    /*
     MARK: - Init
     */

    init(_ text: String, now: Date = .now, calendar: Calendar = .current) {
        remainder = text
        guard
            !text.isEmpty, text.count <= 256
        else { return }

        var value = text.lowercased()
        func consume(_ pattern: String) -> String? {
            guard
                let range = value.range(of: #"\b(?:"# + pattern + #")\b"#, options: .regularExpression)
            else { return nil }

            let found = String(value[range])
            value.replaceSubrange(range, with: " ")
            return found
        }
        func quantity(_ unit: String, factor: Double) -> Int? {
            guard
                let fragment = consume(#"[0-9]{1,5}(?:[.,][0-9]{1,3})?\s*(?:"# + unit + ")"),
                let number = Double(fragment.prefix { $0.isNumber || $0 == "." || $0 == "," }.replacingOccurrences(of: ",", with: ".")),
                number > 0
            else { return nil }

            return Int((number * factor).rounded(.up))
        }

        for (candidate, pattern) in Self.topics where consume(pattern) != nil {
            topic = candidate
            break
        }
        megabytes = quantity("gb|гб", factor: 1000) ?? quantity("mb|мб", factor: 1)
        duration = quantity("min(utes?|utos?)?|мин(ут[уы]?)?", factor: 60) ?? quantity("s|sec(onds?)?|сек(унд[ыау]?)?|segundos?", factor: 1)
        days = quantity("days?|дн(я|ей)|день|días?", factor: 1)
        if
            days == nil,
            consume("old|старые|давние|antiguos?|antiguas?") != nil
        { days = 90 }

        let year = consume("(?:19|20)[0-9]{2}").flatMap(Int.init)
        let currentYear = calendar.component(.year, from: now)
        func period(_ start: Date, _ months: Int) -> DateInterval? {
            calendar.date(byAdding: .month, value: months, to: start).map { DateInterval(start: start, end: $0) }
        }
        if
            consume("last month|прошл(ый|ом) месяц[е]?|mes pasado") != nil,
            let prior = calendar.date(byAdding: .month, value: -1, to: now)
        {
            interval = calendar.dateInterval(of: .month, for: prior)
        } else if
            consume("last year|прошл(ый|ом) год[у]?|año pasado") != nil,
            let prior = calendar.date(byAdding: .year, value: -1, to: now)
        {
            interval = calendar.dateInterval(of: .year, for: prior)
        } else {
            let month = Self.months.firstIndex { consume($0) != nil }.map { $0 + 1 }
            let isSummer = consume("summer|летом|лето|verano") != nil
            if
                year != nil || month != nil || isSummer,
                var start = calendar.date(from: DateComponents(year: year ?? currentYear, month: month ?? (isSummer ? 6 : 1), day: 1))
            {
                if
                    year == nil,
                    start > now,
                    let previous = calendar.date(byAdding: .year, value: -1, to: start)
                {
                    start = previous
                }
                interval = period(start, month != nil ? 1 : (isSummer ? 3 : 12))
            }
        }
        guard
            hasConditions
        else { return }

        if topic != nil {
            value = value.replacingOccurrences(of: #"\b(?:фото(графии)?|photos?|fotos?|flight|на самол[её]т|de avión)\b"#, with: " ", options: .regularExpression)
        }
        if megabytes != nil || duration != nil || days != nil {
            value = value.replacingOccurrences(of: #"\b(?:larger than|over|more than|longer than|older than|больше|крупнее|старше|дольше|от|más de|de más de|hace más de)\b|[>≥]"#, with: " ", options: .regularExpression)
        }
        remainder = value.split(whereSeparator: \.isWhitespace).filter {
            !["в", "на", "за", "с", "of", "from", "in", "the", "el", "del", "de", "en"].contains(String($0))
        }.joined(separator: " ")
    }
}
