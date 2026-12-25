import SwiftUI

struct SavedRulesView: View {

    /*
     MARK: - Properties
     */

    @Environment(\.dismiss) private var dismiss
    @State private var draft: SavedRule?
    @State private var selected: SavedRule?
    @Environment(\.cleanerTheme) private var theme
    private let book = RuleBook.shared

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button("Create rule", systemImage: "plus.circle.fill") { draft = SavedRule() }
                        .foregroundStyle(theme.light)
                        .accessibilityIdentifier("create-rule")
                    ForEach(book.rules) { rule in
                        HStack {
                            Button { selected = rule } label: {
                                Label(rule.name, systemImage: rule.isPinned ? "pin.fill" : "square.stack")
                                    .font(.headline)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            Menu {
                                Button("Edit rule", systemImage: "pencil") { draft = rule }
                                Button(rule.isPinned ? "Unpin" : "Pin to Home", systemImage: "pin") {
                                    var copy = rule
                                    copy.isPinned.toggle()
                                    book.save(copy)
                                }
                                Button("Remove rule", systemImage: "trash", role: .destructive) { book.remove(rule) }
                            } label: {
                                Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
                            }
                            .accessibilityLabel("Edit rule")
                        }
                    }
                } footer: {
                    Text("Rules only find matches. You choose what to keep.")
                }
                Section("Try a rule") {
                    example("Screenshots over 30 days old", "rectangle.on.rectangle") {
                        $0.category = .screenshots
                        $0.daysOlder = 30
                    }
                    example("Old videos over 500 MB", "film.stack.fill") {
                        $0.category = .videos
                        $0.megabytes = 500
                        $0.daysOlder = 365
                    }
                    example("Long screen recordings", "record.circle") {
                        $0.source = .recordings
                        $0.seconds = 60
                    }
                    example("Saved images over 90 days old", "square.and.arrow.down") {
                        $0.source = .saved
                        $0.daysOlder = 90
                    }
                    example("Small photos outside favorites", "photo.badge.minus") {
                        $0.category = .photos
                        $0.resolution = .low
                        $0.excludesFavorites = true
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background { PhotoCleanerBackground() }
            .navigationTitle("Smart rules")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .sheet(item: $draft) { RuleEditor(rule: $0) }
            .sheet(item: $selected) { rule in
                RulePreview(rule: rule) { dismiss() }
            }
        }
    }

    @ViewBuilder
    private func example(_ name: String.LocalizationValue, _ icon: String, changeAction: @escaping (inout MediaQuery) -> Void) -> some View {
        let title = String(localized: name)
        Button {
            var query = MediaQuery()
            changeAction(&query)
            draft = SavedRule(name: title, query: query)
        } label: {
            Label {
                Text(title).foregroundStyle(.primary)
            } icon: {
                Image(systemName: icon).foregroundStyle(theme.light)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct PinnedRulesRow: View {

    /*
     MARK: - Properties
     */

    @State private var selected: SavedRule?

    /*
     MARK: - Body
     */

    var body: some View {
        let pinned = RuleBook.shared.rules.filter(\.isPinned)
        if !pinned.isEmpty {
            ScrollView(.horizontal) {
                HStack {
                    ForEach(pinned) { rule in
                        Button(rule.name, systemImage: "pin.fill") { selected = rule }
                            .photoControlStyle()
                    }
                }
            }
            .sheet(item: $selected) { RulePreview(rule: $0) {} }
        }
    }
}
