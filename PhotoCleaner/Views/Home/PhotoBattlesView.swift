import Photos
import SwiftUI

struct PhotoBattlesView: View {

    /*
     MARK: - Properties
     */

    var scope: Set<String>?
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @State private var groups: [MediaSection]?
    @State private var revision = UUID()
    @AppStorage(PhotoBattle.draftKey) private var draft = Data()
    @State private var draftGroup: MediaSection?
    @State private var selection: MediaSection?
    @State private var shouldResume = false

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    if let groups {
                        if groups.isEmpty {
                            EmptyState
                        } else {
                            if let draftGroup {
                                Button("Resume battle", systemImage: "play.circle.fill") {
                                    shouldResume = true
                                    selection = draftGroup
                                }
                                .buttonStyle(PhotoActionStyle())
                                .accessibilityIdentifier("battle-resume")
                            }
                            Label("Choose a set, then tap your favorite in each pair.", systemImage: "hand.tap.fill")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.secondary)
                            ForEach(groups) { group in
                                Button {
                                    shouldResume = false
                                    selection = group
                                } label: {
                                    cover(group)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    } else {
                        LibrarySkeleton()
                    }
                }
                .padding(20)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            .navigationTitle("Photo Battles")
            .navigationDestination(isPresented: Binding(
                get: { selection != nil },
                set: { if !$0 { selection = nil } }
            )) {
                if
                    let selection,
                    let game = PhotoBattle(identifiers: selection.items.map(\.id))
                {
                    BattleMatch(group: selection, game: game, shouldResume: shouldResume)
                }
            }
            .background { PhotoCleanerBackground() }
            .toolbar { Button("Done") { dismiss() } }
        }
        .onChange(of: selection?.id) {
            if selection == nil { revision = UUID() }
        }
        .onReceive(library.$catalog) { _ in revision = UUID() }
        .onReceive(library.$sessionRevision) { _ in revision = UUID() }
        .task(id: revision) {
            let result = await Self.getGroups(catalog: library.catalog, session: library.session, scope: scope,
                                              shouldProtectFavorites: library.isProtectingFavorites)
            if !Task.isCancelled {
                groups = result
                draftGroup = Self.getDraftGroup(draft, groups: result, catalog: library.catalog)
            }
        }
    }

    @ViewBuilder
    private var EmptyState: some View {
        VStack(spacing: 18) {
            ContentUnavailableView {
                Label("Photo Battles", systemImage: "trophy.fill")
            } description: {
                Text("You need at least two similar photos still to review. Protected and postponed photos are skipped.")
            }
            if let progress = library.scanProgress {
                ProgressView(value: progress)
                Button("Pause scan", action: library.stopScan).photoControlStyle()
            } else {
                Button(library.isScanPaused ? "Resume scan" : "Scan on device", action: library.startScan)
                    .buttonStyle(PhotoActionStyle())
                    .disabled(library.photos.isEmpty)
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func cover(_ group: MediaSection) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 4) {
                ForEach(group.items.prefix(3)) { item in
                    Color.clear.aspectRatio(0.92, contentMode: .fit)
                        .overlay { PhotoImage(photo: item, style: .thumbnail) }
                        .clipped()
                }
            }
            .clipShape(.rect(cornerRadius: 20))
            .overlay(alignment: .topLeading) {
                Label("\(group.items.count) items", systemImage: "photo.stack.fill")
                    .font(.caption.bold()).foregroundStyle(.white)
                    .padding(10).background(.black.opacity(0.65), in: .capsule).padding(9)
            }

            HStack {
                Label(group.title, systemImage: "trophy.fill")
                    .font(.headline).foregroundStyle(.primary)
                Spacer()
                Image(systemName: "arrow.right.circle.fill")
                    .font(.title).foregroundStyle(theme.light)
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 4)
        }
        .padding(10)
        .photoGlass(in: .rect(cornerRadius: 28), isInteractive: true)
        .accessibilityElement(children: .combine)
    }

    /*
     MARK: - Helpers
     */

    private static func getDraftGroup(_ data: Data, groups: [MediaSection], catalog: MediaCatalog) -> MediaSection? {
        let identifiers = PhotoBattle.getParticipants(data)
        guard
            let anchor = identifiers.first,
            let position = catalog.positionsSimilar[anchor],
            let matches = catalog.groups[.similar],
            matches.indices.contains(position),
            let group = groups.first(where: { $0.id == matches[position].id }),
            Set(identifiers).isSubset(of: group.items.map(\.id))
        else { return nil }

        let result = MediaSection(id: group.id, title: group.title, items: identifiers.compactMap { catalog.byID[$0] })
        return PhotoBattle.restore(data, versions: result.battleVersions) == nil ? nil : result
    }

    @concurrent
    private static func getGroups(catalog: MediaCatalog, session: SwipeSession, scope: Set<String>?,
                                  shouldProtectFavorites: Bool) async -> [MediaSection] {
        var results = [MediaSection]()
        for group in catalog.groups[.similar, default: []] {
            if Task.isCancelled { return [] }
            if let eligible = group.getBattleGroup(catalog: catalog, session: session, scope: scope,
                                                    shouldProtectFavorites: shouldProtectFavorites) {
                results.append(eligible)
            }
        }
        return results
    }
}

extension MediaSection {

    /*
     MARK: - Helpers
     */

    nonisolated var battleVersions: [String: Date] {
        Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0.asset.modificationDate ?? .distantPast) })
    }

    nonisolated func getBattleGroup(catalog: MediaCatalog, session: SwipeSession, scope: Set<String>? = nil,
                                    shouldProtectFavorites: Bool, startingWith anchor: String? = nil) -> Self? {
        var candidates = items.filter { item in
            (scope?.contains(item.id) ?? true) && !session.isReviewed(item.id) && session.later[item.id] == nil &&
            !catalog.idsImportant.contains(item.id) && !catalog.idsProtected.contains(item.id) &&
            !(shouldProtectFavorites && item.isFavorite)
        }
        guard
            candidates.count > 1
        else { return nil }

        if let anchor {
            guard
                let position = candidates.firstIndex(where: { $0.id == anchor })
            else { return nil }

            let current = candidates.remove(at: position)
            candidates.insert(current, at: 0)
        }
        return Self(id: id, title: candidates[0].dateTitle, items: candidates)
    }
}

struct BattleMatch: View {

    /*
     MARK: - Properties
     */

    let group: MediaSection
    @State var game: PhotoBattle
    var closeAction: (() -> Void)?
    var shouldResume = false
    @AppStorage(PhotoBattle.draftKey) private var draft = Data()
    @State private var shouldOfferResume = false
    @State private var hasCheckedDraft = false
    @State private var revisionSaved: Int?
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @AppStorage("swipeHaptic") private var haptic = SwipeHaptic.medium
    @State private var preview: PhotoItem?
    @Environment(\.isPrivateReview) private var isPrivateReview
    @State private var comparison: BattlePair?
    @Namespace private var transitionPair
    @State private var idsReady = Set<String>()
    @State private var idsExtra = Set<String>()
    @State private var hasChanged = false
    @State private var isSaving = false

    /*
     MARK: - Body
     */

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                if revisionSaved != nil {
                    Result
                } else {
                    if game.isFinished {
                        Finalists
                    } else {
                        Round
                    }
                    Button("Undo round", systemImage: "arrow.uturn.backward") {
                        idsExtra.removeAll()
                        game.undo()
                        ProductMetrics.record(.undo)
                    }
                    .photoControlStyle().controlSize(.large)
                    .disabled(!game.hasUndo || isSaving)
                }
            }
            .padding(18)
            .disabled(isSaving)
            .animation(isMotionReduced ? nil : .spring(duration: 0.36, bounce: 0.15), value: game.number)
            .sensoryFeedback(trigger: game.number) { _, _ in haptic.impact }
        }
        .id(revisionSaved)
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .background { PhotoCleanerBackground() }
        .navigationTitle(group.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let closeAction {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark", action: closeAction)
                        .disabled(isSaving)
                }
            }
        }
        .interactiveDismissDisabled(isSaving)
        .onAppear(perform: checkDraft)
        .onChange(of: game.number) { saveDraft() }
        .onChange(of: idsExtra) { saveDraft() }
        .alert("Resume battle?", isPresented: $shouldOfferResume) {
            Button("Resume battle", action: restoreDraft)
            Button("Start over") { draft = Data() }
        }
        .task(id: isSaving) {
            if isSaving { await apply() }
        }
        .fullScreenCover(item: $preview) { photo in PhotoPreview(photo: photo, isInspecting: true) }
        .fullScreenCover(item: $comparison) { pair in
            let comparison = BattleComparison(pair: pair) { identifier in
                self.comparison = nil
                if let identifier { game.choose(identifier, round: pair.round) }
            }
            if isMotionReduced {
                comparison
            } else {
                comparison.navigationTransition(.zoom(sourceID: "pair", in: transitionPair))
            }
        }
        .alert("Photos changed", isPresented: $hasChanged) {
            Button("OK", role: .cancel) { finish() }
        } message: {
            Text("Check your selection again before adding these photos to Review.")
        }
    }

    @ViewBuilder
    private var Result: some View {
        let keep = game.finalists.union(idsExtra)
        SessionFinish(
            title: "Battle complete", subtitle: group.title, symbol: "trophy.fill",
            countKept: keep.count, countMarked: group.items.count - keep.count, total: group.items.count,
            highlights: Array(group.items.filter { keep.contains($0.id) }.prefix(5))
        )
        Button("Done", action: finish).buttonStyle(PhotoActionStyle())
        if
            revisionSaved == library.sessionRevision,
            library.session.lastSwipe == group.items.first?.id
        {
            Button("Undo group", systemImage: "arrow.uturn.backward") {
                library.undo()
                revisionSaved = nil
                saveDraft()
            }
            .photoControlStyle().controlSize(.large)
            .disabled(library.isFavoriting || library.isDeleting)
        }
    }

    @ViewBuilder
    private var Round: some View {
        let round = game.number
        let pair = game.pair
        let isReady = idsReady.isSuperset(of: pair)
        VStack(spacing: 12) {
            Text("Which shot wins?")
                .font(.system(.title, design: .rounded, weight: .heavy))
                .multilineTextAlignment(.center)
            Text("Round \(round) of \(game.count)").monospacedDigit()
                .foregroundStyle(theme.light).font(.headline)
            ProgressView(value: Double(round), total: Double(game.count))
                .tint(theme.light)
        }

        HStack(alignment: .top, spacing: 10) {
            ForEach(pair, id: \.self) { identifier in
                if let photo = group.items.first(where: { $0.id == identifier }) {
                    contender(photo, round: round, isReady: isReady)
                        .transition(.opacity.combined(with: .scale(scale: isMotionReduced ? 1 : 0.94)))
                }
            }
        }
        .frame(maxWidth: 630)
        .matchedTransitionSource(id: "pair", in: transitionPair)

        if
            let identifierFirst = pair.first,
            let identifierSecond = pair.last,
            let first = group.items.first(where: { $0.id == identifierFirst }),
            let second = group.items.first(where: { $0.id == identifierSecond })
        {
            Button("Compare A/B", systemImage: "rectangle.split.2x1") {
                comparison = BattlePair(first: first, second: second, round: round)
            }
            .photoControlStyle()
            .controlSize(.large)
            .accessibilityIdentifier("battle-compare")
            .disabled(!isReady)
        }

        Button("Keep both", systemImage: "heart.fill") { game.keepBoth(round: round) }
            .buttonStyle(PhotoActionStyle())
            .disabled(!isReady)
        Text("You can check every choice before adding anything to Review.")
            .font(.footnote).multilineTextAlignment(.center).foregroundStyle(.secondary)
    }

    @ViewBuilder
    private func contender(_ photo: PhotoItem, round: Int, isReady: Bool) -> some View {
        let isChampion = game.hasUndo && game.winner == photo.id
        let number = (group.items.firstIndex { $0.id == photo.id } ?? 0) + 1
        let shape = RoundedRectangle(cornerRadius: 24)
        VStack(spacing: 10) {
            Color.clear.aspectRatio(0.58, contentMode: .fit)
                .overlay {
                    PhotoImage(photo: photo, style: .card) { ready in
                        if ready { idsReady.insert(photo.id) } else { idsReady.remove(photo.id) }
                    }
                }
                .clipShape(shape)
                .overlay { shape.strokeBorder(isChampion ? theme.light : .white.opacity(0.25), lineWidth: isChampion ? 3 : 1) }
                .overlay {
                    if
                        isReady,
                        !isPrivateReview
                    {
                        Button { game.choose(photo.id, round: round) } label: {
                            Color.clear.contentShape(shape)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHidden(true)
                    }
                }
                .overlay(alignment: .topLeading) {
                    if isChampion {
                        Image(systemName: "crown.fill")
                            .foregroundStyle(.yellow)
                            .padding(10).background(.black.opacity(0.66), in: .circle)
                            .padding(10)
                            .accessibilityLabel("Leading photo")
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    Button("Preview photo \(number)", systemImage: "arrow.up.left.and.arrow.down.right") { preview = photo }
                        .labelStyle(.iconOnly).photoControlStyle().controlSize(.large)
                        .buttonBorderShape(.circle).padding(10)
                }

            Button { game.choose(photo.id, round: round) } label: {
                Text("Choose").font(.headline)
                    .padding(.vertical, 14).frame(maxWidth: .infinity)
                    .photoGlass(in: .capsule, isInteractive: true)
            }
            .buttonStyle(.plain)
            .disabled(!isReady)
            .accessibilityLabel("Keep photo \(number)")
        }
    }

    @ViewBuilder
    private var Finalists: some View {
        let saved = game.finalists
        let keep = saved.union(idsExtra)
        let rest = group.items.filter { !keep.contains($0.id) }
        Label("Your finalists", systemImage: "trophy.fill")
            .font(.system(.title2, design: .rounded, weight: .heavy))
        Text("Keep \(keep.count) · Review \(rest.count) · \(MediaVolume(rest).title)")
            .font(.subheadline.bold()).foregroundStyle(theme.light)
        Text("Tap a photo to enlarge it. Use the checkmarks to keep more.")
            .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)

        LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: 10)], spacing: 10) {
            ForEach(group.items) { item in
                Button { preview = item } label: {
                    Color.clear.aspectRatio(1, contentMode: .fit)
                        .overlay { PhotoImage(photo: item, style: .thumbnail) }
                        .clipShape(.rect(cornerRadius: 19))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Photo from \(item.dateTitle)")
                .overlay(alignment: .topTrailing) {
                    if saved.contains(item.id) {
                        Image(systemName: "crown.fill").foregroundStyle(.yellow)
                            .padding(11).background(.black.opacity(0.66), in: .circle).padding(5)
                            .accessibilityLabel("Kept")
                    } else {
                        let isKept = keep.contains(item.id)
                        Button {
                            if isKept { idsExtra.remove(item.id) } else { idsExtra.insert(item.id) }
                        } label: {
                            Image(systemName: isKept ? "checkmark.circle.fill" : "circle")
                                .font(.title2.bold()).foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                                .background(isKept ? theme.color : .black.opacity(0.65), in: .circle)
                        }
                        .buttonStyle(.plain).padding(5)
                        .accessibilityLabel("Keep photo")
                        .accessibilityAddTraits(isKept ? .isSelected : [])
                    }
                }
            }
        }

        Button(rest.isEmpty ? "Keep all" : "Keep selected & review rest") {
            isSaving = true
        }
        .buttonStyle(PhotoActionStyle())
        .disabled(isSaving)
    }

    /*
     MARK: - Actions
     */

    private func checkDraft() {
        guard
            !hasCheckedDraft
        else { return }

        hasCheckedDraft = true
        guard
            let restored = PhotoBattle.restore(draft, versions: group.battleVersions),
            restored.game.identifiers == game.identifiers
        else { return }

        if shouldResume {
            restoreDraft()
        } else {
            shouldOfferResume = true
        }
    }

    private func restoreDraft() {
        guard
            let restored = PhotoBattle.restore(draft, versions: group.battleVersions),
            restored.game.identifiers == game.identifiers
        else { return }

        game = restored.game
        idsExtra = restored.extras
    }

    private func saveDraft() {
        guard
            revisionSaved == nil
        else { return }

        draft = game.getDraft(versions: group.battleVersions, extras: idsExtra) ?? Data()
    }

    private func finish() {
        if let closeAction {
            closeAction()
        } else {
            dismiss()
        }
    }

    private func apply() async {
        defer { isSaving = false }
        let keep = game.finalists.union(idsExtra)
        let ids = Set(group.items.map(\.id))
        let isUnchanged = await MediaSection.arePhotosCurrent(group.items, shouldProtectFavorites: library.isProtectingFavorites)
        if Task.isCancelled { return }
        guard
            isUnchanged,
            let anchor = group.items.first?.id,
            closeAction == nil || library.session.idsVisible.first == anchor,
            game.isFinished,
            !keep.isEmpty,
            keep.isSubset(of: ids),
            !library.isDeleting,
            !library.isFavoriting,
            let position = library.catalog.positionsSimilar[anchor],
            let groups = library.catalog.groups[.similar],
            groups.indices.contains(position),
            groups[position].id == group.id,
            ids.isSubset(of: groups[position].items.map(\.id)),
            group.items.allSatisfy({ item in
                !library.session.isReviewed(item.id) && library.session.later[item.id] == nil &&
                !library.isProtected(item) && !library.catalog.idsImportant.contains(item.id)
            }),
            library.finishBattle(ids, keeping: keep, anchor: anchor)
        else {
            hasChanged = true
            library.refresh()
            return
        }

        draft = Data()
        revisionSaved = library.sessionRevision
    }
}

extension MediaSection {

    /*
     MARK: - Validation
     */

    @concurrent
    static func arePhotosCurrent(_ items: [PhotoItem], shouldProtectFavorites: Bool) async -> Bool {
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: items.map(\.id), options: nil)
        guard
            assets.count == items.count
        else { return false }

        let versions = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0.asset.modificationDate ?? .distantPast) })
        return (0..<assets.count).allSatisfy { index in
            let asset = assets.object(at: index)
            return (!shouldProtectFavorites || !asset.isFavorite) &&
                versions[asset.localIdentifier] == (asset.modificationDate ?? .distantPast)
        }
    }
}
