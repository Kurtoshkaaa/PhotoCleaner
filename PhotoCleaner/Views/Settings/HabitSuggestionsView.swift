import SwiftUI

struct HabitSuggestionsView: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @AppStorage(HabitProfile.key) private var shouldRemember = false
    @State private var suggestions: [HabitProfile]?
    @State private var protection = PhotoProtection.load()
    @State private var toProtect: HabitProfile?

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Learn from my choices", systemImage: "wand.and.stars")
                            .font(.system(.title3, design: .rounded, weight: .bold)).foregroundStyle(theme.light)
                        Text("After five decisions in a category, look for an 80% pattern. You choose which suggestions to apply.")
                            .font(.subheadline)
                        Divider()
                        Toggle("Remember totals after deletion", isOn: $shouldRemember)
                            .tint(theme.color).font(.headline)
                        Text("Only category counts are saved on this device. Turning this off erases them.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    .padding(18)
                    .photoGlass(in: .rect(cornerRadius: 26), tint: theme.color.opacity(0.12))

                    if let suggestions {
                        if suggestions.isEmpty {
                            ContentUnavailableView("Keep reviewing to see suggestions", systemImage: "photo.stack")
                        }
                        ForEach(suggestions) { suggestion in card(suggestion) }
                    } else {
                        ProgressView()
                    }
                }
                .padding(18)
            }
            .background { PhotoCleanerBackground() }
            .navigationTitle("Cleanup habits")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .onChange(of: shouldRemember) {
                if !shouldRemember { UserDefaults.standard.removeObject(forKey: HabitProfile.totalsKey) }
            }
            .task(id: shouldRemember) {
                let result = await HabitProfile.getSuggestions(library.catalog, session: library.session, includePrevious: shouldRemember)
                if !Task.isCancelled { suggestions = result }
            }
            .confirmationDialog("Protect this category?", isPresented: Binding(
                get: { toProtect != nil }, set: { if !$0 { toProtect = nil } }
            ), titleVisibility: .visible, presenting: toProtect) { suggestion in
                Button("Protect category") {
                    var rules = PhotoProtection.load()
                    rules.categories = (rules.categories ?? []).union([suggestion.kind.rawValue])
                    protection = rules
                    library.applyProtection(rules)
                }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("Matching items will be removed from Review. Change this later in Protection.")
            }
        }
    }

    @ViewBuilder
    private func card(_ suggestion: HabitProfile) -> some View {
        let kind = suggestion.kind
        VStack(alignment: .leading, spacing: 12) {
            Label(kind.title, systemImage: kind.symbol).font(.title3.bold())
            ProgressView(value: suggestion.fraction).tint(suggestion.shouldProtect ? .mint : theme.color)
            Text(suggestion.shouldProtect
                 ? "Kept \(suggestion.kept) of \(suggestion.total)"
                 : "Sent to Review or deleted · \(suggestion.marked) of \(suggestion.total)")
                .font(.subheadline)
            if protection.categories?.contains(kind.rawValue) == true {
                Label("Protected", systemImage: "shield.fill")
            } else if suggestion.shouldProtect {
                Button("Protect category", systemImage: "shield") { toProtect = suggestion }
                    .photoControlStyle()
            } else if RuleBook.shared.rules.contains(where: { $0.query.category == kind && $0.query.daysOlder == 30 }) {
                Label("Rule saved", systemImage: "checkmark.circle.fill")
            } else {
                Button("Save rule for items over 30 days old", systemImage: "bookmark") {
                    var rule = SavedRule()
                    rule.name = String(localized: "\(kind.title) · 30 days")
                    rule.query.category = kind
                    rule.query.daysOlder = 30
                    rule.query.excludesFavorites = true
                    rule.query.status = .new
                    rule.isPinned = true
                    RuleBook.shared.save(rule)
                }
                .photoControlStyle()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .photoGlass(in: .rect(cornerRadius: 24))
    }
}
