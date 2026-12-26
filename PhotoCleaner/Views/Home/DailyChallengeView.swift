import SwiftUI

struct DailyChallengeView: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @State private var isPlaying = false
    @State private var scope = Set<String>()
    @State private var isComparing = false
    @AppStorage("dailyReviewGoal") private var goal = 20

    /*
     MARK: - Body
     */

    var body: some View {
        Group {
            if let challenge = library.challenge {
                if challenge.category == nil {
                    WeeklyReportView()
                } else {
                    NavigationStack {
                        VStack(alignment: .leading, spacing: 14) {
                            VStack(alignment: .leading, spacing: 12) {
                                Text(library.catalog.day, format: .dateTime.weekday(.wide).month(.wide).day())
                                    .font(.subheadline.weight(.medium))
                                Label(challenge.title, systemImage: challenge.symbol)
                                    .font(.system(.title2, design: .rounded, weight: .bold))
                                let today = library.session.progress.today
                                ProgressView(value: Double(min(goal, today)), total: Double(max(1, goal))).tint(.white)
                                Text("\(today) of \(goal) reviewed today").font(.subheadline.bold())
                            }
                            .padding(18)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(theme.color.gradient, in: .rect(cornerRadius: 24))
                            PhotoGrid(photos: challenge.items, isLibrary: true, idsSelected: .constant([]))
                            Button {
                                start(challenge)
                            } label: {
                                Label(challenge.category == .similar ? "Photo Battles" : challenge.category == .duplicates ? "Duplicates" : "Swipe",
                                      systemImage: "play.fill")
                            }
                            .buttonStyle(PhotoActionStyle())
                        }
                        .padding(16)
                        .background { PhotoCleanerBackground() }
                        .navigationTitle("Daily challenge")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { Button("Done") { dismiss() } }
                    }
                }
            } else {
                ProgressView()
            }
        }
        .sheet(isPresented: $isPlaying) { PhotoBattlesView(scope: scope) }
        .sheet(isPresented: $isComparing) { CollectionView(kind: .duplicates, scope: scope) }
        .onChange(of: navigation.sectionSelected) { dismiss() }
    }

    /*
     MARK: - Actions
     */

    private func start(_ challenge: DailyChallenge) {
        switch challenge.category {
        case .similar:
            scope = Set(challenge.items.map(\.id))
            isPlaying = true
        case .duplicates:
            scope = Set(challenge.items.map(\.id))
            isComparing = true
        default:
            library.startCollection(challenge.title, items: challenge.items, titleKey: challenge.category?.rawValue)
            dismiss()
            navigation.showSwipe()
        }
    }
}
