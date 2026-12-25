import Charts
import SwiftUI

struct StorageTrendCard: View {

    /*
     MARK: - Properties
     */

    let readings: [StorageTrend.Reading]
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.cleanerTheme) private var theme
    @State private var period = 30

    /*
     MARK: - Body
     */

    var body: some View {
        let trend = StorageTrend(ledger: library.ledger, readings: readings, period: period)
        VStack(alignment: .leading, spacing: 16) {
            Text("Free space on this device").font(.headline)
            Picker("Period", selection: $period) {
                Text("Week").tag(7)
                Text("Month").tag(30)
                Text("Year").tag(365)
            }
            .pickerStyle(.segmented)

            /*
             */

            Chart(trend.days) { day in
                if let free = day.free {
                    let date = PlottableValue.value("Date", day.id)
                    let amount = PlottableValue.value("GB", Double(free) / 1e9)
                    LineMark(x: date, y: amount)
                    PointMark(x: date, y: amount)
                }
            }
            .chartYAxisLabel("GB")
            .chartYScale(domain: .automatic(includesZero: false))
            .foregroundStyle(theme.light)
            .frame(height: 156)

            if let days = trend.daysRemaining {
                Label("At this pace, storage may fill in about \(days) days.", systemImage: "chart.line.downtrend.xyaxis")
                    .font(.subheadline.bold())
            } else if period >= 14 {
                Text("Forecasts need at least two weeks of declining free space.")
                    .font(.footnote)
                    .foregroundStyle(PhotoCleanerStyle.secondaryText)
            }
            if !trend.growth.isEmpty {
                Text("Growth by category").font(.headline)
                ForEach(trend.growth, id: \.key) { change in
                    let name = change.key == CollectionKind.photos.rawValue ? "Photos" : change.key == CollectionKind.videos.rawValue ? "Videos" : change.key
                    LabeledContent(LocalizedStringKey(name)) { Text("+\(change.bytes.fileSizeTitle)") }
                        .font(.subheadline)
                }
            }
            Text("The chart uses readings taken when you open the app.")
                .font(.footnote)
                .foregroundStyle(PhotoCleanerStyle.secondaryText)
        }
        .padding(18)
        .photoGlass(in: .rect(cornerRadius: 26))
    }
}
