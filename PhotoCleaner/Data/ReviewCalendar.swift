import Foundation
import Photos

nonisolated struct ReviewCalendar {

    /*
     MARK: - Properties
     */

    struct Slot: Identifiable {
        let id: Int
        let label: String
        let periodID: String?
    }

    struct Period: Identifiable {
        let id: String
        let title: String
        let shortTitle: String
        let items: [PhotoItem]
        let eligible: [PhotoItem]
        let reviewed: Int
        let children: [String]
        var slots = [Slot]()
        var weekdays = [String]()
        var canSelectBest = false

        var fraction: Double { Double(reviewed) / Double(max(1, items.count)) }
    }

    var years = [String]()
    var periods = [String: Period]()
    var oldest: String?

    /*
     MARK: - Actions
     */

    @concurrent
    static func prepare(catalog: MediaCatalog, session: SwipeSession, shouldProtect: Bool) async -> Self {
        var result = Self()
        let calendar = Calendar.current
        var months = [Date: [String]]()

        func getPeriod(_ section: MediaSection, short: String, children: [String]) -> Period {
            var count = 0
            var candidates = 0
            let eligible = section.items.filter { item in
                if session.isReviewed(item.id) {
                    count += 1
                    return false
                }
                guard
                    session.later[item.id] == nil,
                    !catalog.idsProtected.contains(item.id),
                    !shouldProtect || !item.isFavorite
                else { return false }

                if
                    candidates < 2,
                    !item.isFavorite,
                    !item.isVideo,
                    !catalog.idsImportant.contains(item.id)
                {
                    candidates += 1
                }
                return true
            }
            return Period(id: section.id, title: section.title, shortTitle: short, items: section.items,
                          eligible: eligible, reviewed: count, children: children, canSelectBest: candidates >= 2)
        }

        for section in catalog.months {
            if Task.isCancelled { return Self() }
            guard
                let date = section.items.first?.asset.creationDate,
                let year = calendar.dateInterval(of: .year, for: date)?.start
            else {
                result.periods[section.id] = getPeriod(section, short: section.title, children: [])
                continue
            }

            months[year, default: []].append(section.id)
            let groups = Dictionary(grouping: section.items) { calendar.startOfDay(for: $0.asset.creationDate ?? date) }
            var days = [String]()
            for day in groups.keys.sorted() {
                let key = "day-\(day.timeIntervalSince1970)"
                let group = MediaSection(id: key, title: day.formatted(date: .long, time: .omitted), items: groups[day] ?? [])
                result.periods[key] = getPeriod(group, short: day.formatted(.dateTime.day().weekday(.abbreviated)), children: [])
                days.append(key)
            }
            var period = getPeriod(section, short: date.formatted(.dateTime.month(.abbreviated)), children: days)
            if
                let start = calendar.dateInterval(of: .month, for: date)?.start,
                let range = calendar.range(of: .day, in: .month, for: start)
            {
                let symbols = calendar.veryShortStandaloneWeekdaySymbols
                let offset = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
                period.weekdays = (0..<7).map { symbols[($0 + calendar.firstWeekday - 1) % 7] }
                period.slots = (0..<offset).map { Slot(id: -1 - $0, label: "", periodID: nil) }
                for number in range {
                    guard
                        let day = calendar.date(byAdding: .day, value: number - 1, to: start)
                    else { continue }

                    let key = "day-\(calendar.startOfDay(for: day).timeIntervalSince1970)"
                    period.slots.append(Slot(id: number, label: number.formatted(), periodID: result.periods[key]?.id))
                }
            }
            result.periods[period.id] = period
            if !period.eligible.isEmpty { result.oldest = period.id }
        }
        for section in catalog.years {
            if Task.isCancelled { return Self() }
            result.years.append(section.id)
            guard
                let date = section.items.first?.asset.creationDate,
                let year = calendar.dateInterval(of: .year, for: date)?.start
            else { continue }

            let children = months[year] ?? []
            var period = getPeriod(section, short: section.title, children: children)
            if let range = calendar.range(of: .month, in: .year, for: year) {
                for number in range {
                    guard
                        let month = calendar.date(byAdding: .month, value: number - 1, to: year)
                    else { continue }

                    let key = "m\(month.timeIntervalSince1970)"
                    period.slots.append(Slot(id: number, label: month.formatted(.dateTime.month(.abbreviated)),
                                             periodID: result.periods[key]?.id))
                }
            }
            result.periods[section.id] = period
        }
        return result
    }
}
