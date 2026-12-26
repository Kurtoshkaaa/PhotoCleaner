import SwiftUI

struct MonthlyRecap: View {

    /*
     MARK: - Properties
     */

    private struct Chapter {
        let title: LocalizedStringKey
        let value: String
        let symbol: String
        let tint: Color
        var detail: String?
        var isAlbum = false
    }

    let month: Date
    let progress: ReviewActivity
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.dynamicTypeSize) private var sizeText
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverEnabled
    @State private var page = 0
    @State private var chapters: [Chapter] = []
    @State private var highlights: MediaMoment?
    @State private var stats: MonthlyStats?
    @State private var isPaused = false
    @State private var isSharing = false
    @State private var isAlbumOpen = false

    private var canPlay: Bool {
        !isMotionReduced && !isVoiceOverEnabled && !sizeText.isAccessibilitySize && page + 1 < chapters.count
    }

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            Group {
                if
                    stats != nil,
                    chapters.indices.contains(page)
                {
                    Stories
                } else {
                    ProgressView()
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { Backdrop }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if canPlay {
                        Button(isPaused ? "Resume" : "Pause", systemImage: isPaused ? "play.fill" : "pause.fill") {
                            isPaused.toggle()
                        }
                    }
                }
                ToolbarItem(placement: .principal) {
                    ViewThatFits(in: .horizontal) {
                        Text(month, format: .dateTime.month(.wide).year())
                        Text(month, format: .dateTime.month(.abbreviated).year())
                        Text(month, format: .dateTime.month(.twoDigits).year(.twoDigits))
                    }
                    .font(.headline)
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .sheet(isPresented: $isSharing) {
                if let stats { MonthlyShareCard(month: month, stats: stats) }
            }
            .navigationDestination(isPresented: $isAlbumOpen) {
                if let highlights {
                    MomentDetail(moment: highlights, closeAction: { dismiss() }, isMonth: true)
                }
            }
        }
        .task(id: Calendar.current.dateInterval(of: .month, for: month)?.start) { await loadStories() }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var Backdrop: some View {
        let tint = chapters.indices.contains(page) ? chapters[page].tint : theme.color
        ZStack {
            LinearGradient(colors: [theme.color, PhotoCleanerStyle.surface, PhotoCleanerStyle.background],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [tint.opacity(0.6), .clear], center: .topTrailing, startRadius: 10, endRadius: 450)
        }
        .ignoresSafeArea()
        .animation(isMotionReduced ? nil : .smooth(duration: 0.5), value: tint)
    }

    @ViewBuilder
    private var Stories: some View {
        VStack(spacing: 12) {
            RecapProgress(page: page, count: chapters.count,
                          isPlaying: canPlay && !isPaused && !isAlbumOpen && !isSharing && phase == .active) {
                if canPlay && !isPaused { changePage(1) }
            }
            .id(page)
            .padding(.horizontal, 22)
            .accessibilityLabel("Monthly recap")
            .accessibilityValue("\(page + 1)/\(chapters.count)")

            /*
             */

            TabView(selection: $page) {
                ForEach(chapters.indices, id: \.self) { index in
                    story(chapters[index], index: index)
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .simultaneousGesture(DragGesture(minimumDistance: 18).onChanged { _ in isPaused = true })

            HStack {
                Button("Previous", systemImage: "chevron.left") { changePage(-1) }.disabled(page == 0)
                Spacer()
                Button("Share result", systemImage: "square.and.arrow.up") { isSharing = true }
                Spacer()
                Button("Next", systemImage: "chevron.right") { changePage(1) }
                    .disabled(page + 1 == chapters.count)
            }
            .labelStyle(.iconOnly)
            .photoControlStyle()
            .controlSize(.large)
            .padding(20)
        }
    }

    @ViewBuilder
    private func story(_ chapter: Chapter, index: Int) -> some View {
        ScrollView {
            VStack(spacing: 24) {
                if
                    chapter.isAlbum,
                    let highlights
                {
                    HomePreviews(items: highlights.items)
                        .scaleEffect(1.75)
                        .padding(.vertical, 36)
                } else {
                    Image(systemName: chapter.symbol)
                        .font(.system(size: 58, weight: .bold))
                        .frame(width: 140, height: 140)
                        .background(chapter.tint.gradient, in: .circle)
                        .overlay { Circle().strokeBorder(.white.opacity(0.33), lineWidth: 1.5) }
                        .shadow(color: chapter.tint.opacity(0.45), radius: 28)
                        .scaleEffect(isMotionReduced || index == page ? 1 : 0.82)
                        .animation(isMotionReduced ? nil : .snappy, value: page)
                        .accessibilityHidden(true)
                }
                VStack(spacing: 10) {
                    Text(chapter.value)
                        .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                        .multilineTextAlignment(.center)
                        .contentTransition(.numericText())
                    Text(chapter.title)
                        .font(.title3.bold())
                        .foregroundStyle(.white.opacity(0.85))
                    if let detail = chapter.detail {
                        Text(detail).font(.headline)
                    }
                }
                .accessibilityElement(children: .combine)

                if chapter.isAlbum {
                    Button("Best of the month", systemImage: "folder.badge.plus") { isAlbumOpen = true }
                        .photoControlStyle()
                        .controlSize(.large)
                }
            }
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
            .padding(24)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .defaultScrollAnchor(.center, for: .alignment)
    }

    /*
     MARK: - Actions
     */

    private func loadStories() async {
        guard
            let interval = Calendar.current.dateInterval(of: .month, for: month)
        else { return }

        let readings = await LibraryTimeline.shared.readings()
        let result = MonthlyStats(interval: interval, progress: progress, ledger: library.ledger, readings: readings)
        let best = await MediaMoment.best(of: month, catalog: library.catalog, kept: library.session.idsKept)
        guard
            !Task.isCancelled
        else { return }

        var stories = [
            Chapter(title: "Reviewed", value: result.reviewed.formatted(), symbol: "photo.stack.fill", tint: .indigo),
            Chapter(title: "Deleted", value: result.removed.formatted(), symbol: "trash.fill", tint: .pink),
            Chapter(title: "Deleted files and compression savings", value: result.savings.fileSizeTitle, symbol: "sparkles", tint: .teal)
        ]
        if let peak = result.peak {
            stories.append(Chapter(title: "Your busiest day", value: peak.day.formatted(.dateTime.month(.wide).day()),
                                   symbol: "flame.fill", tint: .orange, detail: String(localized: "Reviewed") + " · " + peak.count.formatted()))
        }
        if
            let entry = result.largest,
            let kind = CollectionKind(rawValue: entry.key)
        {
            let label: String = switch kind {
            case .photos: String(localized: "Photos")
            case .videos: String(localized: "Videos")
            default: kind.title
            }
            stories.append(Chapter(title: "Largest measured category", value: label, symbol: kind.symbol,
                                   tint: .blue, detail: entry.bytes.fileSizeTitle))
        }
        if let best {
            stories.append(Chapter(title: "Photos you kept from this month", value: best.items.count.formatted(),
                                   symbol: "heart.fill", tint: .pink, isAlbum: true))
        }
        page = 0
        highlights = best
        chapters = stories
        stats = result
    }

    private func changePage(_ amount: Int) {
        withAnimation(isMotionReduced ? nil : .snappy) {
            page = min(chapters.count - 1, max(0, page + amount))
        }
    }
}

private struct RecapProgress: View {

    /*
     MARK: - Properties
     */

    let page: Int
    let count: Int
    let isPlaying: Bool
    let advanceAction: () -> Void
    @State private var ticks = 0

    /*
     MARK: - Body
     */

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<count, id: \.self) { index in
                Capsule().fill(.white.opacity(0.24))
                    .overlay(alignment: .leading) {
                        if index == page {
                            Capsule().fill(.white)
                                .scaleEffect(x: ticks == 0 && !isPlaying ? 1 : max(0.08, Double(ticks) / 65), anchor: .leading)
                        } else if index < page {
                            Capsule().fill(.white)
                        }
                    }
            }
        }
        .frame(height: 5)
        .accessibilityElement(children: .ignore)
        .task(id: isPlaying) {
            guard
                isPlaying
            else { return }

            while ticks < 65 {
                do {
                    try await Task.sleep(for: .milliseconds(100))
                } catch { return }
                withAnimation(.linear(duration: 0.1)) { ticks += 1 }
            }
            if !Task.isCancelled { advanceAction() }
        }
    }
}
