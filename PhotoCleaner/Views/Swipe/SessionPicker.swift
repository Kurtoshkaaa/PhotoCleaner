import Photos
import SwiftUI

struct SessionPicker: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var sizeText
    @Environment(\.isPrivateReview) private var isPrivateReview
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverEnabled
    @AppStorage("swipeReversed") private var isReversed = false
    @AppStorage("swipeUp") private var up = SwipeShortcut.favorite
    @AppStorage("swipeDown") private var down = SwipeShortcut.tomorrow
    @AppStorage("quickCleanCount") private var countQuick = 20
    @State private var modeRequested: SwipeMode?
    @State private var messageUnavailable: LocalizedStringKey = ""
    @State private var isUnavailable = false
    @State private var detent = PresentationDetent.large

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            List {
                ShortSessions
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())

                /*
                 */

                Section {
                    ForEach(SwipeMode.allCases.filter { $0 != .timed }) { mode in
                        modeButton(mode)
                    }

                    Button {
                        library.showAll()
                        openSwipe()
                    } label: {
                        Label("All photos", systemImage: "photo.stack")
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(isReversed ? "Swipe left to keep and right for trash." : "Swipe left for trash and right to keep.")
                        Label(LocalizedStringKey(up.rawValue), systemImage: "arrow.up")
                        Label(LocalizedStringKey(down.rawValue), systemImage: "arrow.down")
                        if isPrivateReview {
                            Text("Hold to reveal")
                        } else if
                            !isVoiceOverEnabled,
                            !sizeText.isAccessibilitySize,
                            library.session.timeRemaining == nil
                        {
                            Text("Tap to hide or show controls. Hold or double-tap to zoom.")
                        } else if !isVoiceOverEnabled {
                            Text("Hold or double-tap to zoom.")
                        }
                    }
                }

                /*
                 */

                Section("Collections") {
                    ForEach(CollectionKind.allCases.filter { $0 != .photos }) { kind in
                        let items = library.catalog.collections[kind, default: []]
                        if !items.isEmpty {
                            collection(kind.title, symbol: kind.symbol, items: items, titleKey: kind.rawValue)
                        }
                    }
                }
                sections("Albums", groups: library.catalog.albums)
                sections("Months", groups: library.catalog.months)
                sections("Years", groups: library.catalog.years)
            }
            .disabled(modeRequested != nil)
            .scrollContentBackground(.hidden)
            .background { PhotoCleanerBackground() }
            .navigationTitle("Swipe modes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("Close", systemImage: "xmark") { dismiss() }
            }
        }
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .task(id: modeRequested) {
            if let modeRequested { await start(modeRequested) }
        }
        .alert("Nothing to review", isPresented: $isUnavailable) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(messageUnavailable)
        }
    }

    @ViewBuilder
    private var ShortSessions: some View {
        let quick = library.session.getNextQuick(count: countQuick)
        let remaining = quick.filter { !library.session.isReviewed($0) }.count
        let layout = sizeText.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))

        layout {
            Button {
                library.startQuick()
                openSwipe()
            } label: {
                sessionTile(title: "Quick Clean", symbol: "bolt.fill", color: theme.color) {
                    if remaining == 0 {
                        Text("All caught up")
                    } else {
                        Text("Remaining: \(remaining)")
                    }
                }
            }
            .disabled(remaining == 0)
            .opacity(remaining == 0 ? 0.6 : 1)

            Button {
                modeRequested = .timed
            } label: {
                sessionTile(title: "60 Seconds", symbol: "timer", color: PhotoCleanerStyle.coral) {
                    if modeRequested == .timed {
                        ProgressView()
                    } else {
                        Text("Beat the clock")
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func sessionTile<Detail: View>(title: LocalizedStringKey, symbol: String, color: Color, @ViewBuilder detail: () -> Detail) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol)
                .font(.title2.bold())
                .accessibilityHidden(true)
            Text(title)
                .font(.system(.headline, design: .rounded, weight: .bold))
            Spacer(minLength: 0)
            detail().font(.footnote)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .photoGlass(in: .rect(cornerRadius: 22), tint: color, isInteractive: true)
    }

    @ViewBuilder
    private func modeButton(_ mode: SwipeMode) -> some View {
        Button {
            modeRequested = mode
        } label: {
            HStack(spacing: 12) {
                Image(systemName: mode.symbol)
                    .font(.headline)
                    .foregroundStyle(theme.light)
                    .frame(width: 30)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(mode.title)
                        .font(.headline)
                    Text(mode.subtitle)
                        .font(.footnote)
                        .foregroundStyle(PhotoCleanerStyle.secondaryText)
                }
                Spacer(minLength: 0)
                if modeRequested == mode {
                    ProgressView()
                } else {
                    Image(systemName: "chevron.right")
                        .font(.footnote.bold())
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, 4)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    /*
     MARK: - Actions
     */

    private func start(_ mode: SwipeMode) async {
        defer { modeRequested = nil }
        let identifiers = await Self.getIdentifiers(mode, catalog: library.catalog, session: library.session,
                                                    isProtectingFavorites: library.isProtectingFavorites)
        guard
            !Task.isCancelled
        else { return }

        let items = identifiers.compactMap(library.getItem).filter {
            !library.isProtected($0) && !library.session.isReviewed($0.id) && library.session.later[$0.id] == nil
        }
        guard
            !items.isEmpty
        else {
            messageUnavailable = mode == .spaceSaver
                ? "Scan your library to measure file sizes, then try Space Saver again."
                : "No unreviewed items match this mode. Try another selection or review past decisions in History."
            isUnavailable = true
            return
        }

        if mode == .timed {
            library.startTimedSession(items.map(\.id))
        } else {
            library.startCollection(mode.title, items: items, titleKey: mode.rawValue)
        }
        openSwipe()
    }

    private func openSwipe() {
        dismiss()
        navigation.showSwipe()
    }

    /*
     MARK: - Helpers
     */

    @concurrent
    private static func getIdentifiers(_ mode: SwipeMode, catalog: MediaCatalog, session: SwipeSession,
                                       isProtectingFavorites: Bool) async -> [String] {
        var candidates: [SwipeMode.Candidate] = []
        let source = mode == .videos ? catalog.collections[.videos, default: []] : catalog.collections[.photos, default: []]
        let items = mode == .spaceSaver ? source + catalog.collections[.videos, default: []] : source
        for item in items {
            if Task.isCancelled { return [] }
            guard
                !session.isReviewed(item.id),
                session.later[item.id] == nil,
                !catalog.idsProtected.contains(item.id),
                !isProtectingFavorites || !item.isFavorite
            else { continue }

            candidates.append(.init(id: item.id, date: item.asset.creationDate,
                                    bytes: catalog.byID[item.id]?.bytes, isVideo: item.isVideo, isScreenshot: item.isScreenshot))
        }
        return mode.getItems(candidates).map(\.id)
    }

    @ViewBuilder
    private func sections(_ title: LocalizedStringKey, groups: [MediaSection]) -> some View {
        if !groups.isEmpty {
            Section(title) {
                ForEach(groups) { group in
                    collection(group.title, symbol: "rectangle.stack", items: group.items)
                }
            }
        }
    }

    @ViewBuilder
    private func collection(_ title: String, symbol: String, items: [PhotoItem], titleKey: String? = nil) -> some View {
        Button {
            library.startCollection(title, items: items, titleKey: titleKey)
            openSwipe()
        } label: {
            HStack {
                Label(title, systemImage: symbol)
                Spacer()
                Text(items.count, format: .number).foregroundStyle(.secondary)
            }
        }
    }
}

private extension SwipeMode {

    /*
     MARK: - Properties
     */

    var symbol: String {
        switch self {
        case .timed: "timer"
        case .random: "shuffle"
        case .month: "calendar"
        case .timeMachine: "clock.arrow.circlepath"
        case .spaceSaver: "internaldrive.fill"
        case .screenshots: "camera.viewfinder"
        case .videos: "video.fill"
        }
    }

    var subtitle: LocalizedStringKey {
        switch self {
        case .timed: "Beat the clock"
        case .random: "Shuffle your remaining photos"
        case .month: "Photos taken this month"
        case .timeMachine: "Past years, oldest first"
        case .spaceSaver: "Largest known files first"
        case .screenshots: "Review your oldest screenshots first"
        case .videos: "Videos and screen recordings"
        }
    }
}
