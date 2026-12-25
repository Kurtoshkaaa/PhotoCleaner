import Photos
import CoreLocation

nonisolated struct MediaTrip: Identifiable {

    /*
     MARK: - Properties
     */

    let whole: MediaMoment
    let days: [MediaMoment]
    let pins: [Pin]
    let videoCount: Int
    let period: String

    var id: String { whole.id }

    struct Pin: Identifiable {
        let id: String
        let title: String
        let coordinate: CLLocationCoordinate2D
    }

    /*
     MARK: - Helpers
     */

    // Photos arrive newest first. Missing locations don't break a trip.
    @concurrent
    static func group(_ items: [PhotoItem], albums: [MediaSection], range: ClosedRange<Date>?) async -> [Self] {
        let calendar = Calendar.current
        var trips = [Self]()
        var days = [MediaMoment]()
        var current = [PhotoItem]()
        var day: Date?
        var location: CLLocation?
        var names = [String: String]()
        for album in albums {
            for item in album.items { names[item.id] = album.title }
        }

        func appendDay() {
            guard
                let day,
                let first = current.first
            else { return }

            days.append(MediaMoment(id: first.id, date: day, items: current, album: nil, volume: MediaVolume(current),
                                    hasLocation: location != nil))
            current.removeAll(keepingCapacity: true)
            location = nil
        }

        func appendTrip() {
            defer { days.removeAll(keepingCapacity: true) }
            guard
                let end = days.first?.date,
                let start = days.last?.date
            else { return }

            let media = days.flatMap(\.items)
            guard
                let first = media.first,
                media.count >= 2
            else { return }

            let period = start == end ? start.formatted(date: .abbreviated, time: .omitted) :
                (start..<end).formatted(.interval.day().month().year())
            let album = names[first.id].flatMap { name in
                media.allSatisfy { names[$0.id] == name } ? name : nil
            }
            let pins = days.compactMap { moment -> Pin? in
                guard
                    let coordinate = moment.items.lazy.compactMap({ $0.asset.location?.coordinate }).first,
                    CLLocationCoordinate2DIsValid(coordinate)
                else { return nil }

                return Pin(id: moment.id, title: moment.title, coordinate: coordinate)
            }
            let whole = MediaMoment(id: first.id, date: start, items: media, album: album ?? period,
                                    volume: MediaVolume(media), hasLocation: !pins.isEmpty)
            trips.append(Self(whole: whole, days: days.reversed(), pins: pins, videoCount: media.filter(\.isVideo).count,
                              period: period))
        }

        for item in items {
            if Task.isCancelled { return [] }
            guard
                !item.isScreenshot,
                !item.isRecording,
                let date = item.asset.creationDate,
                range?.contains(date) ?? true
            else { continue }

            let start = calendar.startOfDay(for: date)
            if
                let previous = day,
                previous != start
            {
                let distance = item.asset.location.flatMap { point in location.map { point.distance(from: $0) } }
                appendDay()
                if
                    range == nil,
                    previous.timeIntervalSince(start) > 60 * 3600 || days.count >= 21 || (distance ?? 0) > 750_000
                {
                    appendTrip()
                }
            }
            day = start
            current.append(item)
            location = location ?? item.asset.location
        }
        appendDay()
        appendTrip()
        return trips
    }

    @concurrent
    func getSuggestions(catalog: MediaCatalog, session: SwipeSession, shouldProtectFavorites: Bool) async -> (Int, Int, MediaVolume) {
        let scope = Set(whole.items.map(\.id))
        let blurry = catalog.collections[.blurry, default: []].lazy.filter { scope.contains($0.id) }.count
        var candidates = Set<String>()
        var pairs = 0
        for kind in [CollectionKind.similar, .duplicates] {
            for group in catalog.groups[kind, default: []] {
                if Task.isCancelled { return (0, 0, MediaVolume([])) }
                let shots = group.items.filter { scope.contains($0.id) }
                if shots.count < 2 { continue }
                if kind == .similar { pairs += 1 }
                candidates.formUnion(shots.dropFirst().map(\.id))
            }
        }
        let available = whole.items.filter {
            candidates.contains($0.id) && !catalog.idsProtected.contains($0.id) && !catalog.idsImportant.contains($0.id)
                && !session.isReviewed($0.id) && session.later[$0.id] == nil && !(shouldProtectFavorites && $0.isFavorite)
        }
        return (pairs, blurry, MediaVolume(available))
    }
}
