import Photos

nonisolated enum MagicAlbum {

    /*
     MARK: - Properties
     */

    private static let limit = 24

    /*
     MARK: - Actions
     */

    @concurrent
    static func suggest(in catalog: MediaCatalog, session: SwipeSession, now: Date = .now) async -> [MediaMoment] {
        var excluded = catalog.idsImportant.union(catalog.idsProtected)
        excluded.formUnion(session.idsMarked)
        excluded.formUnion(session.later.keys)
        let blurred = Set(catalog.collections[.blurry, default: []].map(\.id))
        let kept = session.idsKept

        func isEligible(_ item: PhotoItem) -> Bool {
            !excluded.contains(item.id) && !item.isVideo && !item.isScreenshot
                && (item.isFavorite || kept.contains(item.id) || !blurred.contains(item.id))
        }

        // Prefer a personal choice over the scanner's ranked first shot.
        for kind in [CollectionKind.duplicates, .similar] {
            for group in catalog.groups[kind, default: []] {
                if Task.isCancelled { return [] }
                let choices = group.items.filter(isEligible)
                let winner = choices.first(where: \.isFavorite) ?? choices.first { kept.contains($0.id) } ?? choices.first
                for item in choices where item.id != winner?.id {
                    excluded.insert(item.id)
                }
            }
        }

        var results: [MediaMoment] = []
        var seen = Set<Set<String>>()
        for album in catalog.albums where album.items.count <= limit {
            if Task.isCancelled { return [] }
            seen.insert(Set(album.items.map(\.id)))
        }
        func append(_ key: String, title: String, items: [PhotoItem]) {
            guard
                items.count >= 2,
                seen.insert(Set(items.map(\.id))).inserted
            else { return }

            let date = items.first?.asset.creationDate ?? now
            results.append(MediaMoment(id: key, date: date, items: items, album: title,
                                       volume: MediaVolume(items), hasLocation: false))
        }

        let calendar = Calendar(identifier: .gregorian)
        let monthPrevious = calendar.date(byAdding: .month, value: -1, to: now) ?? now
        let foodMonth = calendar.dateInterval(of: .month, for: monthPrevious)
        var subjects: [CollectionKind: [PhotoItem]] = [:]
        for kind in [CollectionKind.pets, .food, .outdoors] {
            for item in catalog.collections[kind, default: []] where isEligible(item) {
                if Task.isCancelled { return [] }
                if kind == .food {
                    guard
                        let date = item.asset.creationDate,
                        let foodMonth,
                        date >= foodMonth.start,
                        date < foodMonth.end
                    else { continue }
                }
                subjects[kind, default: []].append(item)
                if subjects[kind]?.count == limit { break }
            }
        }

        /*
         */

        var yearFeatured: Int?
        var favorites: [PhotoItem] = []
        var highlights: [PhotoItem] = []
        var summerYear: Int?
        var summer: [PhotoItem] = []
        var holidayYear: Int?
        var holidays: [PhotoItem] = []
        var weekend: DateInterval?
        var weekendItems: [PhotoItem] = []
        let local = Calendar.current
        var day: DateInterval?
        var parts = DateComponents()
        var weekendCurrent: DateInterval?
        var shouldTrackWeekend = true
        for item in catalog.collections[.photos, default: []] {
            if Task.isCancelled { return [] }
            guard
                isEligible(item),
                let date = item.asset.creationDate,
                date <= now
            else { continue }

            if day == nil || date < (day?.start ?? date) || date >= (day?.end ?? date) {
                day = calendar.dateInterval(of: .day, for: date)
                parts = calendar.dateComponents([.year, .month, .day], from: date)
                if
                    let weekend,
                    weekendItems.count >= 2,
                    date < weekend.start
                {
                    shouldTrackWeekend = false
                }
                weekendCurrent = shouldTrackWeekend ? local.dateIntervalOfWeekend(containing: date) : nil
            }
            if yearFeatured == nil { yearFeatured = parts.year }
            if parts.year == yearFeatured {
                if item.isFavorite || kept.contains(item.id) {
                    if favorites.count < limit { favorites.append(item) }
                } else if highlights.count < limit {
                    highlights.append(item)
                }
            }
            if (6...8).contains(parts.month ?? 0) {
                if summerYear == nil { summerYear = parts.year }
                if
                    summerYear == parts.year,
                    summer.count < limit
                {
                    summer.append(item)
                }
            }
            if
                parts.month == 12,
                [24, 25, 26].contains(parts.day ?? 0)
            {
                if holidayYear == nil { holidayYear = parts.year }
                if
                    holidayYear == parts.year,
                    holidays.count < limit
                {
                    holidays.append(item)
                }
            }
            if
                weekendItems.count < limit,
                let interval = weekendCurrent
            {
                if
                    interval != weekend,
                    weekendItems.count < 2
                {
                    weekend = interval
                    weekendItems.removeAll()
                }
                if interval == weekend { weekendItems.append(item) }
            }
        }
        if Task.isCancelled { return [] }
        if let yearFeatured {
            let title = String(localized: "Year in photos") + " · " + String(yearFeatured)
            append("year", title: title, items: Array((favorites + highlights).prefix(limit)))
        }
        append("pets", title: String(localized: "Animal friends"), items: subjects[.pets, default: []])
        if let summerYear {
            append("summer", title: String(localized: "Summer highlights") + " · " + String(summerYear), items: summer)
        }
        if let weekend {
            let label = weekend.start.formatted(.dateTime.day().month(.wide).year())
            append("weekend", title: String(localized: "Weekend") + " · " + label, items: weekendItems)
        }
        if let holidayYear {
            append("holidays", title: String(localized: "Christmas") + " · " + String(holidayYear), items: holidays)
        }
        let month = monthPrevious.formatted(.dateTime.month(.wide).year())
        append("food", title: CollectionKind.food.title + " · " + month, items: subjects[.food, default: []])
        append("nature", title: CollectionKind.outdoors.title, items: subjects[.outdoors, default: []])
        return results
    }
}
