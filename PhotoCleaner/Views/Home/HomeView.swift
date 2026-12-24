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
    @AppStorage("quickCleanCount") private var quickCleanCount = 20
    @AppStorage("dailyReviewGoal") private var dailyGoal = 20
    @State private var isChoosingSession = false
    @State private var isCompressing = false
    @State private var planSelected: SmartCleanPlan?
    @State private var collectionSelected: CollectionKind?
    @State private var collectionFilter = CollectionFilter.highlights
    @State private var isReportPresented = false
    @State private var isActivityPresented = false

    private var session: SwipeSession { library.session }

    /*
     MARK: - Body
     */

    var body: some View {
        PhotoPage(title: "PhotoCleaner") {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if library.photos.isEmpty {
                        EmptyLibrary
                    } else {
                        SmartCleanCard { planSelected = $0 }
                    }

                    if
                        !session.idsVisible.isEmpty,
                        !session.isQuick,
                        session.batch != nil || session.countReviewed > 0
                    {
                        Button(action: navigation.showSwipe) {
                            HStack {
                                Image(systemName: "play.circle.fill")
                                Text("Resume · \(session.title)")
                                Spacer()
                                Text("\(session.countReviewed)/\(session.ids.count)")
                            }
                            .font(.subheadline.bold())
                            .padding(16)
                            .photoGlass(in: .rect(cornerRadius: 20))
                        }
                        .buttonStyle(.plain)
                    }

                    /*
                     */

                    if !library.photos.isEmpty {
                        if session.batch == nil || session.isQuick || session.idsVisible.isEmpty {
                            QuickClean
                        }
                        Tools
                        ReportLink
                        ScanHeader
                        CollectionFilters
                        Collections
                        Memories
                    }
                    Activity
                }
                .padding(.bottom, 26)
            }
            .scrollIndicators(.hidden)
            .sheet(isPresented: $isChoosingSession) {
                SessionPicker()
            }
            .sheet(isPresented: $isCompressing) {
                CompressionView()
            }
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
    private var QuickClean: some View {
        let ids = session.getNextQuick(count: quickCleanCount)
        let count = ids.filter { !session.isReviewed($0) }.count
        Button {
            if ids.isEmpty {
                isActivityPresented = true
            } else {
                library.startQuick()
                navigation.showSwipe()
            }
        } label: {
            HStack(spacing: 14) {
                if !sizeText.isAccessibilitySize {
                    Image(.onboardingImageStep1)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 70)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(count < ids.count ? "Resume Quick Clean" : "Quick Clean")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                    Text(count == 0 ? "See your progress" : "^[\(count) photo](inflect: true) to review")
                        .font(.subheadline)
                        .foregroundStyle(PhotoCleanerStyle.secondaryText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: count == 0 ? "chart.bar.fill" : "play.fill")
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(theme.color.gradient, in: .circle)
                    .accessibilityHidden(true)
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .photoGlass(in: .rect(cornerRadius: 24), isInteractive: true)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var Tools: some View {
        let layout = sizeText.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            Button {
                isChoosingSession = true
            } label: {
                Label("Modes", systemImage: "square.grid.2x2.fill")
                    .frame(maxWidth: .infinity)
            }
            .accessibilityIdentifier("home-modes")

            Button {
                isCompressing = true
            } label: {
                Label("Compress", systemImage: "arrow.down.right.and.arrow.up.left")
                    .frame(maxWidth: .infinity)
            }
            .accessibilityIdentifier("home-compress")
        }
        .font(.subheadline.bold())
        .controlSize(.large)
        .foregroundStyle(theme.light)
        .photoControlStyle()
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
            .photoGlass(in: .rect(cornerRadius: 22), isInteractive: true)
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
                        .photoControlStyle()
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
                        collectionFilter = filter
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
        let kinds = collectionFilter.kinds
        let columns = sizeText.isAccessibilitySize ? 1 : 2
        LazyVStack(spacing: 12) {
            ForEach(Array(stride(from: 0, to: kinds.count, by: columns)), id: \.self) { start in
                HStack(spacing: 12) {
                    ForEach(kinds[start...].prefix(columns)) { kind in
                        let items = library.catalog.collections[kind, default: []]
                        Button { collectionSelected = kind } label: {
                            let isPending = (kind.needsScan && library.scan == nil) ||
                                (CollectionKind.insights.contains(kind) && library.scan?.categories == nil)
                            CollectionTile(kind: kind, items: items, volume: library.catalog.volumes[kind], isPending: isPending)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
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
                    Label("\(progress.streak) day streak", systemImage: "flame.fill")
                        .font(.footnote.bold())
                        .foregroundStyle(.orange)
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
            .padding(18)
            .photoGlass(in: .rect(cornerRadius: 24))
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
