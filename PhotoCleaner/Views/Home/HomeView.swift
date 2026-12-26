import SwiftUI

struct HomeView: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.dynamicTypeSize) private var sizeText
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @Environment(\.isPrivateReview) private var isPrivateReview
    @AppStorage(CleanupFocus.key) private var focus: CleanupFocus = .space
    @AppStorage("quickCleanCount") private var countQuick = 20
    @State private var quick = [PhotoItem]()
    @State private var revision = UUID()
    @State private var isShowingTools = false
    @State private var toolPending: HomeTool?
    @AppStorage(HomeTool.pinsKey) private var pins = ""
    @AppStorage("dailyReviewGoal") private var dailyGoal = 20
    @AppStorage("homeBlockOrder") private var order = ""
    @State private var isEditingHome = false
    @AppStorage(HomeBlock.hiddenKey) private var blocksHidden = ""
    @State private var isRefreshing = false
    @State private var tool: HomeTool?
    @State private var planSelected: SmartCleanPlan?
    @State private var collectionSelected: CollectionKind?
    @State private var collectionFilter = CollectionFilter.highlights
    @State private var isReportPresented = false
    @State private var isActivityPresented = false

    private var session: SwipeSession { library.session }

    private var shouldResume: Bool {
        !session.idsVisible.isEmpty && (session.batch != nil || session.countReviewed > 0)
    }

    private var blocks: [HomeBlock] {
        let hidden = HomeBlock.hidden(blocksHidden)
        let visible = HomeBlock.ordered(order, focus: focus).filter { !hidden.contains($0) }
        if
            visible.count > 1,
            library.catalog.collections[.memories]?.isEmpty != false
        {
            return visible.filter { $0 != .memories }
        }
        return visible
    }

    /*
     MARK: - Body
     */

    var body: some View {
        PhotoPage(title: "PhotoCleaner", hasBrandMark: true) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    let visible = blocks
                    let isReviewCombined = visible.starts(with: [.today, .actions])
                    Greeting
                    if library.photos.isEmpty {
                        EmptyLibrary
                    } else {
                        ForEach(visible, id: \.self) { block in
                            switch block {
                            case .today:
                                SmartCleanCard(
                                    focus: focus,
                                    isResuming: isReviewCombined && shouldResume,
                                    quick: isReviewCombined ? quick : [],
                                    openAction: { tool = $0 },
                                    previewAction: { planSelected = $0 }
                                )
                            case .actions:
                                actionLinks(isReviewCombined: isReviewCombined)
                            case .reports:
                                VStack(spacing: 0) {
                                    Activity
                                    Divider().padding(.horizontal, 16)
                                    ReportLink
                                }
                                .photoGlass(in: .rect(cornerRadius: 24))
                            case .groups:
                                ScanHeader
                                CollectionFilters
                                Collections
                            case .memories:
                                Memories
                            }
                        }
                    }
                }
                .padding(.bottom, 26)
            }
            .scrollIndicators(.hidden)
            .onReceive(library.$sessionRevision) { _ in revision = UUID() }
            .onChange(of: countQuick) { revision = UUID() }
            .onChange(of: focus, initial: true) {
                switch focus {
                case .screenshots: collectionFilter = .screenshots
                case .videos: collectionFilter = .videos
                case .similar: collectionFilter = .photos
                case .organize, .space: collectionFilter = .highlights
                }
            }
            .task(id: revision) {
                let items = await Self.getQuickItems(session, count: countQuick, catalog: library.catalog)
                if !Task.isCancelled { quick = items }
            }
            .refreshable {
                isRefreshing = true
                defer { isRefreshing = false }
                await library.refreshAndWait()
            }
            .overlay(alignment: .top) {
                if isRefreshing {
                    Image(.splashLogo)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 46, height: 46)
                        .padding(6)
                        .photoGlass(in: .circle)
                        .accessibilityLabel("Loading photos…")
                        .transition(isMotionReduced ? .opacity : .scale.combined(with: .opacity))
                        .allowsHitTesting(false)
                }
            }
            .animation(isMotionReduced ? nil : .snappy, value: isRefreshing)
            .onChange(of: navigation.destination, initial: true) {
                switch navigation.destination {
                case "week": isReportPresented = true
                case "daily", "streak": isActivityPresented = true
                case "memories": collectionSelected = .memories
                default:
                    if let route = HomeTool(rawValue: navigation.destination) { tool = route }
                }
                navigation.destination = ""
            }
            .sheet(isPresented: $isEditingHome) { HomeEditor(order: $order) }
            .sheet(isPresented: $isShowingTools, onDismiss: launchPendingTool) {
                ToolCatalogView { chosen in
                    toolPending = chosen
                    isShowingTools = false
                }
            }
            .onChange(of: tool) {
                if
                    let tool,
                    !isPrivateReview
                {
                    ProductMetrics.recordTool(tool.rawValue)
                }
            }
            .sheet(item: $tool, content: toolScreen)
            .sheet(item: $planSelected) { plan in
                SmartCleanReview(plan: plan)
            }
            .sheet(item: $collectionSelected) { kind in
                CollectionView(kind: kind)
            }
            .sheet(isPresented: $isReportPresented) { WeeklyReportView() }
            .sheet(isPresented: $isActivityPresented) {
                ActivityView(progress: session.progress)
            }
        }
    }

    @ViewBuilder
    private func toolScreen(_ selection: HomeTool) -> some View {
        switch selection {
        case .calendar: TimeMachineView()
        case .best: ReverseSwipeView()
        case .studio: ScreenshotStudioView()
        case .scan: LibraryScanView()
        case .challenge: DailyChallengeView()
        case .modes: SessionPicker()
        case .battle: PhotoBattlesView()
        case .rules: SavedRulesView()
        case .events: MomentsView()
        case .videos: VideoMatchesView()
        case .compress: CompressionView()
        case .new: NewMediaView()
        case .storage: StorageInsightsView()
        case .duplicates: CollectionView(kind: .duplicates)
        case .blurry: CollectionView(kind: .blurry)
        case .similar: CollectionView(kind: .similar)
        case .screenshots: CollectionView(kind: .screenshots)
        case .oldScreens: CollectionView(kind: .oldScreenshots)
        case .large: CollectionView(kind: .large)
        case .allVideos: CollectionView(kind: .videos)
        case .live: CollectionView(kind: .live)
        case .safeShare: SafeSharePicker()
        case .screenshotTimeline: ScreenshotTimelineView()
        case .deferred: DeferredReviewView()
        case .habits: HabitSuggestionsView()
        case .albums: MagicAlbumsView()
        case .wrapped: MonthlyRecap(month: library.catalog.day, progress: session.progress)
        case .protection:
            NavigationStack {
                ProtectionView()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { tool = nil }
                        }
                    }
            }
        case .textIndex:
            NavigationStack {
                TextSearchSettings()
                    .toolbar { Button("Done") { tool = nil } }
            }
        }
    }

    /*
     MARK: - Actions
     */

    @concurrent
    private static func getQuickItems(_ session: SwipeSession, count: Int, catalog: MediaCatalog) async -> [PhotoItem] {
        let ids = session.getNextQuick(count: count)
        return ids.filter { !session.isReviewed($0) }.compactMap { catalog.byID[$0] }
    }

    private func launchPendingTool() {
        guard
            let toolPending
        else { return }

        self.toolPending = nil
        tool = toolPending
    }

    /*
     MARK: - Content
     */

    @ViewBuilder
    private var Greeting: some View {
        let layout = sizeText >= .accessibility3
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout())
        layout {
            let hour = Calendar.current.component(.hour, from: .now)
            Label(hour < 6 || hour >= 18 ? "Good evening" : hour < 12 ? "Good morning" : "Good afternoon",
                  systemImage: hour < 6 || hour >= 18 ? "moon.stars.fill" : "sun.max.fill")
                .font(.system(.headline, design: .rounded, weight: .bold))
                .foregroundStyle(theme.light)
            if sizeText < .accessibility3 { Spacer() }
            HStack(spacing: 8) {
                if library.photos.isEmpty || !blocks.contains(.actions) {
                    Button("All tools", systemImage: "square.grid.2x2.fill") { isShowingTools = true }
                        .labelStyle(.iconOnly)
                        .photoControlStyle()
                        .accessibilityIdentifier("home-tools")
                }
                Button("Customize Home", systemImage: "slider.horizontal.3") { isEditingHome = true }
                    .labelStyle(.iconOnly)
                    .photoControlStyle()
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
    }

    @ViewBuilder
    private func actionLinks(isReviewCombined: Bool) -> some View {
        let shortcuts = HomeTool.getPins(pins, focus: focus)
        if !isReviewCombined {
            if shouldResume {
                Session
            } else if !quick.isEmpty {
                QuickClean
            }
        }

        /*
         */

        HomeTools(tool: $tool) { isShowingTools = true }
        if
            !library.additions.items.isEmpty,
            !shortcuts.contains(.new)
        {
            NewLink
        }
        if
            !session.later.isEmpty,
            !shortcuts.contains(.deferred)
        {
            LaterCard()
        }
        if
            let challenge = library.challenge,
            !shortcuts.contains(.challenge)
        {
            Button { tool = .challenge } label: {
                HStack(spacing: 14) {
                    Image(systemName: challenge.symbol).font(.title2.bold())
                        .foregroundStyle(theme.light)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Daily challenge").font(.headline)
                        Text(challenge.title).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                }
                .multilineTextAlignment(.leading)
                .padding(16)
                .photoGlass(in: .rect(cornerRadius: 22), isInteractive: true)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("home-challenge")
        }
        PinnedRulesRow()
    }

    @ViewBuilder
    private var QuickClean: some View {
        Button {
            library.startQuick()
            navigation.showSwipe()
        } label: {
            HStack(spacing: 14) {
                if !sizeText.isAccessibilitySize {
                    HomePreviews(items: quick)
                }
                VStack(alignment: .leading, spacing: 5) {
                    Text("Quick Clean")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                    Text("^[\(quick.count) photo](inflect: true) to review")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "play.fill")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(theme.color.gradient, in: .circle)
                    .accessibilityHidden(true)
            }
            .multilineTextAlignment(.leading)
            .padding(14)
            .photoGlass(in: .rect(cornerRadius: 24), isInteractive: true)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home-quick")
    }

    @ViewBuilder
    private var Session: some View {
        Button(action: navigation.showSwipe) {
            HStack(spacing: 14) {
                if !sizeText.isAccessibilitySize {
                    HomePreviews(items: library.photosVisible)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Resume · \(session.title)")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                    Text("\(session.countReviewed) of \(session.ids.count) reviewed")
                        .font(.footnote.weight(.medium)).foregroundStyle(.secondary)
                    ProgressView(value: Double(session.countReviewed), total: Double(max(session.ids.count, 1)))
                        .tint(theme.light)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "play.circle.fill")
                    .font(.title)
                    .foregroundStyle(theme.light)
            }
            .multilineTextAlignment(.leading)
            .padding(16)
            .photoGlass(in: .rect(cornerRadius: 24), isInteractive: true)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home-resume")
    }

    @ViewBuilder
    private var NewLink: some View {
        let new = library.additions
        Button { tool = .new } label: {
            HStack(spacing: 12) {
                if
                    !new.items.isEmpty,
                    !sizeText.isAccessibilitySize
                {
                    HomePreviews(items: Array(new.items.prefix(3)))
                } else {
                    Image(systemName: "photo.badge.plus")
                        .font(.title3.bold())
                        .foregroundStyle(theme.light)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Only new").font(.headline)
                    if !new.items.isEmpty {
                        Text("\(new.items.count) items · \(new.volume.title)")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Image(systemName: new.items.isEmpty ? "bell.badge" : "chevron.right")
                    .foregroundStyle(theme.light)
            }
            .padding(16)
            .photoGlass(in: .rect(cornerRadius: 22), isInteractive: true)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home-new")
    }

    @ViewBuilder
    private var EmptyLibrary: some View {
        VStack(spacing: 10) {
            Image(.onboardingImageStep1)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 160)
                .accessibilityHidden(true)
            Text("Your library is empty").font(.title3.bold())
            Text("Add photos or videos in Photos to start reviewing them.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .photoGlass(in: .rect(cornerRadius: 28))
    }

    @ViewBuilder
    private var ReportLink: some View {
        Button { isReportPresented = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "chart.xyaxis.line")
                    .font(.title2.bold()).foregroundStyle(theme.light)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Weekly report").font(.headline)
                    Text("Unreviewed this week · \(library.weekly.items.count)")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.bold())
            }
            .multilineTextAlignment(.leading)
            .padding(16)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("weekly-report")
    }

    @ViewBuilder
    private var ScanHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Collections")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if
                    let scan = library.scan,
                    !scan.isPartial,
                    !library.isScanPaused,
                    library.scanProgress == nil,
                    library.smartClean.count > 0
                {
                    Button("Rescan", systemImage: "arrow.clockwise", action: library.startScan)
                        .labelStyle(.iconOnly)
                        .photoControlStyle().controlSize(.large)
                }
            }
            if
                let scan = library.scan,
                scan.unavailable > 0
            {
                Text("^[\(scan.unavailable) item](inflect: true) unavailable or only partly scanned.")
                    .font(.footnote)
                    .foregroundStyle(PhotoCleanerStyle.secondaryText)
            }
        }
        .padding(.top, 4)
    }

    @ViewBuilder
    private var CollectionFilters: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(CollectionFilter.allCases, id: \.self) { filter in
                    let isSelected = collectionFilter == filter
                    Button {
                        withAnimation(isMotionReduced ? nil : .snappy) { collectionFilter = filter }
                    } label: {
                        Text(LocalizedStringKey(filter.rawValue))
                            .font(.subheadline.bold())
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .foregroundStyle(isSelected ? Color.white : Color.primary)
                            .photoGlass(in: .capsule, tint: isSelected ? theme.color : nil, isInteractive: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private var Collections: some View {
        let kinds = collectionFilter.kinds.filter { kind in
            collectionFilter != .highlights || isScanPending(for: kind) || library.catalog.collections[kind]?.isEmpty == false
        }
        if kinds.isEmpty {
            Label("No new suggestions.", systemImage: "checkmark.circle")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        } else {
            collectionTiles(kinds)
        }
    }

    private func isScanPending(for kind: CollectionKind) -> Bool {
        (kind.needsScan && library.scan == nil) ||
            (CollectionKind.insights.contains(kind) && library.scan?.categories == nil)
    }

    @ViewBuilder
    private func collectionTiles(_ kinds: [CollectionKind]) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 12) {
                ForEach(kinds) { kind in
                    let items = library.catalog.collections[kind, default: []]
                    Button { collectionSelected = kind } label: {
                        CollectionTile(kind: kind, items: items, volume: library.catalog.volumes[kind], isPending: isScanPending(for: kind))
                            .frame(width: sizeText.isAccessibilitySize ? 252 : 172)
                    }
                    .buttonStyle(.plain)
                }
            }
            .scrollTargetLayout()
            .padding(.vertical, 4)
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
        .id(collectionFilter)
        .transition(.opacity)
    }

    @ViewBuilder
    private var Memories: some View {
        let items = library.catalog.collections[.memories, default: []]
        Button { collectionSelected = .memories } label: {
            HStack(spacing: 14) {
                if let first = items.first {
                    PhotoImage(photo: first, style: .thumbnail)
                        .frame(width: 74, height: 74)
                        .clipShape(.rect(cornerRadius: 18))
                } else {
                    Image(systemName: "calendar").font(.title).foregroundStyle(theme.light)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("On this day").font(.headline)
                    Text(Date.now, format: .dateTime.month(.wide).day())
                    Text(items.isEmpty ? "No past memories today" : "\(items.count) memories")
                        .font(.footnote).foregroundStyle(PhotoCleanerStyle.secondaryText)
                }
                Spacer()
                Image(systemName: "chevron.right")
            }
            .padding(16)
            .photoGlass(in: .rect(cornerRadius: 24))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var Activity: some View {
        let progress = session.progress
        Button { isActivityPresented = true } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Daily goal").font(.headline)
                    Spacer()
                    if progress.streak > 0 {
                        Label("\(progress.streak) day streak", systemImage: "flame.fill")
                            .font(.footnote.bold())
                            .foregroundStyle(.orange)
                    }
                }
                ProgressView(value: Double(min(progress.today, dailyGoal)), total: Double(dailyGoal))
                    .tint(theme.light)
                HStack {
                    if progress.today >= dailyGoal {
                        Label("Goal reached · \(progress.today) reviewed today", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(theme.light)
                    } else {
                        Text("\(progress.today) of \(dailyGoal) reviewed today")
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                }
                .font(.subheadline)
            }
            .multilineTextAlignment(.leading)
            .padding(16)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

private struct CollectionTile: View {

    /*
     MARK: - Properties
     */

    let kind: CollectionKind
    let items: [PhotoItem]
    let volume: MediaVolume?
    let isPending: Bool

    @Environment(\.cleanerTheme) private var theme

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Image(systemName: kind.symbol)
                    .font(.title2)
                    .foregroundStyle(theme.light)
                Spacer()
                ZStack {
                    ForEach(Array(items.prefix(3).enumerated().reversed()), id: \.element.id) { index, photo in
                        PhotoImage(photo: photo, style: .thumbnail)
                            .frame(width: 44, height: 48)
                            .clipShape(.rect(cornerRadius: 10))
                            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.65)) }
                            .rotationEffect(.degrees(Double(index) * 9 - 5))
                            .offset(x: CGFloat(index) * -8)
                    }
                }
                .frame(width: 64, height: 54, alignment: .trailing)
                .accessibilityHidden(true)
            }
            Text(kind.title)
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            Text(isPending ? "Scan to find" : items.isEmpty ? "No items" : "\(items.count) · \(volume?.title ?? "")")
                .font(.caption.weight(.medium))
                .foregroundStyle(PhotoCleanerStyle.secondaryText)
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .photoGlass(in: .rect(cornerRadius: 23))
    }
}

#Preview {
    RootView()
        .environmentObject(SubscriptionStore())
}
