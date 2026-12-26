import MapKit
import SwiftUI

struct TravelList: View {

    /*
     MARK: - Properties
     */

    let closeAction: () -> Void
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @State private var trips: [MediaTrip]?
    @State private var range: ClosedRange<Date>?
    @State private var rangeLoaded: ClosedRange<Date>?
    @State private var isChoosing = false
    @State private var start = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? .now
    @State private var end = Date.now

    /*
     MARK: - Body
     */

    var body: some View {
        HStack {
            Button("Choose dates", systemImage: "calendar") { isChoosing = true }
                .photoControlStyle()
            if range != nil {
                Spacer()
                Button("Reset") { range = nil }
            }
        }
        .sheet(isPresented: $isChoosing) {
            NavigationStack {
                Form {
                    DatePicker("From", selection: $start, in: ...end, displayedComponents: .date)
                    DatePicker("Until", selection: $end, in: start...Date.now, displayedComponents: .date)
                }
                .navigationTitle("Choose dates")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { isChoosing = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Apply") {
                            let calendar = Calendar.current
                            let upper = calendar.dateInterval(of: .day, for: end)?.end ?? end
                            range = calendar.startOfDay(for: start)...upper.addingTimeInterval(-0.001)
                            isChoosing = false
                        }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
        .task(id: range) {
            if
                trips != nil,
                range == rangeLoaded
            {
                return
            }
            trips = nil
            let result = await MediaTrip.group(library.photos, albums: library.catalog.albums, range: range)
            if !Task.isCancelled {
                rangeLoaded = range
                trips = result
            }
        }

        if let trips {
            if trips.isEmpty {
                ContentUnavailableView("No trips found", systemImage: "map",
                                       description: Text("Choose dates with at least two photos or videos. Screenshots and screen recordings are skipped."))
            } else {
                Text("Suggested trips use capture dates and available photo locations.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 6)
                ForEach(trips) { trip in
                    NavigationLink {
                        TravelDetail(trip: trip, closeAction: closeAction)
                    } label: {
                        TravelCover(trip: trip)
                    }
                    .buttonStyle(.plain)
                }
            }
        } else {
            LibrarySkeleton()
        }
    }
}

private struct TravelCover: View {

    /*
     MARK: - Properties
     */

    let trip: MediaTrip

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(trip.days.count == 1 ? "1 day" : "\(trip.days.count) days", systemImage: trip.pins.isEmpty ? "calendar" : "map.fill")
                Spacer()
                Text(trip.whole.volume.title)
            }
            .font(.subheadline.bold())
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(.black.opacity(0.55), in: .capsule)
            Spacer(minLength: 76)
            Text(trip.whole.title)
                .font(.system(.title2, design: .rounded, weight: .heavy))
            if trip.period != trip.whole.title { Text(trip.period).font(.subheadline) }
            HStack {
                Label((trip.whole.items.count - trip.videoCount).formatted(), systemImage: "photo")
                    .accessibilityLabel("Photos").accessibilityValue((trip.whole.items.count - trip.videoCount).formatted())
                Label(trip.videoCount.formatted(), systemImage: "video")
                    .accessibilityLabel("Videos").accessibilityValue(trip.videoCount.formatted())
                Spacer()
                Image(systemName: "chevron.right").accessibilityHidden(true)
            }
            .font(.headline)
        }
        .foregroundStyle(.white)
        .multilineTextAlignment(.leading)
        .padding(18)
        .background {
            if let cover = trip.whole.items.first {
                PhotoImage(photo: cover, style: .thumbnail)
                    .overlay {
                        LinearGradient(colors: [.black.opacity(0.12), .black.opacity(0.15), .black.opacity(0.98)],
                                       startPoint: .top, endPoint: .bottom)
                    }
            }
        }
        .clipShape(.rect(cornerRadius: 28))
        .accessibilityElement(children: .combine)
    }
}

private struct TravelDetail: View {

    /*
     MARK: - Properties
     */

    let trip: MediaTrip
    let closeAction: () -> Void
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @State private var isMapVisible = false
    @State private var isBattlePresented = false
    @State private var suggestions: (Int, Int, MediaVolume)?
    @State private var revision = UUID()

    /*
     MARK: - Body
     */

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                TravelCover(trip: trip)
                if !trip.pins.isEmpty {
                    Button(isMapVisible ? "Hide map" : "Show map", systemImage: "map.fill") {
                        isMapVisible.toggle()
                    }
                    .photoControlStyle()
                    if isMapVisible {
                        Map {
                            ForEach(trip.pins) { pin in
                                Marker(pin.title, coordinate: pin.coordinate)
                            }
                        }
                        .frame(height: 235)
                        .clipShape(.rect(cornerRadius: 24))
                    }
                }
                Suggestions
                NavigationLink {
                    MomentDetail(moment: trip.whole, closeAction: closeAction)
                } label: {
                    Label("Pick highlights and create an album", systemImage: "photo.stack")
                        .multilineTextAlignment(.center)
                }
                .buttonStyle(PhotoActionStyle())

                Text("By day").font(.title3.bold())
                ForEach(trip.days) { day in
                    NavigationLink {
                        MomentDetail(moment: day, closeAction: closeAction)
                    } label: {
                        HStack(spacing: 12) {
                            if let first = day.items.first {
                                PhotoImage(photo: first, style: .thumbnail)
                                    .frame(width: 64, height: 64).clipShape(.rect(cornerRadius: 14))
                            }
                            VStack(alignment: .leading, spacing: 5) {
                                Text(day.title).font(.headline)
                                Text("\(day.items.count) items · \(day.volume.title)")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(.secondary)
                        }
                        .padding(12).photoGlass(in: .rect(cornerRadius: 20), isInteractive: true)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(18)
        }
        .background { PhotoCleanerBackground() }
        .scrollIndicators(.hidden)
        .navigationTitle("Trips")
        .navigationBarTitleDisplayMode(.inline)
        .onReceive(library.$catalog) { _ in revision = UUID() }
        .onReceive(library.$sessionRevision) { _ in revision = UUID() }
        .task(id: revision) {
            let pairs = await trip.getSuggestions(catalog: library.catalog, session: library.session,
                                                  shouldProtectFavorites: library.isProtectingFavorites)
            if !Task.isCancelled { suggestions = pairs }
        }
        .sheet(isPresented: $isBattlePresented) {
            PhotoBattlesView(scope: Set(trip.whole.items.map(\.id)))
        }
    }

    @ViewBuilder
    private var Suggestions: some View {
        if let progress = library.scanProgress {
            ProgressView(value: progress)
        } else if
            library.scan == nil || library.scan?.isPartial == true
        {
            Button(library.isScanPaused ? "Resume scan" : "Scan on device", action: library.startScan)
                .photoControlStyle()
        } else if let (matches, blurry, savings) = suggestions {
            VStack(alignment: .leading, spacing: 12) {
                LabeledContent("Similar sets", value: matches, format: .number)
                LabeledContent("Blurry photos", value: blurry, format: .number)
                LabeledContent("Potential savings", value: savings.title)
                if matches > 0 {
                    Button("Photo Battles", systemImage: "trophy.fill") { isBattlePresented = true }
                        .photoControlStyle()
                }
            }
            .font(.headline)
            .padding(18)
            .photoGlass(in: .rect(cornerRadius: 24))
        }
    }
}
