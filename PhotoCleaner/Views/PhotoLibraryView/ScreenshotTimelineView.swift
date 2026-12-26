import SwiftUI

struct ScreenshotTimelineView: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var sizeText
    @State private var selection: Filter = .all
    @State private var preview: PhotoItem?
    @State private var later: PhotoItem?
    @State private var entries: [Entry] = []
    @State private var isChecking = false
    @State private var isShowingStudio = false
    @State private var countSkipped = 0
    @State private var countRead = 0
    @State private var revision = UUID()

    private enum Filter: String, CaseIterable {
        case all = "All"
        case past = "Past dates"
        case shopping = "Shopping"
        case bookings = "Bookings"
    }

    private struct Entry: Identifiable {
        let item: PhotoItem
        var kind: Filter
        var date: Date?
        var id: String { item.id }
        var isPast: Bool { date.map { $0 < Calendar.current.startOfDay(for: .now) } ?? false }
    }

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    Header
                    if entries.isEmpty {
                        ContentUnavailableView("No screenshots", systemImage: "viewfinder")
                    } else {
                        Picker("Category", selection: $selection) {
                            ForEach(Filter.allCases, id: \.self) { filter in
                                Text(LocalizedStringKey(filter.rawValue)).tag(filter)
                            }
                        }
                        .pickerStyle(.menu)
                        .photoControlStyle()
                        let filtered = entries.filter { entry in
                            let id = entry.id
                            return !library.session.isReviewed(id) && library.session.later[id] == nil &&
                                (selection == .all || (selection == .past && entry.isPast) || selection == entry.kind)
                        }
                        if filtered.isEmpty {
                            ContentUnavailableView("No matches to review", systemImage: "calendar.badge.checkmark")
                        }
                        ForEach(filtered) { entry in card(entry) }
                    }
                }
                .padding(18)
            }
            .scrollIndicators(.hidden)
            .background { PhotoCleanerBackground() }
            .sheet(isPresented: $isShowingStudio) { ScreenshotStudioView() }
            .navigationTitle("Screenshot timeline")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .sheet(item: $later) { item in ReviewDelayPicker(ids: [item.id]) }
            .fullScreenCover(item: $preview) { PhotoPreview(photo: $0) }
            .onChange(of: scenePhase) {
                if scenePhase != .active { isChecking = false }
            }
            .onReceive(library.$catalog) { catalog in
                isChecking = false
                entries = []
                countRead = 0
                countSkipped = 0
                revision = UUID()
            }
            .task(id: revision) {
                let results = await Self.load(library.catalog)
                if !Task.isCancelled { entries = results }
            }
            .task(id: isChecking) {
                if isChecking { await inspect() }
            }
        }
    }

    @ViewBuilder
    private var Header: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Worth another look", systemImage: "calendar.badge.clock")
                .font(.system(.title3, design: .rounded, weight: .bold))
                .foregroundStyle(theme.light)
            Text("Check dates and orders locally, 50 screenshots at a time. Dates are suggestions. Verify the original before deciding.")
                .font(.subheadline).foregroundStyle(.secondary)
            if !entries.isEmpty {
                Button("Smart crop & stitch", systemImage: "crop") {
                    isChecking = false
                    isShowingStudio = true
                }
                .photoControlStyle()
                ProgressView(value: Double(countRead), total: Double(entries.count)).tint(theme.color)
                HStack {
                    if countRead < entries.count {
                        Button(isChecking ? "Pause scan" : "Check dates", systemImage: isChecking ? "pause" : "calendar") {
                            isChecking.toggle()
                        }
                        .photoControlStyle()
                        .accessibilityIdentifier("timeline-dates")
                    }
                    Spacer()
                    Text("\(countRead)/\(entries.count)").font(.caption.bold()).monospacedDigit()
                }
                if countSkipped > 0 { Text("Skipped unavailable photos · \(countSkipped)").font(.caption) }
            }
        }
        .padding(18)
        .photoGlass(in: .rect(cornerRadius: 24), tint: theme.color.opacity(0.14))
    }

    @ViewBuilder
    private func card(_ entry: Entry) -> some View {
        let item = entry.item
        let isProtected = library.isProtected(item)
        VStack(spacing: 14) {
            Button { preview = item } label: {
                HStack(spacing: 14) {
                    PhotoImage(photo: item, style: .thumbnail)
                        .frame(width: 72, height: 96)
                        .clipShape(.rect(cornerRadius: 14))
                    VStack(alignment: .leading, spacing: 6) {
                        Text(entry.kind == .all ? "Screenshots" : LocalizedStringKey(entry.kind.rawValue))
                            .font(.headline)
                        if let date = entry.date {
                            Text(entry.isPast ? "Past date detected" : "Date found")
                                .font(.caption.bold())
                                .foregroundStyle(entry.isPast ? .orange : theme.light)
                            Text(date, style: .date).font(.subheadline.weight(.medium))
                        } else {
                            Text(item.dateTitle).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)
            HStack {
                Button { library.review([item.id], decision: .keep) } label: {
                    if sizeText >= .xxLarge {
                        Label("Keep", systemImage: "checkmark").labelStyle(.iconOnly)
                    } else {
                        Label("Keep", systemImage: "checkmark")
                    }
                }
                Spacer()
                if isProtected {
                    Label("Protected", systemImage: "shield.fill")
                        .foregroundStyle(theme.light)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Button("Review later", systemImage: "clock.badge") { later = item }
                        .labelStyle(.iconOnly)
                    Button("Trash", systemImage: "trash") { library.review([item.id], decision: .trash) }
                        .labelStyle(.iconOnly)
                        .foregroundStyle(PhotoCleanerStyle.pink)
                }
            }
            .controlSize(.large)
            .photoControlStyle()
        }
        .padding(14)
        .photoGlass(in: .rect(cornerRadius: 22))
    }

    /*
     MARK: - Actions
     */

    private func inspect() async {
        let current = revision
        let last = min(countRead + 50, entries.count)
        while countRead < last {
            let item = entries[countRead].item
            let result = await Self.read(item)
            guard
                !Task.isCancelled,
                current == revision
            else { return }

            if let result {
                entries[countRead] = result
            } else {
                countSkipped += 1
            }
            countRead += 1
        }
        isChecking = false
    }

    @concurrent
    private static func load(_ catalog: MediaCatalog) async -> [Entry] {
        let shopping = Set(catalog.collections[.shopping, default: []].map(\.id))
        let bookings = Set(catalog.collections[.booking, default: []].map(\.id))
        return catalog.collections[.screenshots, default: []].map {
            Entry(item: $0, kind: bookings.contains($0.id) ? .bookings : shopping.contains($0.id) ? .shopping : .all)
        }
    }

    @concurrent
    private static func read(_ item: PhotoItem) async -> Entry? {
        guard
            let text = await PhotoText.read(item, includeCodes: false)
        else { return nil }

        let actions = PhotoTextActions(text.lines, codes: [])
        let content = text.lines.lowercased()
        let isTicket = ["boarding", "flight", "рейс", "билет", "vuelo", "billete"].contains(where: content.contains)
        let tags = PhotoTopics.screens(content, isTicket: isTicket)
        var entry = Entry(item: item, kind: .all, date: actions.dates.max())
        if tags.contains("Bookings") {
            entry.kind = .bookings
        } else if !actions.orders.isEmpty || tags.contains("Shopping") {
            entry.kind = .shopping
        }
        return entry
    }
}
