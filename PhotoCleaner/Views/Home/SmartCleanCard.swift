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
    let previewAction: (SmartCleanPlan) -> Void

    private var plan: SmartCleanPlan { library.smartClean }
    private var needsScan: Bool { library.scan?.categories == nil || library.scan?.isPartial == true }

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            StorageDashboard(isChoosingGoal: $isChoosingGoal)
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
                } else if !sizeText.isAccessibilitySize {
                    Image(.onboardingImageStep3)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 94)
                        .accessibilityHidden(true)
                }
            }

            /*
             */

            if
                plan.count > 0,
                library.scanProgress == nil
            {
                Recommendations
            }

            if let progress = library.scanProgress {
                progressView(progress)
            } else {
                Actions
            }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .padding(19)
        .background {
            RoundedRectangle(cornerRadius: 30)
                .fill(.linearGradient(colors: [theme.color, theme.color.mix(with: PhotoCleanerStyle.surface, by: 0.7), PhotoCleanerStyle.surface],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
            RadialGradient(colors: [PhotoCleanerStyle.pink.opacity(0.32), .clear],
                           center: .trailing, startRadius: 3, endRadius: 185)
                .clipShape(.rect(cornerRadius: 30))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 30)
                .strokeBorder(.linearGradient(colors: [.white.opacity(0.38), .white.opacity(0.06)],
                                              startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .sheet(isPresented: $isChoosingGoal) { SpaceGoalView() }
        .animation(isMotionReduced ? nil : .snappy(duration: 0.28), value: plan.volume.bytes)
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
            let progress = library.session.progress
            if progress.total > 0 {
                Label("Level \(progress.level)", systemImage: "star.fill")
                    .font(.subheadline.bold())
                    .foregroundStyle(.yellow)
                if let memory = library.catalog.collections[.memories]?.first {
                    Button { navigation.destination = "memories" } label: {
                        HStack(spacing: 10) {
                            PhotoImage(photo: memory, style: .thumbnail)
                                .frame(width: 44, height: 44)
                                .clipShape(.rect(cornerRadius: 12))
                            Text("On this day").font(.subheadline.bold())
                            Image(systemName: "chevron.right").font(.caption)
                        }
                    }
                    .buttonStyle(.plain)
                }
            } else {
                Text("No new suggestions.").font(.subheadline)
            }
        }
    }

    @ViewBuilder
    private var Recommendations: some View {
        VStack(spacing: 8) {
            ForEach(plan.suggestions.prefix(3)) { suggestion in
                HStack(spacing: 9) {
                    if let image = suggestion.items.first {
                        PhotoImage(photo: image, style: .thumbnail)
                            .frame(width: 34, height: 34)
                            .clipShape(.rect(cornerRadius: 10))
                            .accessibilityHidden(true)
                    }
                    Text(suggestion.kind.title)
                    Text(suggestion.items.count, format: .number)
                        .foregroundStyle(.white.opacity(0.82))
                    Spacer(minLength: 0)
                    if suggestion.volume.bytes > 0 {
                        Text(suggestion.volume.title)
                            .bold()
                    }
                }
                .font(.subheadline)
                .accessibilityElement(children: .combine)
            }
            if plan.suggestions.count > 3 {
                Text("+ \(plan.suggestions.count - 3) more categories")
                    .font(.footnote)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder
    private var Actions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                actionButtons(isStacked: false)
            }
            VStack(spacing: 10) {
                actionButtons(isStacked: true)
            }
        }
        .controlSize(.large)
        .font(.headline)
    }

    @ViewBuilder
    private func actionButtons(isStacked: Bool) -> some View {
        Group {
            if plan.count > 0 {
                Button {
                    previewAction(plan)
                } label: {
                    Label("Review items", systemImage: "arrow.right")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.white)
                .foregroundStyle(theme.color)
                .accessibilityIdentifier("smart-review")
            }

            if plan.count == 0 || needsScan || library.isScanPaused {
                Button(action: library.startScan) {
                    Label(library.isScanPaused ? "Resume" : needsScan ? "Scan" : "Rescan",
                          systemImage: library.isScanPaused ? "play.fill" : "viewfinder")
                        .frame(maxWidth: isStacked || plan.count == 0 ? .infinity : nil)
                }
                .photoControlStyle()
                .accessibilityIdentifier("smart-scan")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func progressView(_ progress: Double) -> some View {
        VStack(spacing: 9) {
            ProgressView(value: progress)
                .tint(.white)
                .accessibilityLabel("Scanning library")
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(library.scanCountProcessed) of \(library.photos.count) analyzed")
                        .font(.subheadline.bold())
                    if let seconds = library.scanSecondsRemaining {
                        let duration = Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2))
                        Text("About \(duration) left").font(.footnote)
                    }
                }
                .monospacedDigit()
                Spacer()
                Button("Pause", systemImage: "pause.fill", action: library.stopScan)
                    .photoControlStyle()
            }
        }
    }
}
