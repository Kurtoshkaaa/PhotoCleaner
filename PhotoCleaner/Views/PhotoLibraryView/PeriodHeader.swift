import SwiftUI

struct PeriodHeader: View {

    /*
     MARK: - Properties
     */

    let section: MediaSection
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.cleanerTheme) private var theme

    /*
     MARK: - Body
     */

    var body: some View {
        let count = section.items.lazy.filter { library.session.isReviewed($0.id) }.count
        let ratio = Double(count) / Double(max(1, section.items.count))
        HStack(spacing: 14) {
            if let photo = section.items.first {
                PhotoImage(photo: photo, style: .thumbnail)
                    .frame(width: 54, height: 54).clipShape(.rect(cornerRadius: 14))
            }
            VStack(alignment: .leading) {
                Text(section.title).font(.headline)
                Text("\(count) of \(section.items.count) reviewed").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            ZStack {
                Circle().stroke(.secondary.opacity(0.2), lineWidth: 5)
                Circle().trim(from: 0, to: ratio)
                    .stroke(theme.light, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(ratio, format: .percent.precision(.fractionLength(0)))
                    .font(.caption.bold())
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.45)
                    .padding(4)
            }
            .frame(width: 52, height: 52)
            .accessibilityLabel("Progress")
            .accessibilityValue(ratio.formatted(.percent))
        }
        .padding(12)
        .photoGlass(in: .rect(cornerRadius: 20))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}
