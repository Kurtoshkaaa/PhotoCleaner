import Photos
import SwiftUI

struct FirstReviewView: View {

    /*
     MARK: - Properties
     */

    static let key = "firstReviewPending"
    let continueAction: (SmartCleanPlan?) -> Void
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @AppStorage(CleanupFocus.key) private var focus: CleanupFocus = .space
    @State private var plan: SmartCleanPlan?
    @State private var count = 0
    @State private var isScanning = true
    @State private var hasContinued = false

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(spacing: 16) {
            ScrollView {
                VStack(spacing: 21) {
                    Label("Your cleanup plan", systemImage: "sparkles")
                        .font(.system(.headline, design: .rounded)).foregroundStyle(theme.light)
                    Summary
                    if let plan {
                        if plan.count > 0 {
                            VStack(spacing: 14) {
                                ForEach(focus.getSuggestions(for: plan)) { suggestion in
                                    row(suggestion)
                                }
                            }
                            .padding(18)
                            .photoGlass(in: .rect(cornerRadius: 28))
                        } else if !isScanning {
                            Label("No clear matches in this sample", systemImage: "checkmark.seal")
                                .font(.headline)
                        }
                    }

                    VStack(spacing: 8) {
                        if isScanning {
                            Label("Checking recent items on this device…", systemImage: "sparkle.magnifyingglass")
                                .symbolEffect(.pulse, isActive: !isMotionReduced)
                        }
                        if count > 0 {
                            Text("Based on \(count) recent items you shared. Each file is counted once. Nothing has been deleted.")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .font(.footnote.weight(.medium))
                }
                .multilineTextAlignment(.center)
                .padding(.vertical, 12)
            }
            .defaultScrollAnchor(.center, for: .alignment)
            .scrollIndicators(.hidden)

            Button { finish() } label: {
                Label("Continue to plans", systemImage: "arrow.right")
            }
            .buttonStyle(PhotoActionStyle())
            .accessibilityIdentifier("plan-continue")
        }
        .padding(.horizontal, 22).padding(.bottom, 12)
        .background { PhotoCleanerBackground() }
        .task(id: scenePhase) {
            plan = nil
            count = 0
            isScanning = true
            if scenePhase == .active { await prepare() }
        }
    }

    @ViewBuilder
    private var Summary: some View {
        VStack(spacing: 10) {
            Image(.splashLogo)
                .resizable().scaledToFit().frame(width: 104, height: 104)
                .padding(16)
                .background {
                    Circle().fill(theme.color.opacity(0.14))
                    Circle().strokeBorder(
                        AngularGradient(colors: [theme.light, .mint, theme.color, theme.light], center: .center),
                        lineWidth: 4
                    )
                }
                .accessibilityHidden(true)
            if
                let plan,
                plan.count > 0 || !isScanning
            {
                Text(plan.volume.bytes > 0 ? plan.volume.title : plan.count.formatted())
                    .font(.system(.largeTitle, design: .rounded, weight: .black))
                    .contentTransition(.numericText())
                Text(plan.volume.bytes > 0 ? "Potential savings" : "Items to review")
                    .font(.headline)
                    .foregroundStyle(theme.light)
            } else {
                ProgressView().tint(theme.light)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func row(_ suggestion: SmartCleanPlan.Suggestion) -> some View {
        HStack(spacing: 12) {
            Image(systemName: suggestion.kind.symbol)
                .font(.headline)
                .frame(width: 40, height: 40)
                .background(theme.color.opacity(0.22), in: .rect(cornerRadius: 14))
                .foregroundStyle(theme.light)
            Text(suggestion.kind.title).multilineTextAlignment(.leading)
            Spacer()
            Text(suggestion.items.count, format: .number)
                .font(.system(.title3, design: .rounded, weight: .bold))
        }
        .accessibilityElement(children: .combine)
    }

    /*
     MARK: - Actions
     */

    private func finish() {
        guard
            !hasContinued
        else { return }

        hasContinued = true
        continueAction(plan)
    }

    private func prepare() async {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard
            status == .authorized || status == .limited
        else {
            finish()
            return
        }

        let items = await FirstReviewSample.recent()
        guard
            !Task.isCancelled
        else { return }

        guard
            !items.isEmpty
        else {
            finish()
            return
        }

        let initial = await FirstReviewSample.prepare(items, scan: nil)
        if Task.isCancelled { return }
        count = items.count
        plan = initial
        let scan = try? await MediaScan.sample(items)
        if Task.isCancelled { return }
        let updated = await FirstReviewSample.prepare(items, scan: scan)
        guard
            !Task.isCancelled,
            PHPhotoLibrary.authorizationStatus(for: .readWrite) == status
        else { return }

        withAnimation(isMotionReduced ? nil : .snappy) {
            plan = updated
            isScanning = false
        }
    }
}

nonisolated enum FirstReviewSample {

    /*
     MARK: - Actions
     */

    @concurrent
    static func recent() async -> [PhotoItem] {
        let options = PHFetchOptions()
        options.includeAllBurstAssets = true
        options.fetchLimit = 240
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let assets = PHAsset.fetchAssets(with: options)
        let albumsProtected = PhotoProtection.load().albumIDs
        var items: [PhotoItem] = []
        for index in 0..<assets.count {
            if Task.isCancelled { return [] }
            let asset = assets.object(at: index)
            if !albumsProtected.isEmpty {
                let albums = PHAssetCollection.fetchAssetCollectionsContaining(asset, with: .album, options: nil)
                if (0..<albums.count).contains(where: { albumsProtected.contains(albums.object(at: $0).localIdentifier) }) {
                    continue
                }
            }
            if asset.mediaType == .image || asset.mediaType == .video {
                items.append(PhotoItem(asset: asset, bytes: PhotoItem.getSize(asset)))
            }
        }
        return items
    }

    // A returning visitor only needs recent suggestions. Reuse matching scan records
    // without fetching the entire library or starting another image analysis.
    @concurrent
    static func loadRecentPlan() async -> SmartCleanPlan? {
        let items = await recent()
        guard
            !items.isEmpty,
            !Task.isCancelled
        else { return nil }

        let scan = MediaLibrarySnapshot.loadSavedScan(for: items)
        let session = await SwipeSessionStore().load()
        guard
            !Task.isCancelled
        else { return nil }

        return await prepare(items, scan: scan, session: session)
    }

    @concurrent
    static func prepare(_ items: [PhotoItem], scan: ScanResult?, session: SwipeSession? = nil) async -> SmartCleanPlan {
        let sized = items.map { PhotoItem(asset: $0.asset, bytes: $0.bytes ?? scan?.sizes[$0.id]) }
        let catalog = MediaCatalog(items: sized, albums: [], scan: scan)
        return await SmartCleanPlan.prepare(
            catalog: catalog,
            keeping: (session?.idsKept ?? []).union((session?.later ?? [:]).keys),
            marked: session?.idsMarked ?? [],
            protectFavorites: UserDefaults.standard.object(forKey: "protectFavorites") as? Bool ?? true
        )
    }
}
