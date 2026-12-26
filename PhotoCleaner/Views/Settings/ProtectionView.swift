import SwiftUI

struct ProtectionView: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isProtectionLocked) private var isProtectionLocked
    @State private var rules = PhotoProtection.load()
    @State private var shouldProtectFavorites = true

    /*
     MARK: - Body
     */

    var body: some View {
        if isProtectionLocked {
            ProtectedMediaGate().background { PhotoCleanerBackground() }
        } else {
            Preferences
        }
    }

    @ViewBuilder
    private var Preferences: some View {
        Form {
            Section {
                Toggle("Favorites", isOn: $shouldProtectFavorites)
                Toggle("Last 7 days", isOn: $rules.isRecentEnabled)
                Toggle("Live Photos", isOn: $rules.isLiveEnabled)
                Toggle("RAW", isOn: $rules.isRawEnabled)
                Toggle("Detected documents and codes", isOn: $rules.isDocumentEnabled)
            } footer: {
                Text("Protected items are skipped in suggestions and removed from the deletion queue. Scan to identify documents.")
            }
            Section("Categories") {
                ForEach(HabitProfile.categories) { category in
                    Toggle(isOn: Binding(get: {
                        rules.categories?.contains(category.rawValue) == true
                    }, set: { value in
                        var names = rules.categories ?? []
                        if value { names.insert(category.rawValue) } else { names.remove(category.rawValue) }
                        rules.categories = names
                    })) {
                        Label(category.title, systemImage: category.symbol)
                    }
                }
            }
            Section("Albums") {
                ForEach(library.catalog.albums) { album in
                    Toggle(isOn: Binding(get: { rules.albumIDs.contains(album.id) }, set: { value in
                        if value { rules.albumIDs.insert(album.id) } else { rules.albumIDs.remove(album.id) }
                    })) {
                        HStack {
                            if let item = album.items.first {
                                PhotoImage(photo: item, style: .thumbnail)
                                    .frame(width: 42, height: 42).clipShape(.rect(cornerRadius: 10))
                            }
                            Text(album.title)
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden).background { PhotoCleanerBackground() }
        .navigationTitle("Protection")
        .onAppear { shouldProtectFavorites = library.isProtectingFavorites }
        .toolbar {
            Button("Apply") {
                library.isProtectingFavorites = shouldProtectFavorites
                library.applyProtection(rules)
                dismiss()
            }
        }
    }
}
