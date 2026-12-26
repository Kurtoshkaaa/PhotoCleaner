import SwiftUI

struct SessionFinish: View {

    /*
     MARK: - Properties
     */

    let title: LocalizedStringKey
    let subtitle: String
    let symbol: String
    let countKept: Int
    let countMarked: Int
    let total: Int
    let highlights: [PhotoItem]
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @AppStorage("dailyReviewGoal") private var goalDaily = 20
    @State private var hasAppeared = false

    private var reviewed: Int { countMarked + countKept }
    private var progress: CGFloat { min(1, CGFloat(reviewed) / CGFloat(max(total, 1))) }
    private var confirmedToday: Int64 {
        guard
            let day = library.ledger.days.last,
            Calendar.current.isDateInToday(day.id)
        else { return 0 }

        return day.removed
    }

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(spacing: 14) {
            Meter
            VStack(spacing: 5) {
                Text(title)
                    .font(.system(.title, design: .rounded, weight: .heavy))
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle).foregroundStyle(theme.light).font(.headline)
            }

            if !highlights.isEmpty {
                Highlights
            }

            Text("\(countKept) kept · \(countMarked) for review")
                .font(.headline)
                .monospacedDigit()
            DailyGoal
        }
        .multilineTextAlignment(.center)
        .onAppear {
            withAnimation(isMotionReduced ? nil : .spring(duration: 0.65, bounce: 0.12)) {
                hasAppeared = true
            }
        }
    }

    @ViewBuilder
    private var Meter: some View {
        VStack(spacing: 2) {
            Image(systemName: symbol)
                .foregroundStyle(theme.light)
            Text(hasAppeared || isMotionReduced ? reviewed : 0, format: .number)
                .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .frame(width: 108, height: 108)
        .lineLimit(1)
        .minimumScaleFactor(0.35)
        .padding(8)
        .background {
            Circle().stroke(theme.color.opacity(0.16), lineWidth: 10)
            Circle()
                .trim(from: 0, to: hasAppeared || isMotionReduced ? progress : 0)
                .stroke(
                    AngularGradient(colors: [theme.light, .mint, theme.light], center: .center),
                    style: StrokeStyle(lineWidth: 10, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: theme.color.opacity(0.28), radius: 10)
        }
        .padding(8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(reviewed) of \(total) reviewed")
    }

    @ViewBuilder
    private var Highlights: some View {
        HStack(spacing: -20) {
            ForEach(Array(highlights.enumerated()), id: \.element.id) { index, item in
                let distance = Double(index) - Double(highlights.count - 1) / 2
                PhotoImage(photo: item, style: .thumbnail)
                    .frame(width: 62, height: 74)
                    .clipShape(.rect(cornerRadius: 16))
                    .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.9), lineWidth: 2) }
                    .shadow(color: .black.opacity(0.2), radius: 5)
                    .rotationEffect(.degrees(distance * 7))
                    .offset(x: hasAppeared || isMotionReduced ? 0 : -distance * 35, y: abs(distance) * 4)
                    .zIndex(-abs(distance))
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Kept")
    }

    @ViewBuilder
    private var DailyGoal: some View {
        let today = library.session.progress.today
        let goal = max(1, goalDaily)
        VStack(alignment: .leading, spacing: 10) {
            Label("\(today) of \(goal) reviewed today", systemImage: today >= goal ? "trophy.fill" : "target")
                .foregroundStyle(theme.light).font(.subheadline.bold())
            ProgressView(value: Double(min(today, goal)), total: Double(goal)).tint(theme.light)
                .accessibilityHidden(true)

            if !library.session.idsMarked.isEmpty {
                Label("Pending review · \(library.volumeMarked.title)", systemImage: "tray.full.fill")
            }
            if confirmedToday > 0 {
                Label("Removed today · \(confirmedToday.fileSizeTitle)", systemImage: "checkmark.circle.fill")
            }
        }
        .multilineTextAlignment(.leading)
        .foregroundStyle(.secondary)
        .font(.footnote.weight(.medium))
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .photoGlass(in: .rect(cornerRadius: 24))
    }
}
