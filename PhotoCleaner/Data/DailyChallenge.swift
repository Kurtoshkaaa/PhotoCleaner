import Foundation
import Photos

nonisolated struct DailyChallenge {

    /*
     MARK: - Properties
     */

    let category: CollectionKind?
    let items: [PhotoItem]
    let monthTotal: Int
    let monthReviewed: Int

    var title: String { category?.title ?? String(localized: "Weekly report") }
    var symbol: String { category?.symbol ?? "chart.xyaxis.line" }

    /*
     MARK: - Helpers
     */

    @concurrent
    static func prepare(catalog: MediaCatalog, session: SwipeSession, shouldProtect: Bool) async -> Self {
        let calendar = Calendar.current
        let day = catalog.day
        let month = catalog.months.first { section in
            guard
                let date = section.items.first?.asset.creationDate
            else { return false }

            return calendar.isDate(date, equalTo: day, toGranularity: .month)
        }
        let reviewed = month?.items.count { session.isReviewed($0.id) } ?? 0
        let weekday = calendar.component(.weekday, from: day)
        let topics: [CollectionKind] = [.screenshots, .similar, .large, .older, .duplicates, .memories]
        let habits = await HabitProfile.getSuggestions(catalog, session: session,
                                                      includePrevious: UserDefaults.standard.bool(forKey: HabitProfile.key))
        let avoided = Set(habits.filter(\.shouldProtect).map(\.kind))
        let preferred = habits.filter { !$0.shouldProtect }.map(\.kind)
        if weekday != 1 {
            let options = [topics[weekday - 2]] + preferred + [.oldScreenshots, .shortVideos, .photos, .videos]
            for topic in options where !avoided.contains(topic) {
                if Task.isCancelled { break }
                var items = [PhotoItem]()
                if topic == .similar || topic == .duplicates {
                    var sets = 0
                    for group in catalog.groups[topic, default: []] {
                        if
                            let eligible = group.getBattleGroup(catalog: catalog, session: session,
                                                                shouldProtectFavorites: shouldProtect),
                            topic == .similar || eligible.items.count == group.items.count
                        {
                            items.append(contentsOf: eligible.items)
                            sets += 1
                            if sets == 3 { break }
                        }
                    }
                } else {
                    let limit = topic == .large || topic == .videos ? 5 : 15
                    for item in catalog.collections[topic, default: []] {
                        if Task.isCancelled { break }
                        guard
                            !session.isReviewed(item.id),
                            session.later[item.id] == nil,
                            !catalog.idsProtected.contains(item.id),
                            !catalog.idsImportant.contains(item.id),
                            !shouldProtect || !item.isFavorite
                        else { continue }

                        items.append(item)
                        if items.count == limit { break }
                    }
                }
                if !items.isEmpty {
                    return Self(category: topic, items: items, monthTotal: month?.items.count ?? 0, monthReviewed: reviewed)
                }
            }
        }
        return Self(category: nil, items: [], monthTotal: month?.items.count ?? 0, monthReviewed: reviewed)
    }
}
