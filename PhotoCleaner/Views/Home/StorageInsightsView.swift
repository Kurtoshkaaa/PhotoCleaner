import Charts
import SwiftUI

struct StorageInsightsView: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var navigation: RootViewModel
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @State private var data: StorageBreakdown?
    @State private var selection: Double?
    @State private var plan: SmartCleanPlan?
    @State private var destinations: [String] = []
    @State private var preview: PhotoItem?
    @State private var revision = UUID()

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack(path: $destinations) {
            ScrollView {
                if let data {
                    VStack(alignment: .leading, spacing: 20) {
                        breakdown(data)
                        StorageTrendCard(readings: data.readings)
                        years(data)
                        largestFiles(data)
                    }
                    .padding(20)
                } else {
                    ProgressView().padding(24)
                }
            }
            .background { PhotoCleanerBackground() }
            .navigationTitle("Storage insights")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .navigationDestination(for: String.self) { identifier in
                if let section = data?.groups.first(where: { $0.id == identifier }) {
                    grid(section.items, title: label(section.kind))
                } else if let year = data?.years.first(where: { $0.id == identifier }) {
                    grid(year.items, title: year.title)
                }
            }
            .sheet(item: $plan) { plan in SmartCleanReview(plan: plan) }
            .fullScreenCover(item: $preview) { item in PhotoPreview(photo: item) }
            .onChange(of: navigation.sectionSelected) {
                if navigation.sectionSelected != .home { dismiss() }
            }
            .onReceive(library.$catalog) { _ in revision = UUID() }
            .task(id: revision) {
                let result = await StorageBreakdown.prepare(library.catalog)
                if !Task.isCancelled { data = result }
            }
        }
    }

    @ViewBuilder
    private func breakdown(_ data: StorageBreakdown) -> some View {
        let total = data.groups.reduce(Int64(0)) { $0 + $1.volume.bytes }
        VStack(alignment: .leading, spacing: 14) {
            Text("Media breakdown").font(.title3.bold())
            if total > 0 {
                Chart(data.groups.filter { $0.volume.bytes > 0 }) { group in
                    SectorMark(angle: .value("Size", Double(group.volume.bytes)), innerRadius: .ratio(0.72), angularInset: 1.6)
                        .cornerRadius(6)
                        .foregroundStyle(tint(group.kind))
                }
                .chartAngleSelection(value: $selection)
                .frame(height: 212)
                .overlay {
                    VStack(spacing: 4) {
                        Text(total.fileSizeTitle)
                            .font(.system(.title2, design: .rounded, weight: .bold))
                            .lineLimit(1).minimumScaleFactor(0.6)
                        Text("Known sizes").font(.caption).foregroundStyle(PhotoCleanerStyle.secondaryText)
                    }
                    .frame(width: 122)
                    .allowsHitTesting(false)
                }
                .onChange(of: selection) {
                    guard
                        let selection,
                        destinations.isEmpty
                    else { return }

                    var edge: Double = 0
                    for group in data.groups where group.volume.bytes > 0 {
                        edge += Double(group.volume.bytes)
                        if selection <= edge {
                            destinations.append(group.id)
                            self.selection = nil
                            break
                        }
                    }
                }
            }
            ForEach(data.groups) { group in
                NavigationLink(value: group.id) {
                    HStack {
                        Circle().fill(tint(group.kind)).frame(width: 10, height: 10)
                        LabeledContent(label(group.kind)) { Text(group.volume.title).foregroundStyle(PhotoCleanerStyle.secondaryText) }
                        Image(systemName: "chevron.right").font(.caption.bold())
                    }
                    .padding(.vertical, 6)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            Text("Known file sizes can differ from space used on this device.")
                .font(.footnote).foregroundStyle(PhotoCleanerStyle.secondaryText)
            Suggestion
        }
        .padding(18)
        .photoGlass(in: .rect(cornerRadius: 26))
    }

    @ViewBuilder
    private var Suggestion: some View {
        if let pick = library.smartClean.suggestions.max(by: { $0.volume.bytes < $1.volume.bytes }) {
            Button { plan = library.smartClean } label: {
                Label("Review \(pick.kind.title) · \(pick.volume.title)", systemImage: "sparkles")
                    .font(.subheadline.bold())
                    .multilineTextAlignment(.leading)
            }
        } else if library.scanProgress == nil && (library.scan == nil || library.scan?.isPartial == true) {
            Button("Scan on device", systemImage: "viewfinder", action: library.startScan)
                .photoControlStyle()
        }
    }

    @ViewBuilder
    private func years(_ data: StorageBreakdown) -> some View {
        let maximum = max(1, data.volumes.values.map(\.bytes).max() ?? 1)
        if !data.years.isEmpty {
            Text("Media by year").font(.title3.bold())
            ForEach(data.years) { year in
                if let volume = data.volumes[year.id] {
                    NavigationLink(value: year.id) {
                        VStack(spacing: 9) {
                            LabeledContent(year.title, value: volume.title).font(.subheadline.bold())
                            ProgressView(value: Double(volume.bytes), total: Double(maximum))
                                .tint(theme.light)
                        }
                        .padding(16)
                        .photoGlass(in: .rect(cornerRadius: 19), isInteractive: true)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private func largestFiles(_ data: StorageBreakdown) -> some View {
        if !data.largest.isEmpty {
            Text("Largest files").font(.title3.bold())
            ForEach(data.largest) { item in
                Button { preview = item } label: {
                    HStack(spacing: 12) {
                        PhotoImage(photo: item, style: .thumbnail)
                            .frame(width: 58, height: 58)
                            .clipShape(.rect(cornerRadius: 14))
                        VStack(alignment: .leading, spacing: 5) {
                            Text(item.bytes?.fileSizeTitle ?? "").font(.headline)
                            Text(item.dateTitle).font(.caption).foregroundStyle(PhotoCleanerStyle.secondaryText)
                        }
                        Spacer()
                        Image(systemName: item.isVideo ? "play.fill" : "photo.fill").foregroundStyle(theme.light)
                    }
                    .padding(12)
                    .photoGlass(in: .rect(cornerRadius: 22), isInteractive: true)
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func grid(_ items: [PhotoItem], title: String) -> some View {
        PhotoGrid(photos: items, idsSelected: .constant([]))
            .padding(.horizontal, 16)
            .background { PhotoCleanerBackground() }
            .navigationTitle(title)
    }

    /*
     MARK: - Helpers
     */

    private func tint(_ kind: CollectionKind) -> Color {
        switch kind {
        case .photos: .mint
        case .videos: .pink
        case .screenshots: .orange
        default: theme.light
        }
    }

    private func label(_ kind: CollectionKind) -> String {
        switch kind {
        case .photos: String(localized: "Photos")
        case .videos: String(localized: "Videos")
        default: kind.title
        }
    }
}
