import Photos
import SwiftUI

struct CollectionView: View {

    /*
     MARK: - Properties
     */

    let kind: CollectionKind
    var scope: Set<String>?
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var daysOld = 90
    @State private var isBattlePresented = false

    private var items: [PhotoItem] {
        let source = library.catalog.collections[kind, default: []]
        guard
            kind == .oldScreenshots,
            let cutoff = Calendar.current.date(byAdding: .day, value: -daysOld, to: .now)
        else { return source }

        return source.filter { ($0.asset.creationDate ?? .now) < cutoff }
    }

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if kind == .oldScreenshots {
                    Picker("Older than", selection: $daysOld) {
                        ForEach([90, 180, 365], id: \.self) { days in
                            Text("\(days) days").tag(days)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                if
                    kind.needsScan,
                    (CollectionKind.insights.contains(kind) && library.scan?.categories == nil) ||
                    library.scan == nil || (items.isEmpty && (library.scanProgress != nil || library.isScanPaused))
                {
                    ScrollView {
                        VStack(spacing: 16) { ScanPrompt }
                    }
                    .defaultScrollAnchor(.center, for: .alignment)
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollIndicators(.hidden)
                } else if items.isEmpty {
                    ContentUnavailableView("No matches", systemImage: kind.symbol, description: Text(explanation))
                } else if kind.isGrouped {
                    let groups = library.catalog.groups[kind, default: []]
                    let available = scope.map { ids in
                        groups.filter { group in group.items.allSatisfy { ids.contains($0.id) } }
                    } ?? groups
                    if available.isEmpty {
                        ContentUnavailableView("No matches", systemImage: kind.symbol)
                    } else {
                        ComparisonView(groups: available, isExact: kind == .duplicates, scope: scope)
                    }
                } else {
                    Text(explanation).font(.footnote).foregroundStyle(.secondary)
                    let volume = kind == .oldScreenshots ? MediaVolume(items) : library.catalog.volumes[kind]
                    Text("\(items.count) items · \(volume?.title ?? "")").font(.headline)
                    PhotoGrid(photos: items, idsSelected: .constant([]))
                    if items.contains(where: { !library.isProtected($0) }) {
                        Button("Swipe collection", systemImage: "rectangle.stack.fill") {
                            library.startCollection(kind.title, items: items, titleKey: kind.rawValue)
                            navigation.showSwipe()
                            dismiss()
                        }
                        .buttonStyle(PhotoActionStyle())
                    }
                }
            }
            .multilineTextAlignment(.center)
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { PhotoCleanerBackground() }
            .navigationTitle(kind.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if kind == .similar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Photo Battles", systemImage: "trophy.fill") { isBattlePresented = true }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $isBattlePresented) { PhotoBattlesView() }
        }
    }

    @ViewBuilder
    private var ScanPrompt: some View {
        Image(systemName: kind.symbol).font(.largeTitle)
        Text("Scan your library").font(.title.bold())
        Text(library.isCloudScanEnabled
             ? "Photos are compared on this device. Originals may download from iCloud."
             : "Photos are compared on this device. Turn on iCloud scanning in Settings to include cloud-only originals.")
            .foregroundStyle(PhotoCleanerStyle.secondaryText)
        if let progress = library.scanProgress {
            ProgressView(value: progress)
            if let seconds = library.scanSecondsRemaining {
                let duration = Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2))
                Text("About \(duration) left")
                    .font(.subheadline)
                    .monospacedDigit()
            }
            Button("Pause scan", action: library.stopScan).photoControlStyle()
        } else {
            Button(library.isScanPaused ? "Resume scan" : "Scan on device", action: library.startScan)
                .buttonStyle(PhotoActionStyle())
        }
    }

    private var explanation: LocalizedStringKey {
        switch kind {
        case .live: "Open a Live Photo to choose a frame and save a still."
        case .past: "A past date was detected. Check the booking before deleting."
        case .shortVideos: "Videos shorter than 10 seconds."
        case .largePhotos: "Photos of 10 MB or more. Scan to measure unknown sizes."
        case .documents, .receipts, .tickets, .codes, .memes, .dark, .bright: "Estimated on this device. Check each item before deleting."
        case .large: "Videos of 50 MB or more, largest first. Scan to check unknown local sizes."
        case .older: "Photos taken more than a year ago."
        case .blurry: "Possible blur or low detail. Check each shot before deleting."
        case .memories: "Taken on this date in previous years."
        case .favorites where library.isProtectingFavorites: "Favorites are protected. You can change this in Settings."
        case .duplicates, .similar: "Scan again after adding more photos or downloading originals."
        default: "Only items you’ve allowed PhotoCleaner to access appear here."
        }
    }
}
