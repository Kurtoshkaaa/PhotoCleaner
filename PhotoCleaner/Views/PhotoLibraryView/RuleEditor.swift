import SwiftUI

struct RuleEditor: View {

    /*
     MARK: - Properties
     */

    @State var rule: SavedRule
    @Environment(\.dismiss) private var dismiss
    @State private var isPreviewing = false

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Rule name", text: $rule.name, axis: .vertical)
                        .lineLimit(1...4)
                        .accessibilityIdentifier("rule-name")
                    Toggle("Pin to Home", isOn: $rule.isPinned)
                    Button("Preview matches", systemImage: "rectangle.stack") { isPreviewing = true }
                        .photoControlStyle()
                }
                Section("Filters") {
                    TextField("Search", text: $rule.query.text)
                    RuleFields(query: $rule.query)
                }
            }
            .scrollContentBackground(.hidden)
            .background { PhotoCleanerBackground() }
            .navigationTitle("Rule")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        RuleBook.shared.save(rule)
                        dismiss()
                    }
                    .accessibilityIdentifier("save-rule")
                    .disabled(rule.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .sheet(isPresented: $isPreviewing) { RulePreview(rule: rule, isDraft: true) {} }
        }
    }
}

struct RulePreview: View {

    /*
     MARK: - Properties
     */

    let rule: SavedRule
    var isDraft = false
    let finishAction: () -> Void
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var results: [PhotoItem]?
    @State private var volume = ""
    @State private var revision = UUID()

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if !rule.name.isEmpty {
                    Text(rule.name).font(.headline)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let results {
                    if results.isEmpty {
                        ContentUnavailableView {
                            DeckArtwork(symbol: "magnifyingglass")
                            Text("No matches")
                        } actions: {
                            if library.scanProgress == nil {
                                Button("Scan on device", action: library.startScan).photoControlStyle()
                            }
                        }
                    } else {
                        Label("\(results.count) items · \(volume)", systemImage: rule.query.category?.symbol ?? "photo.stack")
                            .font(.headline)
                        PhotoGrid(photos: results, isLibrary: true, idsSelected: .constant([]))
                        if !isDraft {
                            Button("Swipe", systemImage: "rectangle.stack") {
                                if rule.query.status == .later {
                                    library.revisit(results)
                                } else {
                                    library.startCollection(rule.name, items: results)
                                }
                                dismiss()
                                finishAction()
                                navigation.showSwipe()
                            }
                            .buttonStyle(PhotoActionStyle())
                            .disabled(!results.contains { item in
                                !library.session.isReviewed(item.id) && !library.isProtected(item)
                                    && (rule.query.status == .later || library.session.later[item.id] == nil)
                            })
                        }
                    }
                } else {
                    LibrarySkeleton()
                }
            }
            .padding()
            .background { PhotoCleanerBackground() }
            .navigationTitle("Preview matches")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .onReceive(library.$catalog) { _ in revision = UUID() }
            .task(id: revision) {
                let items = await rule.query.find(items: library.photos, catalog: library.catalog, session: library.session,
                                                  shouldProtect: library.isProtectingFavorites)
                guard
                    !Task.isCancelled
                else { return }

                volume = MediaVolume(items).title
                results = items
            }
        }
    }
}
