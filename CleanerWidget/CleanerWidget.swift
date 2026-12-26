import SwiftUI
import WidgetKit

enum WidgetStyle {

    /*
     MARK: - Properties
     */

    static var settings: UserDefaults? {
        guard
            let parent = Bundle.main.object(forInfoDictionaryKey: "ParentBundleIdentifier") as? String
        else { return nil }

        return UserDefaults(suiteName: "group.\(parent)")
    }

    static var tint: Color {
        switch settings?.string(forKey: "theme") {
        case "Ocean": .teal
        case "Sunset": .orange
        case "Forest", "Emerald": .green
        case "Pink": .pink
        case "Midnight": .blue
        case "Graphite": .gray
        case "Pure Black": .black
        case "Aurora", "Adaptive": .indigo
        default: Color(red: 0.28, green: 0.13, blue: 0.5)
        }
    }
}

struct WidgetVisibility<Content: View>: View {

    /*
     MARK: - Properties
     */

    @ViewBuilder let content: Content

    /*
     MARK: - Body
     */

    var body: some View {
        if WidgetStyle.settings?.bool(forKey: "privateReview") == true {
            Image(systemName: "lock.shield.fill")
                .font(.title2)
                .accessibilityLabel("PhotoCleaner")
                .containerBackground(for: .widget) { Color.black }
        } else {
            content
        }
    }
}

struct ProgressEntry: TimelineEntry {
    let date: Date
    let count: Int
    var goal: Int = 20
}

struct ProgressProvider: TimelineProvider {

    /*
     MARK: - Timeline
     */

    func placeholder(in context: Context) -> ProgressEntry {
        ProgressEntry(date: .now, count: 12)
    }

    func getSnapshot(in context: Context, completion: @escaping (ProgressEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : current())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ProgressEntry>) -> Void) {
        let entry = current()
        let midnight = Calendar.current.dateInterval(of: .day, for: entry.date)?.end ?? entry.date.addingTimeInterval(3600)
        completion(Timeline(entries: [entry, ProgressEntry(date: midnight, count: 0, goal: entry.goal)], policy: .after(midnight)))
    }

    private func current() -> ProgressEntry {
        let now = Date.now
        guard
            let parent = Bundle.main.object(forInfoDictionaryKey: "ParentBundleIdentifier") as? String,
            let defaults = UserDefaults(suiteName: "group.\(parent)")
        else { return ProgressEntry(date: now, count: 0) }

        let goal = defaults.object(forKey: "goal") as? Int ?? 20
        let updated = defaults.object(forKey: "updated") as? Date ?? .distantPast
        let count = Calendar.current.isDate(updated, inSameDayAs: now) ? defaults.integer(forKey: "reviewed") : 0
        return ProgressEntry(date: now, count: count, goal: max(1, goal))
    }
}

struct ProgressWidgetView: View {

    /*
     MARK: - Properties
     */

    let entry: ProgressEntry
    @Environment(\.widgetFamily) private var family

    /*
     MARK: - Body
     */

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                Gauge(value: Double(min(entry.count, entry.goal)), in: 0...Double(entry.goal)) {
                    Image(systemName: "photo.stack")
                } currentValueLabel: {
                    Text(entry.count, format: .number)
                }
                .gaugeStyle(.accessoryCircular)
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 5) {
                    Label("Quick Clean", systemImage: "sparkles")
                        .font(.subheadline.bold())
                    ProgressView(value: Double(min(entry.count, entry.goal)), total: Double(entry.goal))
                    Text("\(entry.count) of \(entry.goal) today")
                        .font(.caption)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            default:
                HomeWidget
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.count) reviewed today. Daily goal \(entry.goal).")
        .containerBackground(for: .widget) {
            LinearGradient(colors: [WidgetStyle.tint, .black], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    @ViewBuilder
    private var HomeWidget: some View {
        HStack(spacing: 16) {
            VStack {
                ZStack {
                    Circle().stroke(.white.opacity(0.18), lineWidth: 9)
                    Circle()
                        .trim(from: 0, to: min(1, Double(entry.count) / Double(entry.goal)))
                        .stroke(.linearGradient(colors: [.pink, WidgetStyle.tint, .cyan], startPoint: .top, endPoint: .bottom),
                                style: StrokeStyle(lineWidth: 9, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(entry.count)/\(entry.goal)")
                        .font(.system(.headline, design: .rounded, weight: .heavy))
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                        .padding(12)
                }
                .aspectRatio(1, contentMode: .fit)
                .padding(5)

                if family == .systemSmall {
                    Text("Today").font(.caption.bold())
                }
            }

            if family == .systemMedium {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Quick Clean", systemImage: "bolt.fill")
                        .font(.headline)
                    Text(entry.count >= entry.goal ? "Daily goal reached" : "\(entry.goal - entry.count) left today")
                        .font(.subheadline)
                }
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            }
        }
        .foregroundStyle(.white)
    }
}

struct CleanerWidget: Widget {

    /*
     MARK: - Body
     */

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "QuickCleanProgress", provider: ProgressProvider()) { entry in
            WidgetVisibility {
                ProgressWidgetView(entry: entry)
            }
                .widgetURL(URL(string: "photocleaner-kurto://quick"))
        }
        .configurationDisplayName("Quick Clean")
        .description("See how many items you’ve reviewed today.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}
