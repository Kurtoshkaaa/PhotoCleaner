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
    @State private var collectionSelected: CollectionKind?
    @State private var isActivityPresented = false

    private var session: SwipeSession { library.session }

    /*
     MARK: - Body
     */

    var body: some View {
        PhotoPage(title: "PhotoCleaner") {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Storage
                    if library.photos.isEmpty {
                        EmptyLibrary
                    } else {
                        QuickClean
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
                        ScanHeader
                        Collections
                        Memories
                    }
                    Activity
                }
                .padding(.bottom, 26)
            }
            .scrollIndicators(.hidden)
            .sheet(item: $collectionSelected) { kind in
                CollectionView(kind: kind)
            }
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
    private var Storage: some View {
        if let storage = library.storage {
            let layout = sizeText.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 20))
            layout {
                StorageRing(snapshot: storage)
                VStack(alignment: .leading, spacing: 6) {
                    Text("iPhone storage")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(PhotoCleanerStyle.secondaryText)
                    Text("\(storage.used.fileSizeTitle) used")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .contentTransition(.numericText())
                        .animation(isMotionReduced ? nil : .snappy, value: storage.used)
                    Text("\(storage.free.fileSizeTitle) free of \(storage.total.fileSizeTitle)")
                        .font(.footnote)
                        .foregroundStyle(PhotoCleanerStyle.secondaryText)

                    Button(action: navigation.showReview) {
                        Label(session.idsMarked.isEmpty ? "Review trash" : "Review · \(library.volumeMarked.title)", systemImage: "trash.fill")
                            .font(.footnote.bold())
                            .foregroundStyle(theme.light)
                            .padding(.vertical, 14)
                            .contentShape(.rect)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(18)
            .photoGlass(in: .rect(cornerRadius: 28))
        }
    }

    @ViewBuilder
    private var QuickClean: some View {
        let ids = session.nextQuick
        let count = ids.filter { !session.isReviewed($0) }.count
        Button {
            if ids.isEmpty {
                isActivityPresented = true
            } else {
                library.startQuick()
                navigation.showSwipe()
            }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Quick Clean")
                        .font(.system(.title2, design: .rounded, weight: .heavy))
                    Text(count == 0 ? "All caught up" : "^[\(count) photo](inflect: true) to review")
                        .font(.subheadline.weight(.medium))
                    Label(ids.isEmpty ? "See progress" : count < ids.count ? "Continue" : "Start", systemImage: "arrow.right")
                        .font(.subheadline.bold())
                        .padding(.horizontal, 15)
                        .padding(.vertical, 9)
                        .photoGlass(in: .capsule)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !sizeText.isAccessibilitySize {
                    Image(.onboardingImageStep1)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 126, height: 119)
                        .accessibilityHidden(true)
                }
            }
            .padding(18)
            .background(
                .linearGradient(colors: [theme.color, theme.color.opacity(0.34)], startPoint: .topLeading, endPoint: .bottomTrailing),
                in: .rect(cornerRadius: 28)
            )
            .overlay { RoundedRectangle(cornerRadius: 28).strokeBorder(.white.opacity(0.19)) }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var ScanHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Collections")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                Spacer()
                if library.scanProgress != nil {
                    Button("Stop", action: library.stopScan)
                        .photoControlStyle()
                } else {
                    Button(library.scan == nil ? "Scan" : "Rescan", systemImage: "sparkles", action: library.startScan)
                        .photoControlStyle()
                        .disabled(library.photos.isEmpty)
                }
            }
            if let fraction = library.scanProgress {
                ProgressView("Scanning on device", value: fraction)
                    .tint(theme.light)
            } else if let report = library.scan {
                if report.isPartial {
                    Text("Some items changed. Rescan to include them.")
                }
                if report.unavailable > 0 {
                    Text("\(report.unavailable) items unavailable or only partly scanned.")
                }
            } else {
                Text("Scan on device to find duplicates, similar shots and blurry photos.")
            }
        }
        .font(.footnote)
        .padding(.top, 4)
    }

    @ViewBuilder
    private var Collections: some View {
        let kinds = CollectionKind.allCases.filter { $0 != .photos && $0 != .memories }
        let columns = sizeText.isAccessibilitySize ? 1 : 2
        LazyVStack(spacing: 12) {
            ForEach(Array(stride(from: 0, to: kinds.count, by: columns)), id: \.self) { start in
                HStack(spacing: 12) {
                    ForEach(kinds[start...].prefix(columns)) { kind in
                        let items = library.catalog.collections[kind, default: []]
                        Button { collectionSelected = kind } label: {
                            CollectionTile(kind: kind, items: items, volume: library.catalog.volumes[kind], isPending: kind.needsScan && library.scan == nil)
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
                ProgressView(value: Double(min(progress.today, 20)), total: 20)
                    .tint(theme.light)
                HStack {
                    if progress.today >= 20 {
                        Label("Goal reached · \(progress.today) reviewed today", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(theme.light)
                    } else {
                        Text("\(progress.today) of 20 reviewed today")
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
            Text(kind.rawValue)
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
