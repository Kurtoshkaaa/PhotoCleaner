import SwiftUI

struct ActivityView: View {

    /*
     MARK: - Properties
     */

    let progress: ReviewActivity
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.cleanerTheme) private var theme
    @AppStorage("dailyReviewGoal") private var dailyGoal = 20
    @State private var isRecapPresented = false
    @State private var month = Date.now

    private let calendar = Calendar.current

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    let lastWeek = (0..<7).reduce(0) {
                        $0 + progress.count(on: calendar.date(byAdding: .day, value: -$1, to: .now) ?? .now)
                    }
                    Milestones(progress: progress)
                    Text("\(lastWeek) reviewed in 7 days")
                        .font(.title2.bold())
                    Label("\(progress.streak) day streak", systemImage: "flame.fill")
                        .foregroundStyle(.orange)
                    CalendarGrid
                    Button("Monthly recap", systemImage: "rectangle.portrait.on.rectangle.portrait") { isRecapPresented = true }
                        .buttonStyle(PhotoActionStyle())
                    Text("Achievements").font(.title2.bold())
                    achievement("First steps", goal: 1, count: progress.total)
                    achievement("Daily goal", goal: dailyGoal, count: progress.today)
                    achievement("Three in a row", goal: 3, count: progress.streak)
                    achievement("Century", goal: 100, count: progress.total)
                    achievement("First gigabyte", goal: 1000, count: Int(library.ledger.total / 1_000_000), isVolume: true)
                }
                .padding(20)
            }
            .background { PhotoCleanerBackground() }
            .navigationTitle("Activity")
            .sheet(isPresented: $isRecapPresented) { MonthlyRecap(month: month, progress: progress) }
            .toolbar { Button("Done") { dismiss() } }
        }
    }

    @ViewBuilder
    private var CalendarGrid: some View {
        if
            let start = calendar.dateInterval(of: .month, for: month)?.start,
            let days = calendar.range(of: .day, in: .month, for: start)
        {
            let offset = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
            VStack {
                HStack {
                    Button("Previous month", systemImage: "chevron.left") { changeMonth(-1) }
                    Spacer()
                    Text(start, format: .dateTime.month(.wide).year()).bold()
                        .multilineTextAlignment(.center)
                    Spacer()
                    Button("Next month", systemImage: "chevron.right") { changeMonth(1) }
                        .disabled(calendar.isDate(month, equalTo: .now, toGranularity: .month))
                }
                .labelStyle(.iconOnly)
                .photoControlStyle()
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 4), count: 7)) {
                    ForEach(0..<7, id: \.self) { index in
                        Text(calendar.veryShortStandaloneWeekdaySymbols[(calendar.firstWeekday + index - 1) % 7])
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(0..<offset, id: \.self) { _ in Color.clear }
                    ForEach(days, id: \.self) { day in
                        let date = calendar.date(byAdding: .day, value: day - 1, to: start) ?? start
                        let count = progress.count(on: date)
                        Color.clear
                            .aspectRatio(1, contentMode: .fit)
                            .overlay {
                                Text(day, format: .number)
                                    .font(.caption.bold())
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.5)
                            }
                            .background(theme.color.opacity(count == 0 ? 0 : count < dailyGoal ? 0.45 : 1), in: .circle)
                            .accessibilityLabel("\(date.formatted(date: .long, time: .omitted)), \(count) reviewed")
                    }
                }
            }
            .padding(14)
            .photoGlass(in: .rect(cornerRadius: 24))
        }
    }

    /*
     MARK: - Helpers
     */

    private func achievement(_ title: LocalizedStringKey, goal: Int, count: Int, isVolume: Bool = false) -> some View {
        HStack {
            Label(title, systemImage: count >= goal ? "medal.fill" : "lock.fill")
                .foregroundStyle(count >= goal ? (scheme == .light ? Color(red: 0.55, green: 0.33, blue: 0.04) : .yellow) : Color.secondary)
            Spacer()
            if isVolume {
                Text("\(min(count, goal)) / \(goal) MB")
                    .monospacedDigit()
            } else {
                Text("\(min(count, goal))/\(goal)").monospacedDigit()
            }
        }
    }

    private func changeMonth(_ direction: Int) {
        month = calendar.date(byAdding: .month, value: direction, to: month) ?? month
    }
}
