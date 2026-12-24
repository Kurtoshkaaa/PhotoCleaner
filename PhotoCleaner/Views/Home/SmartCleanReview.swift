import SwiftUI

struct SmartCleanReview: View {

    /*
     MARK: - Properties
     */

    let plan: SmartCleanPlan

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced

    @State private var idsSelected: Set<String>
    @State private var volumeSelected: MediaVolume
    @State private var photoPreview: PhotoItem?
    @State private var isOutdated = false

    /*
     MARK: - Init
     */

    init(plan: SmartCleanPlan) {
        self.plan = plan
        _idsSelected = State(initialValue: plan.idsSuggested)
        _volumeSelected = State(initialValue: plan.suggestions.first(where: { $0.kind == .duplicates })?.volume ?? MediaVolume([]))
    }

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    Label(
                        plan.idsSuggested.isEmpty
                            ? "Choose items to review. Tap any thumbnail for a closer look."
                            : "Only exact copies are preselected. At least one copy stays in each group.",
                        systemImage: "checkmark.shield.fill"
                    )
                    .font(.subheadline)
                    .foregroundStyle(PhotoCleanerStyle.secondaryText)

                    /*
                     */

                    ForEach(plan.suggestions) { suggestion in
                        section(suggestion)
                    }
                }
                .padding(20)
            }
            .safeAreaInset(edge: .bottom) { Actions }
            .background { PhotoCleanerBackground() }
            .navigationTitle("Smart Clean")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
            .fullScreenCover(item: $photoPreview) { photo in
                PhotoPreview(photo: photo, isInspecting: true)
            }
            .alert("Suggestions changed", isPresented: $isOutdated) {
                Button("Back to Home") { dismiss() }
            } message: {
                Text("Your library changed. Open Smart Clean again to review the latest suggestions.")
            }
        }
    }

    @ViewBuilder
    private var Actions: some View {
        VStack(spacing: 8) {
            Button(action: sendToReview) {
                Text("Add to Review · \(idsSelected.count)")
                    .contentTransition(.numericText())
            }
            .buttonStyle(PhotoActionStyle())
            .disabled(idsSelected.isEmpty || library.isDeleting)
            .accessibilityIdentifier("smart-add")
            Text(idsSelected.isEmpty ? "Nothing is deleted here." : "\(volumeSelected.title) selected. Nothing is deleted here.")
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(PhotoCleanerStyle.secondaryText)
                .contentTransition(.numericText())
        }
        .animation(isMotionReduced ? nil : .snappy(duration: 0.2), value: idsSelected.count)
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(PhotoCleanerStyle.background)
    }

    @ViewBuilder
    private func section(_ suggestion: SmartCleanPlan.Suggestion) -> some View {
        let isSelected = suggestion.items.allSatisfy { idsSelected.contains($0.id) }
        let heading = VStack(alignment: .leading, spacing: 4) {
            Text(suggestion.kind.title)
                .font(.system(.title3, design: .rounded, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            Text("\(suggestion.items.count) · \(suggestion.volume.title)")
                .font(.subheadline)
                .foregroundStyle(PhotoCleanerStyle.secondaryText)
        }
        let button = Button(isSelected ? "Clear" : "Select all") {
            setSelection(!isSelected, for: suggestion)
        }
        .photoControlStyle()
        .accessibilityLabel("\(isSelected ? String(localized: "Clear") : String(localized: "Select all")) \(suggestion.kind.title)")

        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    heading.fixedSize()
                    Spacer()
                    button.fixedSize()
                }
                VStack(alignment: .leading, spacing: 8) {
                    heading
                    button
                }
            }

            /*
             */

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 94), spacing: 7)], spacing: 7) {
                ForEach(suggestion.items) { item in
                    thumbnail(item)
                }
            }
        }
    }

    @ViewBuilder
    private func thumbnail(_ photo: PhotoItem) -> some View {
        let isSelected = idsSelected.contains(photo.id)
        Button { photoPreview = photo } label: {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { PhotoImage(photo: photo, style: .thumbnail) }
                .overlay { if isSelected { Color.black.opacity(0.18) } }
                .clipShape(.rect(cornerRadius: 16))
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 16).strokeBorder(theme.light, lineWidth: 2)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if photo.isVideo {
                        Label(photo.durationTitle, systemImage: "play.fill")
                            .font(.caption.bold())
                            .padding(6)
                            .background(.black.opacity(0.55), in: .capsule)
                            .padding(5)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Preview \(photo.dateTitle), \(photo.resolutionTitle)")
        .overlay(alignment: .topTrailing) {
            Button { toggleSelection(photo) } label: {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title2.bold())
                    .foregroundStyle(.white, theme.color)
                    .background(.black.opacity(0.35), in: .circle)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Select \(photo.dateTitle), \(photo.resolutionTitle)")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }

    /*
     MARK: - Actions
     */

    private func toggleSelection(_ photo: PhotoItem) {
        let direction = idsSelected.insert(photo.id).inserted ? 1 : -1
        if direction < 0 { idsSelected.remove(photo.id) }
        if let bytes = photo.bytes {
            volumeSelected.bytes += Int64(direction) * bytes
        } else {
            volumeSelected.countUnknown += direction
        }
    }

    private func setSelection(_ isSelected: Bool, for suggestion: SmartCleanPlan.Suggestion) {
        var selection = idsSelected
        if isSelected {
            selection.formUnion(suggestion.items.map(\.id))
        } else {
            selection.subtract(suggestion.items.map(\.id))
        }
        idsSelected = selection
        volumeSelected = MediaVolume(plan.suggestions.flatMap(\.items).filter { selection.contains($0.id) })
    }

    private func sendToReview() {
        // A previous duplicate could now be the only copy and still appear in Screenshots.
        var selected: [PhotoItem] = []
        for suggestion in plan.suggestions {
            let items = suggestion.items.filter { idsSelected.contains($0.id) }
            if items.isEmpty { continue }
            let current = library.smartClean.suggestions.first { $0.kind == suggestion.kind }
            let eligible = Set(current?.items.map(\.id) ?? [])
            guard
                items.allSatisfy({ eligible.contains($0.id) })
            else {
                isOutdated = true
                return
            }

            selected.append(contentsOf: items)
        }

        guard
            !idsSelected.isEmpty,
            selected.count == idsSelected.count,
            library.queueForReview(selected, duplicateIDs: idsSelected.intersection(plan.idsSuggested))
        else {
            isOutdated = true
            return
        }

        navigation.showReview()
        dismiss()
    }
}
