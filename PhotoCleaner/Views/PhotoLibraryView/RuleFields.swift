import SwiftUI

struct RuleFields: View {

    /*
     MARK: - Properties
     */

    @Environment(\.cleanerTheme) private var theme
    @Binding var query: MediaQuery

    /*
     MARK: - Body
     */

    var body: some View {
        choice("Category", selection: $query.category, value: query.category?.title ?? String(localized: "All")) {
            Text("All").tag(nil as CollectionKind?)
            ForEach(CollectionKind.allCases) { kind in
                Label(kind.title, systemImage: kind.symbol).tag(Optional(kind))
            }
        }
        HuePalette(selection: $query.hue)
        choice("Older than", selection: $query.daysOlder, value: query.daysOlder == 0 ? String(localized: "All") : String(localized: "\(query.daysOlder) days")) {
            Text("All").tag(0)
            ForEach(Array(Set([7, 30, 90, 180, 365, query.daysOlder])).filter { $0 > 0 }.sorted(), id: \.self) { value in
                Text("\(value) days").tag(value)
            }
        }
        Toggle("Exclude favorites", isOn: $query.excludesFavorites)
        choice("Status", selection: $query.status, value: String(localized: String.LocalizationValue(query.status.rawValue))) {
            ForEach(MediaQuery.Status.allCases, id: \.self) { Text(LocalizedStringKey($0.rawValue)).tag($0) }
        }
        choice("Minimum size", selection: $query.megabytes, value: query.megabytes == 0 ? String(localized: "All") : (Int64(query.megabytes) * 1_000_000).fileSizeTitle) {
            Text("All").tag(0)
            ForEach(Array(Set([10, 50, 100, 500, 1000, 2000, 5000, query.megabytes])).filter { $0 > 0 }.sorted(), id: \.self) { Text((Int64($0) * 1_000_000).fileSizeTitle).tag($0) }
        }
        choice("Minimum duration", selection: $query.seconds, value: query.seconds == 0 ? String(localized: "All") : Duration.seconds(query.seconds).formatted(.units(width: .abbreviated))) {
            Text("All").tag(0)
            ForEach(Array(Set([10, 60, 300, 600, query.seconds])).filter { $0 > 0 }.sorted(), id: \.self) {
                Text(Duration.seconds($0).formatted(.units(width: .abbreviated))).tag($0)
            }
        }
        choice("Resolution", selection: $query.resolution, value: String(localized: String.LocalizationValue(query.resolution.rawValue))) {
            ForEach(MediaQuery.Resolution.allCases, id: \.self) { Text(LocalizedStringKey($0.rawValue)).tag($0) }
        }
        choice("Source", selection: $query.source, value: String(localized: String.LocalizationValue(query.source.rawValue))) {
            ForEach(MediaQuery.Source.allCases, id: \.self) { Text(LocalizedStringKey($0.rawValue)).tag($0) }
        }
        Text("Camera and saved images are estimated from file names. Scan to discover content and missing sizes.")
            .font(.footnote).foregroundStyle(.secondary)
        Toggle("Date range", isOn: $query.hasDates)
        if query.hasDates {
            DatePicker("From", selection: $query.start, in: ...query.end, displayedComponents: .date)
            DatePicker("Until", selection: $query.end, in: query.start..., displayedComponents: .date)
        }
    }

    @ViewBuilder
    private func choice<Value: Hashable, Options: View>(
        _ title: LocalizedStringKey, selection: Binding<Value>, value: String, @ViewBuilder content: () -> Options
    ) -> some View {
        Menu {
            Picker(title, selection: selection, content: content)
        } label: {
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text(title).fixedSize()
                    Spacer(minLength: 5)
                    chip(value).fixedSize()
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(title)
                    chip(value)
                }
            }
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func chip(_ value: String) -> some View {
        HStack(spacing: 6) {
            Text(value).fixedSize(horizontal: false, vertical: true)
            Image(systemName: "chevron.up.chevron.down").font(.caption2.bold())
        }
        .font(.subheadline.weight(.medium))
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(theme.light.opacity(0.16), in: .rect(cornerRadius: 15))
    }
}
