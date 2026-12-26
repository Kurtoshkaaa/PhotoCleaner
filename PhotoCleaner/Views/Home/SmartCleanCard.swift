import SwiftUI

struct SmartCleanCard: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.dynamicTypeSize) private var sizeText
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced

    @State private var isChoosingGoal = false
    let focus: CleanupFocus
    let isResuming: Bool
    let quick: [PhotoItem]
    let openAction: (HomeTool) -> Void
    let previewAction: (SmartCleanPlan) -> Void

    private var plan: SmartCleanPlan { library.smartClean }
    private var needsScan: Bool { library.scan?.categories == nil || library.scan?.isPartial == true }
    private var isReviewPrimary: Bool {
        if isResuming { return true }
        if quick.isEmpty { return false }
        if focus == .organize { return true }
        return priority == nil && plan.count == 0 && !needsScan && !library.isScanPaused && library.scanProgress == nil
    }

    private var priority: (kind: CollectionKind, tool: HomeTool)? {
        let collections = library.catalog.collections
        switch focus {
        case .videos:
            if collections[.large]?.isEmpty == false { return (.large, .large) }
            if collections[.videos]?.isEmpty == false { return (.videos, .allVideos) }
        case .similar:
            if collections[.similar]?.isEmpty == false || needsScan { return (.similar, .battle) }
        case .screenshots:
            if collections[.oldScreenshots]?.isEmpty == false { return (.oldScreenshots, .oldScreens) }
            if collections[.screenshots]?.isEmpty == false { return (.screenshots, .screenshots) }
        case .space, .organize: return nil
        }
        return nil
    }

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            StorageDashboard(isChoosingGoal: $isChoosingGoal)

            if isReviewPrimary {
                SwipeReview
                if let progress = library.scanProgress {
                    progressView(progress)
                } else {
                    secondaryActions(hasPlan: plan.count > 0, canScan: needsScan || library.isScanPaused)
                }
            } else if let progress = library.scanProgress {
                Overview
                progressView(progress)
                QuickLink
            } else if let priority {
                highlight(priority.kind, tool: priority.tool)
                let hasItems = library.catalog.collections[priority.kind]?.isEmpty == false
                secondaryActions(hasPlan: plan.count > 0, canScan: hasItems && (needsScan || library.isScanPaused))
            } else {
                Overview
                if plan.count > 0 {
                    primaryButton("Review items", symbol: "arrow.right", identifier: "smart-review") {
                        previewAction(plan)
                    }
                    secondaryActions(hasPlan: false, canScan: needsScan || library.isScanPaused)
                } else {
                    ScanButton
                    QuickLink
                }
            }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .padding(18)
        .background {
            RoundedRectangle(cornerRadius: 30)
                .fill(.linearGradient(colors: [theme.color, theme.color.mix(with: PhotoCleanerStyle.surface, by: 0.7), PhotoCleanerStyle.surface],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 30)
                .strokeBorder(.linearGradient(colors: [.white.opacity(0.38), .white.opacity(0.06)],
                                              startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .sheet(isPresented: $isChoosingGoal) { SpaceGoalView() }
        .animation(isMotionReduced ? nil : .snappy(duration: 0.28), value: plan.volume.bytes)
        .animation(isMotionReduced ? nil : .smooth, value: priority?.kind)
    }

    @ViewBuilder
    private var SwipeReview: some View {
        let session = library.session
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text(isResuming ? session.title : String(localized: "Quick Clean"))
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                if isResuming {
                    Text("\(session.countReviewed) of \(session.ids.count) reviewed")
                        .font(.subheadline.weight(.medium))
                    ProgressView(value: Double(session.countReviewed), total: Double(max(1, session.ids.count)))
                        .tint(.white)
                        .accessibilityHidden(true)
                } else {
                    Text("^[\(quick.count) photo](inflect: true) to review")
                        .font(.subheadline.weight(.medium))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !sizeText.isAccessibilitySize {
                HomePreviews(items: isResuming ? library.photosVisible : quick)
            }
        }

        primaryButton(isResuming ? "Resume" : "Start cleanup", symbol: "play.fill",
                      identifier: isResuming ? "home-resume" : "home-quick", selectAction: openReview)
    }

    @ViewBuilder
    private var Overview: some View {
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 8) {
                Label(plan.count > 0 ? "Today’s picks" : "Smart Clean", systemImage: "sparkles")
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(.white.opacity(0.9))
                    .accessibilityAddTraits(.isHeader)

                Summary
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if
                !sizeText.isAccessibilitySize,
                plan.count == 0,
                !needsScan,
                library.scanProgress == nil
            {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 52, weight: .bold))
                    .foregroundStyle(.mint)
                    .accessibilityHidden(true)
            } else if sizeText <= .xLarge {
                if let suggestion = plan.suggestions.first {
                    HomePreviews(items: suggestion.items)
                } else {
                    Image(.onboardingImageStep3)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 88)
                        .accessibilityHidden(true)
                }
            }
        }
    }

    @ViewBuilder
    private func highlight(_ kind: CollectionKind, tool: HomeTool) -> some View {
        let items = library.catalog.collections[kind, default: []]
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Label(kind.title, systemImage: kind.symbol)
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                if items.isEmpty {
                    Text("Find similar shots for a photo battle.")
                        .font(.title3.bold())
                } else {
                    if
                        let volume = library.catalog.volumes[kind],
                        volume.bytes > 0
                    {
                        Text(volume.title)
                            .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                            .contentTransition(.numericText())
                    }
                    Text("\(items.count) items")
                        .font(.subheadline.weight(.semibold))
                        .contentTransition(.numericText())
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if
                !sizeText.isAccessibilitySize,
                !items.isEmpty
            {
                HomePreviews(items: items)
            }
        }

        /*
         */

        if items.isEmpty {
            ScanButton
        } else {
            primaryButton(tool == .battle ? "Photo Battles" : "Review items",
                          symbol: tool == .battle ? "trophy.fill" : "arrow.right",
                          identifier: "home-priority-\(tool.rawValue)") {
                openAction(tool)
            }
        }
    }

    @ViewBuilder
    private var Summary: some View {
        if plan.count > 0 {
            Text(plan.volume.bytes > 0 ? plan.volume.title : String(localized: "\(plan.count) items"))
                .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .contentTransition(.numericText())
            let minutes = max(1, Int(ceil(Double(plan.count) / 30)))
            let estimate = Duration.seconds(minutes * 60).formatted(.units(allowed: [.minutes], width: .abbreviated))
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text("^[\(plan.count) item](inflect: true) to review")
                    Label("~\(estimate)", systemImage: "clock")
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("^[\(plan.count) item](inflect: true) to review")
                    Label("~\(estimate)", systemImage: "clock")
                }
            }
            .font(.subheadline.weight(.medium))
            .contentTransition(.numericText())
        } else if library.scanProgress != nil {
            Text("Finding matches…")
                .font(.system(.title2, design: .rounded, weight: .bold))
        } else if library.isScanPaused {
            Text("Scan paused")
                .font(.system(.title2, design: .rounded, weight: .bold))
            Text("Your progress is saved.").font(.subheadline)
        } else if needsScan {
            Text("Find extra copies, similar shots and large videos.")
                .font(.system(.title3, design: .rounded, weight: .bold))
        } else {
            Text("All caught up")
                .font(.system(.title2, design: .rounded, weight: .bold))
            Text("No new suggestions.").font(.subheadline)
        }
    }

    @ViewBuilder
    private var ScanButton: some View {
        primaryButton(library.isScanPaused ? "Resume scan" : needsScan ? "Scan on device" : "Rescan",
                      symbol: "viewfinder", identifier: "smart-scan", selectAction: openScan)
    }

    @ViewBuilder
    private func primaryButton(
        _ title: LocalizedStringKey, symbol: String, identifier: String, selectAction: @escaping () -> Void
    ) -> some View {
        Button(action: selectAction) {
            Label(title, systemImage: symbol)
                .frame(maxWidth: .infinity)
                .fixedSize(horizontal: false, vertical: true)
        }
        .buttonStyle(.borderedProminent)
        .tint(.white)
        .foregroundStyle(theme.color)
        .controlSize(.large)
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder
    private var QuickLink: some View {
        if
            !isReviewPrimary,
            !quick.isEmpty
        {
            Button(action: openReview) {
                Label("Quick Clean · \(quick.count)", systemImage: "play.fill")
                    .font(.subheadline.bold())
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("home-quick")
        }
    }

    @ViewBuilder
    private func secondaryActions(hasPlan: Bool, canScan: Bool) -> some View {
        let hasQuickLink = !isReviewPrimary && !quick.isEmpty
        if hasPlan || canScan {
            let isStacked = sizeText > .xLarge
            let layout = isStacked ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))
            layout {
                QuickLink
                if
                    hasQuickLink,
                    !isStacked
                {
                    shortcuts(hasPlan: hasPlan, canScan: canScan)
                        .labelStyle(.iconOnly)
                        .controlSize(.large)
                } else {
                    shortcuts(hasPlan: hasPlan, canScan: canScan)
                }
            }
            .font(.subheadline.bold())
            .frame(maxWidth: .infinity)
        } else {
            QuickLink
        }
    }

    @ViewBuilder
    private func shortcuts(hasPlan: Bool, canScan: Bool) -> some View {
        if hasPlan {
            Button("Smart Clean", systemImage: "sparkles") { previewAction(plan) }
                .accessibilityIdentifier("smart-review")
                .photoControlStyle()
        }
        if canScan {
            Button(library.isScanPaused ? "Resume scan" : "Scan", systemImage: "viewfinder", action: openScan)
                .accessibilityIdentifier("smart-scan")
                .photoControlStyle()
        }
    }

    @ViewBuilder
    private func progressView(_ progress: Double) -> some View {
        VStack(spacing: 9) {
            ProgressView(value: progress)
                .tint(.white)
                .accessibilityLabel("Scanning library")
            let layout = sizeText > .xLarge ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
            layout {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(library.scanCountProcessed) of \(library.photos.count) analyzed")
                        .font(.subheadline.bold())
                    if let seconds = library.scanSecondsRemaining {
                        let duration = Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2))
                        Text("About \(duration) left").font(.footnote)
                    }
                }
                .monospacedDigit()
                if sizeText <= .xLarge { Spacer() }
                HStack {
                    Button("Library scan", systemImage: "arrow.up.left.and.arrow.down.right") { openAction(.scan) }
                        .labelStyle(.iconOnly)
                        .photoControlStyle()
                    Button("Pause", systemImage: "pause.fill", action: library.stopScan)
                        .photoControlStyle()
                }
            }
        }
    }

    /*
     MARK: - Actions
     */

    private func openReview() {
        if !isResuming { library.startQuick() }
        navigation.showSwipe()
    }

    private func openScan() {
        library.startScan()
        openAction(.scan)
    }
}
