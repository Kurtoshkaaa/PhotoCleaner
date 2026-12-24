import SwiftUI

struct SpaceGoalView: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var amount = 1_000.0
    @State private var isCustom = false
    @State private var route: CleanupRoute?
    @State private var isCompressing = false

    private var remaining: Int64 {
        let ledger = library.ledger
        let completed = ledger.target == target && !ledger.isComplete ? ledger.completed : 0
        return max(0, target - library.volumeMarked.bytes - completed)
    }

    private var target: Int64 { Int64(amount) * 1_000_000 }

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Image(systemName: "scope")
                        .font(.largeTitle.bold()).foregroundStyle(theme.light)
                    Text(target.fileSizeTitle)
                        .font(.system(.largeTitle, design: .rounded, weight: .black))
                        .contentTransition(.numericText())
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())]) {
                        ForEach([500, 1000, 5000, 10000], id: \.self) { value in
                            let isSelected = !isCustom && amount == Double(value)
                            Button {
                                isCustom = false
                                amount = Double(value)
                            } label: {
                                Text((Int64(value) * 1_000_000).fileSizeTitle)
                                    .font(.headline).frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .photoGlass(in: .capsule, tint: isSelected ? theme.color : nil)
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }
                    }
                    Toggle("Custom goal", isOn: $isCustom)
                        .onChange(of: isCustom) {
                            if !isCustom { amount = 1000 }
                        }
                    if isCustom {
                        Slider(value: $amount, in: 100...50_000, step: 100)
                            .accessibilityLabel("Space goal")
                            .accessibilityValue(target.fileSizeTitle)
                    }

                    /*
                     */

                    Plan
                    Text("Selected files count toward the preview. Only confirmed deletions and compression savings count toward your goal.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if library.ledger.hasGoal {
                        Button("Clear goal") {
                            library.setGoal(0)
                            dismiss()
                        }
                        .photoControlStyle()
                    }
                }
                .padding(20)
            }
            .safeAreaInset(edge: .bottom) {
                Button(remaining == 0 ? "Review trash" : "Start cleanup", systemImage: "arrow.right", action: startGoal)
                    .buttonStyle(PhotoActionStyle())
                    .accessibilityIdentifier("goal-start")
                    .disabled(route == nil)
                    .padding()
            }
            .navigationTitle("Space goal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Close", systemImage: "xmark") { dismiss() } }
            .background { PhotoCleanerBackground() }
            .sheet(isPresented: $isCompressing) { CompressionView() }
            .task(id: library.smartClean.id) {
                let updated = await CleanupRoute.prepare(plan: library.smartClean, catalog: library.catalog,
                                                         session: library.session, shouldProtect: library.isProtectingFavorites)
                if !Task.isCancelled { route = updated }
            }
            .onAppear {
                let value = library.ledger.target
                if value > 0 {
                    amount = Double(value) / 1_000_000
                    isCustom = ![500, 1000, 5000, 10000].contains(Int(amount))
                }
            }
        }
    }

    @ViewBuilder
    private var Plan: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your cleanup plan").font(.headline)
            if let route {
                let count = route.countNeeded(for: remaining)
                if count > 0 {
                    Text("Start with \(count) files · \(route.getVolumeTitle(for: count))")
                        .foregroundStyle(theme.light)
                } else if remaining > 0 {
                    Text("No suggestions yet. Scan your library or try compression.")
                        .foregroundStyle(.secondary)
                }
            }
            if !library.session.idsMarked.isEmpty {
                LabeledContent("In trash", value: library.volumeMarked.title)
            }
            ForEach(library.smartClean.suggestions) { suggestion in
                LabeledContent {
                    Text(suggestion.volume.title).monospacedDigit()
                } label: {
                    Label(suggestion.kind.title, systemImage: suggestion.kind.symbol)
                }
            }
            if library.smartClean.volume.bytes < remaining {
                Text("Review large files or compress videos to get closer to your goal.")
                    .foregroundStyle(.secondary)
            }
            Button("Compress", systemImage: "arrow.down.right.and.arrow.up.left") {
                isCompressing = true
            }
            .photoControlStyle()
        }
        .font(.subheadline)
        .padding(18)
        .photoGlass(in: .rect(cornerRadius: 24))
    }

    /*
     MARK: - Actions
     */

    private func startGoal() {
        if library.ledger.target != target || library.ledger.isComplete {
            library.setGoal(target)
        }
        let ledger = library.ledger
        if ledger.completed + library.volumeMarked.bytes >= target {
            navigation.showReview()
        } else {
            let items = route?.identifiers.compactMap(library.getItem).filter {
                !library.session.isReviewed($0.id) && !library.catalog.idsImportant.contains($0.id) && !library.isProtected($0)
            } ?? []
            if !items.isEmpty {
                library.startCollection(String(localized: "Space goal"), items: items, titleKey: "Space goal")
                navigation.showSwipe()
            } else if library.scanProgress == nil {
                library.startScan()
            }
        }
        dismiss()
    }
}
