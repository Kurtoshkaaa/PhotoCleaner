import Charts
import SwiftUI
import UserNotifications

struct WeeklyReportView: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @AppStorage(WeeklyReview.key) private var isEnabled = false
    @State private var isPermissionRequired = false
    @State private var isUpdating = false

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Overview
                    ChartCard
                    MonthlyTotals
                    Toggle("Weekly reminder", isOn: Binding(get: { isEnabled }, set: setReminder))
                        .disabled(isUpdating)
                    Text("A reminder at the end of the week if new files were found when you opened the app.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .padding(20)
            }
            .background { PhotoCleanerBackground() }
            .navigationTitle("Weekly report")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .alert("Notifications are off", isPresented: $isPermissionRequired) {
                Button("OK", role: .cancel) {}
            }
        }
    }

    @ViewBuilder
    private var Overview: some View {
        let report = library.weekly
        VStack(spacing: 12) {
            Label("Last 7 days", systemImage: "calendar").font(.headline)
            Text(report.volume.title)
                .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                .foregroundStyle(theme.light)
            Text("Unreviewed files").foregroundStyle(.secondary)
            LabeledContent("New photos", value: report.photos, format: .number)
            LabeledContent("New videos", value: report.videos, format: .number)
            LabeledContent("Screenshots", value: report.screenshots, format: .number)
            if library.scan != nil {
                LabeledContent("Extra copies", value: report.copies, format: .number)
            }
            Button("Review this week", systemImage: "rectangle.stack") {
                library.startCollection(String(localized: "Last 7 days"), items: report.items, titleKey: "Last 7 days")
                navigation.showSwipe()
                dismiss()
            }
            .buttonStyle(PhotoActionStyle())
            .disabled(report.items.isEmpty)
        }
        .padding(18)
        .photoGlass(in: .rect(cornerRadius: 26))
    }

    @ViewBuilder
    private var ChartCard: some View {
        let days = library.ledger.days.suffix(30)
        VStack(alignment: .leading, spacing: 14) {
            Label("Free space on this device", systemImage: "chart.xyaxis.line").font(.headline)
            Chart(days) { day in
                if let free = day.free {
                    let date = PlottableValue.value("Date", day.id)
                    let size = PlottableValue.value("GB", Double(free) / 1e9)
                    LineMark(x: date, y: size)
                    PointMark(x: date, y: size)
                }
            }
            .chartYAxisLabel("GB")
            .chartYScale(domain: .automatic(includesZero: false))
            .foregroundStyle(theme.light)
            .frame(height: 150)
            Text("The chart uses readings taken when you open the app.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .padding(18)
        .photoGlass(in: .rect(cornerRadius: 24))
    }

    @ViewBuilder
    private var MonthlyTotals: some View {
        let months = Dictionary(grouping: library.ledger.days) { day in
            Calendar.current.dateInterval(of: .month, for: day.id)?.start ?? day.id
        }
        VStack(alignment: .leading, spacing: 12) {
            Text("Deleted files and compression savings").font(.headline)
            LabeledContent("All time", value: library.ledger.total.fileSizeTitle)
                .foregroundStyle(theme.light).bold()
            ForEach(months.keys.sorted(by: >), id: \.self) { month in
                let entries = months[month, default: []]
                LabeledContent {
                    Text(entries.reduce(Int64(0)) { $0 + $1.removed }.fileSizeTitle)
                } label: {
                    Text(month, format: .dateTime.month(.wide).year())
                }
            }
        }
        .padding(18)
        .photoGlass(in: .rect(cornerRadius: 24))
    }

    /*
     MARK: - Actions
     */

    private func setReminder(_ value: Bool) {
        isUpdating = true
        Task {
            defer { isUpdating = false }
            if value {
                let allowed = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
                guard
                    allowed == true
                else {
                    isPermissionRequired = true
                    return
                }
            }
            isEnabled = value
            await library.weekly.updateReminder()
        }
    }
}
