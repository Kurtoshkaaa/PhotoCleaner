import SwiftUI

struct LibraryScanView: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @State private var selected: CollectionKind?
    @State private var plan: SmartCleanPlan?

    private var isActive: Bool { library.scanProgress != nil }
    private var isComplete: Bool { library.scan?.isPartial == false && !library.isScanPaused && !isActive }
    private var progress: Double {
        library.scanProgress ?? (isComplete ? 1 : Double(library.scanCountProcessed) / Double(max(1, library.photos.count)))
    }

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    Scanner
                    Readout
                    if !library.photos.isEmpty {
                        Controls
                        Results
                    }
                }
                .padding(20)
            }
            .scrollIndicators(.hidden)
            .background { PhotoCleanerBackground() }
            .navigationTitle("Library scan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .sheet(item: $selected) { CollectionView(kind: $0) }
            .sheet(item: $plan) { SmartCleanReview(plan: $0) }
        }
        .onChange(of: navigation.sectionSelected) { dismiss() }
    }

    @ViewBuilder
    private var Scanner: some View {
        let index = min(max(0, library.scanCountProcessed - 1), max(library.photos.count - 1, 0))
        let items = Array(library.photos.dropFirst(max(0, index - 2)).prefix(3).reversed())
        ZStack {
            Circle().fill(theme.light.opacity(0.08))
            ForEach(Array(items.enumerated().reversed()), id: \.offset) { offset, item in
                PhotoImage(photo: item, style: .thumbnail)
                    .id(item.id)
                    .frame(width: 126, height: 154)
                    .clipShape(.rect(cornerRadius: 21))
                    .overlay { RoundedRectangle(cornerRadius: 21).strokeBorder(.white.opacity(0.85), lineWidth: 2) }
                    .shadow(color: .black.opacity(0.18), radius: 7, y: 4)
                    .rotationEffect(.degrees(offset == 0 ? 0 : offset == 1 ? -13 : 13))
                    .offset(x: offset == 0 ? 0 : offset == 1 ? -22 : 22)
            }
            if
                isActive,
                !isMotionReduced,
                MediaBudget.preloadCount > 1
            {
                TimelineView(.animation(minimumInterval: 1 / 30.0)) { time in
                    Capsule().fill(.white)
                        .frame(width: 180, height: 2)
                        .shadow(color: .cyan, radius: 4)
                        .shadow(color: theme.light, radius: 7)
                        .offset(y: 72 * sin(time.date.timeIntervalSinceReferenceDate * 2.8))
                }
            }
        }
        .frame(width: 216, height: 216)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var Readout: some View {
        VStack(spacing: 9) {
            Text(progress, format: .percent.precision(.fractionLength(0)))
                .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                .contentTransition(.numericText())
            ProgressView(value: min(1, max(0, progress))).tint(theme.light)
            Text("\(library.scanCountProcessed) of \(library.photos.count) analyzed").font(.headline)
            if library.isWaitingForEnergy {
                Text("Waiting for more power or a cooler device. Scanning will resume automatically.")
            } else if isComplete {
                Text("Scan complete")
            } else if let seconds = library.scanSecondsRemaining {
                let duration = Duration.seconds(seconds).formatted(.units(width: .abbreviated, maximumUnitCount: 2))
                Text("About \(duration) left")
            } else if library.isScanPaused {
                Text("Scan paused")
            }
            if
                let count = library.scan?.unavailable,
                count > 0
            {
                Text("^[\(count) item](inflect: true) unavailable or only partly scanned.")
            }
        }
        .font(.subheadline)
        .multilineTextAlignment(.center)
        .monospacedDigit()
        .animation(isMotionReduced ? nil : .easeOut(duration: 0.2), value: progress)
    }

    @ViewBuilder
    private var Controls: some View {
        VStack(spacing: 12) {
            if isActive || library.isWaitingForEnergy {
                Button("Pause", systemImage: "pause.fill", action: library.stopScan)
                    .photoControlStyle()
            } else {
                Button(library.isScanPaused ? "Resume scan" : isComplete ? "Rescan" : "Scan on device",
                       systemImage: "viewfinder", action: library.startScan)
                    .buttonStyle(.borderedProminent)
                    .tint(theme.color)
            }
            if library.smartClean.count > 0 {
                Button("Review available results", systemImage: "sparkles") { plan = library.smartClean }
                    .photoControlStyle()
            }
        }
        .controlSize(.large)
    }

    @ViewBuilder
    private var Results: some View {
        VStack(spacing: 4) {
            ForEach([CollectionKind.duplicates, .similar, .blurry, .large]) { kind in
                let count = library.catalog.collections[kind]?.count ?? 0
                Button { selected = kind } label: {
                    HStack {
                        Image(systemName: kind.symbol).foregroundStyle(theme.light).frame(width: 28)
                        Text(kind.title).multilineTextAlignment(.leading)
                        Spacer()
                        Text(count, format: .number).monospacedDigit().contentTransition(.numericText())
                        Image(systemName: "chevron.right").font(.caption)
                    }
                    .font(.subheadline.bold()).padding(.vertical, 13).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(count == 0)
            }
        }
        .padding(14)
        .photoGlass(in: .rect(cornerRadius: 24))
    }
}
