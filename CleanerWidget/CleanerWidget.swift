import SwiftUI
import WidgetKit

struct ProgressEntry: TimelineEntry {
    let date: Date
    let count: Int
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
        completion(Timeline(entries: [entry, ProgressEntry(date: midnight, count: 0)], policy: .after(midnight)))
    }

    private func current() -> ProgressEntry {
        let now = Date.now
        guard
            let parent = Bundle.main.object(forInfoDictionaryKey: "ParentBundleIdentifier") as? String,
            let defaults = UserDefaults(suiteName: "group.\(parent)"),
            let updated = defaults.object(forKey: "updated") as? Date,
            Calendar.current.isDate(updated, inSameDayAs: now)
        else { return ProgressEntry(date: now, count: 0) }

        return ProgressEntry(date: now, count: defaults.integer(forKey: "reviewed"))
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
        HStack(spacing: 16) {
            VStack {
                ZStack {
                    Circle().stroke(.white.opacity(0.18), lineWidth: 9)
                    Circle()
                        .trim(from: 0, to: min(1, Double(entry.count) / 20))
                        .stroke(.linearGradient(colors: [.pink, .purple, .cyan], startPoint: .top, endPoint: .bottom),
                                style: StrokeStyle(lineWidth: 9, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(entry.count)/20")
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
                    Text(entry.count >= 20 ? "Daily goal reached" : "\(20 - entry.count) left today")
                        .font(.subheadline)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.count) reviewed today. Daily goal 20.")
        .foregroundStyle(.white)
        .containerBackground(for: .widget) {
            LinearGradient(colors: [Color(red: 0.28, green: 0.13, blue: 0.5), .black], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

@main
struct CleanerWidget: Widget {

    /*
     MARK: - Body
     */

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "QuickCleanProgress", provider: ProgressProvider()) { entry in
            ProgressWidgetView(entry: entry)
        }
        .configurationDisplayName("Quick Clean")
        .description("See how many items you’ve reviewed today.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
