import SwiftUI

struct SessionPicker: View {

    /*
     MARK: - Properties
     */

    @Environment(\.isPhotoGlassEnabled) private var isGlassEnabled
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.dismiss) private var dismiss

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        library.showAll()
                        dismiss()
                    } label: {
                        Label("All photos", systemImage: "photo.stack")
                    }
                    if !library.session.nextQuick.isEmpty {
                        Button {
                            library.startQuick()
                            dismiss()
                        } label: {
                            Label("Quick Clean", systemImage: "bolt.fill")
                        }
                    }
                } footer: {
                    Text("Swipe up to favorite and keep. Swipe down to move a photo to the end. Hold for details or double-tap to zoom.")
                }

                Section("Collections") {
                    ForEach(CollectionKind.allCases.filter { $0 != .photos }) { kind in
                        let items = library.catalog.collections[kind, default: []]
                        if !items.isEmpty {
                            collection(kind.rawValue, symbol: kind.symbol, items: items)
                        }
                    }
                }
                sections("Albums", groups: library.catalog.albums)
                sections("Months", groups: library.catalog.months)
                sections("Years", groups: library.catalog.years)
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("Swipe through")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("Close", systemImage: "xmark") { dismiss() }
            }
        }
        .presentationBackground {
            if isGlassEnabled {
                Rectangle().fill(.regularMaterial)
            } else {
                PhotoCleanerStyle.surface
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    /*
     MARK: - Helpers
     */

    @ViewBuilder
    private func sections(_ title: LocalizedStringKey, groups: [MediaSection]) -> some View {
        if !groups.isEmpty {
            Section(title) {
                ForEach(groups) { group in
                    collection(group.title, symbol: "rectangle.stack", items: group.items)
                }
            }
        }
    }

    @ViewBuilder
    private func collection(_ title: String, symbol: String, items: [PhotoItem]) -> some View {
        Button {
            library.startCollection(title, items: items)
            dismiss()
        } label: {
            HStack {
                Label(title, systemImage: symbol)
                Spacer()
                Text(items.count, format: .number).foregroundStyle(.secondary)
            }
        }
    }
}
