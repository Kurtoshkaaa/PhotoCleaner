import Foundation

@main
struct SearchPhraseChecks {

    /*
     MARK: - Checks
     */

    static func main() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = calendar.date(from: DateComponents(year: 2026, month: 2, day: 28))!
        for query in ["Видео больше 1 ГБ", "Videos over 1 GB", "Vídeos de más de 1 GB"] {
            let result = SearchPhrase(query)
            precondition(result.topic == .videos && result.megabytes == 1000 && result.remainder.isEmpty, query)
        }
        for query in ["Скриншоты за прошлый месяц", "Screenshots last month", "Capturas de pantalla del mes pasado"] {
            let result = SearchPhrase(query, now: now, calendar: calendar)
            precondition(result.topic == .screenshots && result.remainder.isEmpty, query)
            precondition(calendar.component(.month, from: result.interval!.start) == 1, query)
        }
        for query in ["Фотографии собак летом", "Photos of dogs in summer", "Fotos de perros en verano"] {
            let result = SearchPhrase(query, now: now, calendar: calendar)
            precondition(result.topic == .dogs && result.remainder.isEmpty, query)
            precondition(calendar.component(.year, from: result.interval!.start) == 2025, query)
            precondition(calendar.component(.month, from: result.interval!.end) == 9, query)
        }
        for query in ["Чеки за декабрь", "Receipts from December", "Recibos de diciembre"] {
            let result = SearchPhrase(query, now: now, calendar: calendar)
            precondition(result.topic == .receipts && result.remainder.isEmpty, query)
            precondition(calendar.component(.month, from: result.interval!.start) == 12)
        }
        precondition(SearchPhrase("Старые записи экрана").days == 90)
        precondition(SearchPhrase("Videos over 1.5 GB").megabytes == 1500)
        precondition(SearchPhrase("Билеты на самолёт").remainder.isEmpty)
        precondition(SearchPhrase("Trip to Rome").remainder == "Trip to Rome")
        precondition(SearchPhrase("Screenshots Telegram").remainder == "telegram")
        precondition(!SearchPhrase("Photostudio").hasConditions)
        print("Search phrases passed in English, Russian and Spanish")
    }
}
