import AVKit
import Combine
import SwiftUI

struct VideoMatchesView: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var pairs: [VideoComparison] = []
    @State private var processed = 0
    @State private var skipped = 0
    @State private var isRunning = false
    @State private var hasFinished = false

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            let videos = library.catalog.collections[.videos, default: []]
            ScrollView {
                LazyVStack(spacing: 16) {
                    Label("Compare videos", systemImage: "film.stack.fill").font(.title2.bold())
                    Text("Compare local videos by file contents and three frames. Similar clips can have different sound and scenes. Check both before deciding.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if isRunning {
                        ProgressView(value: Double(processed), total: Double(max(1, videos.count)))
                        Text("\(processed) of \(videos.count) analyzed")
                        Button("Cancel") { isRunning = false }.photoControlStyle()
                    } else {
                        Button(hasFinished ? "Rescan" : "Scan on device") { isRunning = true }
                            .buttonStyle(PhotoActionStyle()).disabled(videos.count < 2)
                        if videos.count < 2 || (hasFinished && pairs.isEmpty) {
                            ContentUnavailableView("No matches", systemImage: "film")
                        }
                    }
                    if skipped > 0 { Text("Unavailable · \(skipped)").foregroundStyle(.secondary) }
                    ForEach(pairs) { pair in
                        NavigationLink {
                            ClipComparisonView(pair: pair)
                        } label: {
                            HStack {
                                ForEach([pair.first.item, pair.second.item]) { item in
                                    PhotoImage(photo: item, style: .thumbnail)
                                        .frame(width: 60, height: 78).clipShape(.rect(cornerRadius: 12))
                                }
                                VStack(alignment: .leading) {
                                    Text(LocalizedStringKey(pair.kind.rawValue)).font(.headline)
                                    Text(pair.second.item.detailTitle).font(.caption)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                            }
                            .padding(12).photoGlass(in: .rect(cornerRadius: 20))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(20)
            }
            .background { PhotoCleanerBackground() }
            .toolbar { Button("Done") { dismiss() } }
            .task(id: isRunning) {
                guard
                    isRunning
                else { return }

                pairs = []
                hasFinished = false
                processed = 0
                skipped = 0
                let result = await VideoComparison.find(videos) { count, unavailable in
                    processed = count
                    skipped = unavailable
                }
                if !Task.isCancelled {
                    pairs = result
                    isRunning = false
                    hasFinished = true
                }
            }
            .onReceive(library.$photos.dropFirst()) { _ in
                isRunning = false
                pairs = []
                hasFinished = false
            }
        }
    }
}
