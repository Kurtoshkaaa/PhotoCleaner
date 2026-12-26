import SwiftUI

struct ComparisonView: View {

    /*
     MARK: - Properties
     */

    let groups: [MediaSection]
    let isExact: Bool
    var scope: Set<String>?

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @State private var groupID: String?
    @State private var comparedID: String?
    @State private var selections: [String: Set<String>] = [:]
    @State private var copies: [PhotoItem] = []
    @State private var isPreviewPresented = false
    @State private var isReasonPresented = false
    @State private var hasChanged = false

    private var index: Int { groups.firstIndex { $0.id == groupID } ?? 0 }

    /*
     MARK: - Body
     */

    var body: some View {
        if groups.indices.contains(index) {
            let group = groups[index]
            let items = getOrderedItems(in: group)
            if
                let first = items.first,
                let second = items.dropFirst().first
            {
                let compared = items.dropFirst().first(where: { $0.id == comparedID }) ?? second
                let plan = getPlan(in: group, recommended: first.id)
                ScrollView {
                    VStack(spacing: 12) {
                        GroupNavigation
                        recommendation(first)

                        /*
                         */

                        ComparisonPair(first: first, second: compared,
                                       secondNumber: (items.firstIndex { $0.id == compared.id } ?? 1) + 1,
                                       plan: plan) { identifier in
                            toggleKeep(identifier, in: group, plan: plan)
                        }
                        .id([first.id, compared.id])

                        if items.count > 2 {
                            alternatives(items, compared: compared, plan: plan)
                        }

                        /*
                         */

                        actions(group, plan: plan)
                    }
                    .padding(.bottom, 8)
                }
                .scrollBounceBehavior(.basedOnSize)
                .onAppear { groupID = group.id }
                .navigationDestination(isPresented: $isPreviewPresented) {
                    DuplicateReviewPreview(photos: copies, submitAction: reviewCopies)
                }
                .alert("Photos changed", isPresented: $hasChanged) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text("Check your selection again before adding these photos to Review.")
                }
            }
        }
    }

    @ViewBuilder
    private var GroupNavigation: some View {
        HStack {
            Button("Previous group", systemImage: "chevron.left") { changeGroup(-1) }
                .disabled(index == 0)
            Spacer()
            Text("Group \(index + 1) of \(groups.count)")
                .font(.system(.headline, design: .rounded, weight: .bold))
                .monospacedDigit()
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button("Next group", systemImage: "chevron.right") { changeGroup(1) }
                .disabled(index + 1 == groups.count)
        }
        .labelStyle(.iconOnly)
        .photoControlStyle()
        .buttonBorderShape(.circle)
        .controlSize(.large)
    }

    @ViewBuilder
    private func recommendation(_ photo: PhotoItem) -> some View {
        Group {
            if photo.isFavorite {
                Label("Photo 1 · Favorite", systemImage: "heart.fill")
            } else if isExact {
                Label("Identical file contents", systemImage: "square.on.square")
            } else if let reason = library.scan?.recommendations[photo.id] {
                let reasonLocalized = String(localized: String.LocalizationValue(reason))
                Button {
                    isReasonPresented = true
                } label: {
                    HStack {
                        Label("Best shot · Photo 1 · \(reasonLocalized)", systemImage: "sparkles")
                        Image(systemName: "info.circle")
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .photoGlass(in: .rect(cornerRadius: 16), isInteractive: true)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Why this shot?")
                .alert("Why this shot?", isPresented: $isReasonPresented) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text("We compare sharpness, lighting and detail on your device. When faces are visible, open eyes can also help a shot stand out. You choose what to keep.")
                }
            } else {
                Label("Similar shots", systemImage: "photo.stack")
            }
        }
        .font(.subheadline.bold())
        .foregroundStyle(theme.light)
    }

    @ViewBuilder
    private func alternatives(_ items: [PhotoItem], compared: PhotoItem, plan: ComparisonPlan) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Compare with")
                .font(.subheadline.bold())
            ScrollView(.horizontal) {
                LazyHStack(spacing: 8) {
                    ForEach(items.enumerated().dropFirst(), id: \.element.id) { index, item in
                        let isSelected = item.id == compared.id
                        Button { comparedID = item.id } label: {
                            PhotoImage(photo: item, style: .thumbnail)
                                .frame(width: 62, height: 68)
                                .clipShape(.rect(cornerRadius: 14))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 14)
                                        .strokeBorder(isSelected ? theme.light : .clear, lineWidth: 3)
                                }
                                .overlay(alignment: .bottomTrailing) {
                                    if plan.locked.contains(item.id) || plan.keep.contains(item.id) {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(.white, theme.color)
                                            .padding(5)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Compare photo 1 with photo \(index + 1)")
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func actions(_ group: MediaSection, plan: ComparisonPlan) -> some View {
        if !plan.canApply && plan.keep.isEmpty && plan.review.isEmpty {
            Label("Group reviewed", systemImage: "checkmark.circle.fill")
            Button("Open Review", action: showReview)
                .buttonStyle(PhotoActionStyle())
        } else {
            if plan.hasKeeper {
                let remaining = group.items.filter { plan.review.contains($0.id) }
                Text("Keep \(plan.keep.count + plan.locked.count) · Review \(remaining.count) · \(MediaVolume(remaining).title)")
                    .font(.subheadline.weight(.medium))
            } else {
                Text("Choose at least one photo to keep.")
                    .font(.subheadline)
                    .foregroundStyle(theme.light)
            }

            Button(plan.review.isEmpty ? "Keep all" : "Keep selected & review rest") {
                apply(plan, to: group)
            }
            .buttonStyle(PhotoActionStyle())
            .disabled(!plan.canApply)
        }

        if isExact {
            Button("Review copies across all groups", systemImage: "square.stack.3d.up", action: previewCopies)
                .font(.subheadline.bold())
                .foregroundStyle(theme.light)
                .padding(.vertical, 12)
        }
    }

    /*
     MARK: - Actions
     */

    private func changeGroup(_ direction: Int) {
        let destination = index + direction
        guard
            groups.indices.contains(destination)
        else { return }

        comparedID = nil
        groupID = groups[destination].id
    }

    private func toggleKeep(_ identifier: String, in group: MediaSection, plan: ComparisonPlan) {
        var keep = plan.keep
        if !keep.insert(identifier).inserted {
            keep.remove(identifier)
        }
        selections[group.id] = keep
    }

    private func apply(_ plan: ComparisonPlan, to group: MediaSection) {
        guard
            plan.canApply,
            let current = getCurrentGroups().first(where: { $0.id == group.id }),
            let recommended = getOrderedItems(in: current).first,
            getPlan(in: current, recommended: recommended.id) == plan,
            library.queueForReview(group.items.filter { plan.review.contains($0.id) }, duplicateIDs: isExact ? plan.review : [])
        else {
            hasChanged = true
            return
        }

        if !plan.keep.isEmpty { library.review(plan.keep, decision: .keep) }
        selections[group.id] = nil
        if index + 1 < groups.count {
            changeGroup(1)
        } else {
            showReview()
        }
    }

    private func previewCopies() {
        copies = getCopies(in: getCurrentGroups())
        isPreviewPresented = true
    }

    private func reviewCopies(_ selected: Set<String>) {
        let current = getCurrentGroups()
        let extras = Set(getCopies(in: current).map(\.id))
        guard
            !selected.isEmpty,
            selected.isSubset(of: extras),
            library.queueForReview(copies.filter { selected.contains($0.id) }, duplicateIDs: selected)
        else {
            isPreviewPresented = false
            hasChanged = true
            return
        }

        // Save the representative only for groups included in this confirmation.
        // Deselected extras remain unreviewed.
        let survivors = current.filter { group in
            group.items.contains { selected.contains($0.id) }
        }.flatMap(\.items).filter { item in
            !extras.contains(item.id) && !library.session.isReviewed(item.id) && !library.isProtected(item)
        }
        if !survivors.isEmpty { library.review(Set(survivors.map(\.id)), decision: .keep) }
        showReview()
    }

    private func showReview() {
        navigation.showReview()
        dismiss()
    }

    /*
     MARK: - Helpers
     */

    private func getCurrentGroups() -> [MediaSection] {
        let source = library.catalog.groups[isExact ? .duplicates : .similar, default: []]
        guard
            let scope
        else { return source }

        return source.filter { group in group.items.allSatisfy { scope.contains($0.id) } }
    }

    private func getCopies(in source: [MediaSection]) -> [PhotoItem] {
        DuplicateSelection.extraCopies(
            in: source, keeping: library.session.idsKept.union(selections.values.joined()),
            marked: library.session.idsMarked.union(library.catalog.idsImportant).union(library.catalog.idsProtected), protectFavorites: library.isProtectingFavorites
        )
    }

    private func getOrderedItems(in group: MediaSection) -> [PhotoItem] {
        let available = group.items.filter { !library.session.idsMarked.contains($0.id) }
        let first = available.first { library.session.idsKept.contains($0.id) }
            ?? available.first(where: \.isFavorite)
            ?? available.first
        guard
            let first
        else { return group.items }

        return [first] + group.items.filter { $0.id != first.id }
    }

    private func getImportantSelection(_ group: MediaSection, recommended: String) -> Set<String>? {
        let important = Set(group.items.map(\.id)).intersection(library.catalog.idsImportant)
        return important.isEmpty ? nil : important.union([recommended])
    }

    private func getPlan(in group: MediaSection, recommended: String) -> ComparisonPlan {
        ComparisonPlan(
            members: Set(group.items.map(\.id)),
            protected: Set(group.items.filter(library.isProtected).map(\.id)),
            saved: library.session.idsKept, marked: library.session.idsMarked,
            recommended: recommended,
            selection: selections[group.id] ?? getImportantSelection(group, recommended: recommended)
        )
    }
}
