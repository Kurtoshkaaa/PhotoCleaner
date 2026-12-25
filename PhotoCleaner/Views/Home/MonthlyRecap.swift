import SwiftUI

struct MonthlyRecap: View {

    /*
     MARK: - Properties
     */

    let month: Date
    let progress: ReviewActivity
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @State private var page = 0
    @State private var highlights: MediaMoment?

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            if let interval = Calendar.current.dateInterval(of: .month, for: month) {
                let days = library.ledger.days.filter { interval.contains($0.id) }
                let removed = days.reduce(0) { $0 + $1.count }
                let savings = days.reduce(Int64(0)) { $0 + $1.removed }
                let reviewed = progress.reviewed(in: interval)
                let values = [reviewed.formatted(), removed.formatted(), savings.fileSizeTitle]
                VStack(spacing: 16) {
                    HStack {
                        ForEach(0..<3, id: \.self) { index in
                            Capsule().fill(index <= page ? Color.white : .white.opacity(0.23)).frame(height: 5)
                        }
                    }.padding(.horizontal, 22)
                    TabView(selection: $page) {
                        ForEach(0..<3, id: \.self) { index in
                            ScrollView {
                                VStack(spacing: 24) {
                                    Text(month, format: .dateTime.month(.wide).year()).font(.title3.weight(.bold))
                                    Image(systemName: ["photo.stack.fill", "trash.fill", "sparkles"][index])
                                        .font(.system(size: 68))
                                        .padding(32)
                                        .background(.white.opacity(0.13), in: .circle)
                                        .symbolEffect(.bounce, options: .nonRepeating, value: !isMotionReduced && page == index)
                                    Text(values[index])
                                        .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                                    Text(index == 0 ? "Reviewed" : index == 1 ? "Deleted files" : "Deleted files and compression savings")
                                        .font(.title3.bold())
                                    Text("PhotoCleaner").font(.headline)
                                }
                                .multilineTextAlignment(.center).padding(24)
                            }
                            .defaultScrollAnchor(.center, for: .alignment)
                            .tag(index)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    if let highlights {
                        NavigationLink {
                            MomentDetail(moment: highlights, closeAction: { dismiss() }, isMonth: true)
                        } label: {
                            HStack(spacing: 12) {
                                if let first = highlights.items.first {
                                    PhotoImage(photo: first, style: .thumbnail)
                                        .frame(width: 54, height: 54).clipShape(.rect(cornerRadius: 13))
                                }
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Best of the month").font(.headline)
                                    Text("Create album · \(highlights.items.count)").font(.subheadline)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                            }
                            .padding(12).photoGlass(in: .rect(cornerRadius: 22), isInteractive: true)
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 22)
                    }
                    HStack {
                        Button("Previous", systemImage: "chevron.left") { changePage(-1) }.disabled(page == 0)
                        Spacer()
                        ShareLink(item: String(localized: "\(reviewed) reviewed · \(removed) removed · \(savings.fileSizeTitle)")) {
                            Image(systemName: "square.and.arrow.up")
                        }.accessibilityLabel("Share result")
                        Spacer()
                        Button("Next", systemImage: "chevron.right") { changePage(1) }.disabled(page == 2)
                    }
                    .labelStyle(.iconOnly).photoControlStyle().controlSize(.large).padding(20)
                }
                .foregroundStyle(.white)
                .background(LinearGradient(colors: [theme.color, page == 1 ? .pink.opacity(0.52) : .indigo, .black],
                                           startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea())
                .toolbar { Button("Done") { dismiss() } }
            }
        }
        .task(id: month) {
            highlights = await MediaMoment.best(of: month, catalog: library.catalog, kept: library.session.idsKept)
        }
        .preferredColorScheme(.dark)
    }

    /*
     MARK: - Actions
     */

    private func changePage(_ amount: Int) {
        withAnimation(isMotionReduced ? nil : .snappy) {
            page = min(2, max(0, page + amount))
        }
    }
}
