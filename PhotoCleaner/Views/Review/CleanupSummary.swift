import StoreKit
import SwiftUI

struct CleanupSummary: View {

    /*
     MARK: - Properties
     */

    let result: CleanupResult
    @EnvironmentObject private var navigation: RootViewModel
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @Environment(\.dynamicTypeSize) private var sizeText
    @Environment(\.colorScheme) private var scheme
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.requestReview) private var requestReview
    @AppStorage("dailyReviewGoal") private var dailyGoal = 20
    @AppStorage("cleanupCountCompleted") private var cleanupCount = 0
    @AppStorage("cleanupReviewVersion") private var reviewVersion = ""
    @State private var hasAppeared = false
    @State private var isSharing = false

    private var progress: ReviewActivity { library.session.progress }

    /*
     MARK: - Body
     */

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Header
                if library.ledger.hasGoal {
                    GoalMeter(ledger: library.ledger, selected: 0)
                        .padding(16)
                        .photoGlass(in: .rect(cornerRadius: 22))
                }
                Statistics

                if
                    let before = result.before,
                    let after = result.after
                {
                    storage(before: before, after: after)
                }

                Text("Items stay in Recently Deleted. Free space may update later.")
                    .foregroundStyle(PhotoCleanerStyle.secondaryText)
                    .font(.footnote)

                /*
                 */

                Button("Back to Home", systemImage: "house.fill") {
                    navigation.sectionSelected = .home
                }
                .buttonStyle(PhotoActionStyle())

                ViewThatFits(in: .horizontal) {
                    HStack { ResultActions }
                    VStack { ResultActions }
                }
                .font(.subheadline.bold())
                .photoControlStyle()
            }
            .multilineTextAlignment(.center)
            .padding(.vertical, 8)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
        .task { await finishCleanup() }
        .sheet(isPresented: $isSharing) {
            CleanupSharePreview(deleted: result.count, volume: result.volume.title, reviewed: progress.today)
        }
    }

    @ViewBuilder
    private var ResultActions: some View {
        Button("Keep swiping", systemImage: "rectangle.stack", action: navigation.showSwipe)
        Button("Share result", systemImage: "square.and.arrow.up") { isSharing = true }
            .accessibilityIdentifier("cleanup-share")
    }

    @ViewBuilder
    private var Header: some View {
        VStack(spacing: 8) {
            Image(.splashLogo)
                .resizable()
                .scaledToFit()
                .frame(width: 68, height: 68)
                .padding(10)
                .background {
                    if
                        let before = result.before,
                        let after = result.after
                    {
                        Circle().stroke(.secondary.opacity(0.18), lineWidth: 5)
                        Circle()
                            .trim(from: 0, to: hasAppeared ? after.fraction : before.fraction)
                            .stroke(AngularGradient(colors: [theme.light, .mint, theme.light], center: .center),
                                    style: StrokeStyle(lineWidth: 5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .animation(isMotionReduced ? nil : .easeInOut(duration: 1.2), value: hasAppeared)
                    }
                }
                .scaleEffect(isMotionReduced || hasAppeared ? 1 : 0.8)
                .animation(isMotionReduced ? nil : .spring(duration: 0.5), value: hasAppeared)
                .accessibilityHidden(true)

            Text("Cleanup complete")
                .font(.system(.title, design: .rounded, weight: .heavy))
                .accessibilityAddTraits(.isHeader)

            if result.volume.bytes > 0 {
                Text(isMotionReduced || hasAppeared ? result.volume.title : Int64(0).fileSizeTitle)
                    .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                    .contentTransition(.numericText())
                    .animation(isMotionReduced ? nil : .easeOut(duration: 0.8), value: hasAppeared)
                Text("Deleted files")
                    .font(.headline)
                    .foregroundStyle(theme.light)
            }
        }
        .frame(maxWidth: .infinity)
        .overlay {
            if !isMotionReduced {
                CleanupConfetti(progress: hasAppeared ? 1 : 0)
                    .animation(.linear(duration: 1.45), value: hasAppeared)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder
    private var Statistics: some View {
        VStack(spacing: 14) {
            let layout = sizeText >= .xxLarge ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout())
            layout {
                statistic(progress.today, title: "Seen today", color: .primary)
                statistic(result.kept, title: "Kept in set", color: theme.light)
                statistic(result.count, title: "Deleted", color: PhotoCleanerStyle.pink)
            }

            if progress.total > 0 {
                Divider()
                Achievement
                    .font(.subheadline.bold())
                    .foregroundStyle(scheme == .light ? Color(red: 0.55, green: 0.33, blue: 0.04) : .yellow)
                    .opacity(hasAppeared ? 1 : 0)
                    .animation(isMotionReduced ? nil : .easeOut(duration: 0.4).delay(0.4), value: hasAppeared)
            }
        }
        .padding(14)
        .photoGlass(in: .rect(cornerRadius: 26))
    }

    @ViewBuilder
    private var Achievement: some View {
        if progress.today >= dailyGoal {
            Label("Daily goal reached", systemImage: "trophy.fill")
        } else if progress.streak >= 3 {
            Label("\(progress.streak) day streak", systemImage: "flame.fill")
        } else if progress.total >= 100 {
            Label("Century · 100 reviewed", systemImage: "medal.fill")
        } else {
            Label("First steps", systemImage: "medal.fill")
        }
    }

    @ViewBuilder
    private func statistic(_ count: Int, title: LocalizedStringKey, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(count, format: .number)
                .font(.system(.title2, design: .rounded, weight: .bold))
                .foregroundStyle(color)
                .monospacedDigit()
            Text(title).font(.footnote).foregroundStyle(PhotoCleanerStyle.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func storage(before: StorageSnapshot, after: StorageSnapshot) -> some View {
        let layout = sizeText.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 14)) : AnyLayout(HStackLayout(spacing: 18))
        VStack(alignment: .leading, spacing: 12) {
            Label("Free space on this device", systemImage: "internaldrive")
                .font(.subheadline.bold())
            if after.free > before.free {
                let gain = after.free - before.free
                Text("Free space increased by \(gain.fileSizeTitle)")
                    .font(.subheadline.bold())
                if gain >= 6_000_000 {
                    Text("About \(gain / 3_000_000) photos at 3 MB each")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            layout {
                storageBar("Before", snapshot: before, color: .primary.opacity(0.65))
                storageBar("Now", snapshot: after, color: theme.light)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(16)
        .photoGlass(in: .rect(cornerRadius: 26))
    }

    @ViewBuilder
    private func storageBar(_ title: LocalizedStringKey, snapshot: StorageSnapshot, color: Color) -> some View {
        let fraction = Double(snapshot.free) / Double(max(1, snapshot.total))
        VStack(spacing: 5) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.footnote)
                    .foregroundStyle(PhotoCleanerStyle.secondaryText)
                Text(snapshot.free.fileSizeTitle)
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .monospacedDigit()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            ProgressView(value: hasAppeared ? min(1, max(0, fraction)) : 0)
                .tint(color)
                .animation(isMotionReduced ? nil : .easeOut(duration: 0.85), value: hasAppeared)
                .accessibilityHidden(true)
        }
    }

    /*
     MARK: - Actions
     */

    private func finishCleanup() async {
        guard
            !hasAppeared,
            result.count > 0
        else { return }

        hasAppeared = true
        cleanupCount += 1
        guard
            cleanupCount >= 2,
            let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
            !version.isEmpty,
            version != reviewVersion
        else { return }

        try? await Task.sleep(for: .seconds(2))
        guard
            !Task.isCancelled,
            scenePhase == .active,
            !isSharing
        else { return }

        reviewVersion = version
        requestReview()
    }
}
