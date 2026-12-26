import SwiftUI
import AppIntents
import WidgetKit

@main
struct CleanerBundle: WidgetBundle {

    /*
     MARK: - Body
     */

    var body: some Widget {
        CleanerWidget()
        LibraryWidget(kind: "storage", title: "iPhone storage", icon: "internaldrive")
        LibraryWidget(kind: "daily", title: "Daily goal", icon: "target")
        LibraryWidget(kind: "streak", title: "Streak", icon: "flame.fill")
        LibraryWidget(kind: "week", title: "Weekly report", icon: "chart.xyaxis.line")
        LibraryWidget(kind: "memories", title: "On this day", icon: "photo.stack.fill")
        LibraryWidget(kind: "calendar", title: "This month", icon: "calendar")
        LibraryWidget(kind: "challenge", title: "Daily challenge", icon: "sun.max.fill")
        LibraryWidget(kind: "new", title: "Only new", icon: "photo.badge.plus")
        LibraryWidget(kind: "battle", title: "Photo Battles", icon: "trophy.fill")
        CleanupLiveWidget()
    }
}

struct LibraryWidget: Widget {

    /*
     MARK: - Properties
     */

    let kind: String
    let title: LocalizedStringKey
    let icon: String

    /*
     MARK: - Init
     */

    init() {
        self.init(kind: "storage", title: "iPhone storage", icon: "internaldrive")
    }

    init(kind: String, title: LocalizedStringKey, icon: String) {
        self.kind = kind
        self.title = title
        self.icon = icon
    }

    /*
     MARK: - Body
     */

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ProgressProvider()) { entry in
            WidgetVisibility {
                LibraryWidgetView(kind: kind, title: title, icon: icon, entry: entry)
            }
                .widgetURL(URL(string: "photocleaner-kurto://" + kind))
        }
        .configurationDisplayName(Text(title))
        .supportedFamilies(kind == "memories" ? [.systemSmall, .systemMedium] : [.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular])
    }
}

private struct LibraryWidgetView: View {

    /*
     MARK: - Properties
     */

    let kind: String
    let title: LocalizedStringKey
    let icon: String
    let entry: ProgressEntry
    @Environment(\.widgetFamily) private var family

    private var defaults: UserDefaults? {
        guard
            let parent = Bundle.main.object(forInfoDictionaryKey: "ParentBundleIdentifier") as? String
        else { return nil }

        return UserDefaults(suiteName: "group.\(parent)")
    }

    /*
     MARK: - Body
     */

    var body: some View {
        let settings = defaults
        let free = settings?.integer(forKey: "free") ?? 0
        let total = settings?.integer(forKey: "total") ?? 0
        let updated = settings?.object(forKey: "snapshotDate") as? Date ?? .distantPast
        let isCurrent = Calendar.current.isDate(updated, inSameDayAs: entry.date)
        let countKey = kind == "streak" ? "streak" : kind == "new" ? "newCount" : "weekCount"
        let count = settings?.integer(forKey: countKey) ?? 0
        let progress = kind == "storage" ? 1 - Double(free) / Double(max(1, total)) : Double(entry.count) / Double(max(1, entry.goal))
        let isCompact = family == .accessoryCircular
        let hasRing = kind == "daily" || kind == "storage"
        VStack(alignment: isCompact ? .center : .leading, spacing: 6) {
            if !isCompact {
                Label(title, systemImage: icon).font(.caption.bold())
            }
            if kind == "battle" {
                Image(systemName: icon).font(isCompact ? .headline : .largeTitle)
                if !isCompact { Text("Choose the best shot").font(.caption.bold()) }
            } else if kind == "calendar" {
                let month = settings?.integer(forKey: "monthTotal") ?? 0
                let done = settings?.integer(forKey: "monthDone") ?? 0
                if
                    month > 0,
                    Calendar.current.isDate(updated, equalTo: entry.date, toGranularity: .month)
                {
                    let value = Double(done) / Double(month)
                    Gauge(value: min(1, value)) { Image(systemName: icon) } currentValueLabel: {
                        Text(value, format: .percent.precision(.fractionLength(0)))
                    }
                    .gaugeStyle(.accessoryCircular).tint(.mint)
                    if family == .systemSmall || family == .systemMedium {
                        Text("\(done) of \(month) reviewed").font(.caption.bold())
                    }
                } else {
                    Text(isCompact ? "—" : "Open PhotoCleaner").font(.caption)
                }
            } else if kind == "challenge" && isCurrent {
                let amount = settings?.integer(forKey: "challengeCount") ?? 0
                if amount > 0 {
                    Text(amount, format: .number).font(.title2.bold())
                } else if isCompact {
                    Image(systemName: "chart.xyaxis.line")
                }
                if !isCompact {
                    Text(settings?.string(forKey: "challengeTitle") ?? "").font(.subheadline.bold()).lineLimit(2)
                }
            } else if hasRing && (kind != "storage" || total > 0) {
                Gauge(value: min(1, max(0, progress))) { Image(systemName: icon) } currentValueLabel: {
                    if kind == "storage" {
                        Text(progress, format: .percent.precision(.fractionLength(0)))
                    } else {
                        Text(entry.count, format: .number)
                    }
                }
                .gaugeStyle(.accessoryCircular).tint(.mint)
                if family == .systemMedium || family == .systemSmall {
                    if kind == "storage" {
                        Text("\(Int64(free).formatted(.byteCount(style: .file))) free").font(.caption)
                    } else {
                        Text("\(entry.count) of \(entry.goal) today").font(.caption)
                    }
                }
            } else if kind == "memories" {
                if
                    let date = settings?.object(forKey: "memoryDate") as? Date,
                    Calendar.current.isDate(date, inSameDayAs: entry.date),
                    let data = settings?.data(forKey: "memory"),
                    let image = UIImage(data: data)
                {
                    Image(uiImage: image).resizable().scaledToFit().clipShape(.rect(cornerRadius: 14)).privacySensitive()
                } else {
                    Text(settings?.bool(forKey: "isMemoryWidgetEnabled") == true ? "No memories today" : "Enable photos in Settings")
                        .font(.caption)
                }
            } else if isCurrent && kind != "storage" {
                if isCompact { Image(systemName: icon) }
                if
                    kind == "week",
                    settings?.bool(forKey: "weeklyShowsSize") == true,
                    let bytes = settings?.integer(forKey: "weekBytes"),
                    bytes > 0,
                    family == .systemMedium || family == .systemSmall
                {
                    Text(Int64(bytes), format: .byteCount(style: .file)).font(.title2.bold())
                } else {
                    Text(count, format: .number).font(.title2.bold()).monospacedDigit()
                }
                if family == .systemMedium || family == .systemSmall {
                    if kind == "new" {
                        Text("To review").font(.caption)
                    } else if kind == "week" {
                        HStack {
                            Text("To review").font(.caption)
                            if (settings?.integer(forKey: "weekBytes") ?? 0) > 0 {
                                Button(intent: SwitchWeeklyMetric()) {
                                    Image(systemName: "arrow.triangle.2.circlepath")
                                }
                                .accessibilityLabel("Switch weekly metric")
                            }
                        }
                    } else {
                        Text("Days in a row").font(.caption)
                    }
                }
            } else {
                Text(isCompact ? "—" : "Open PhotoCleaner").font(.caption)
            }
            if
                family == .systemMedium,
                kind != "memories",
                let url = URL(string: kind == "challenge" ? "photocleaner-kurto://battle" : "photocleaner-kurto://quick")
            {
                Link(destination: url) {
                    Label(kind == "challenge" ? "Photo Battles" : "Quick Clean",
                          systemImage: kind == "challenge" ? "trophy.fill" : "bolt.fill").font(.caption.bold())
                }
            }
        }
        .minimumScaleFactor(0.7)
        .containerBackground(for: .widget) {
            LinearGradient(colors: [WidgetStyle.tint, .black], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}
