import SwiftUI

struct SafeSharePicker: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.dynamicTypeSize) private var sizeText
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @State private var selection: PhotoItem?
    @State private var hasFiltered = false
    @Namespace private var transition

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Label("Pick a photo. Cover private details and share a still copy without location or personal metadata.",
                          systemImage: "lock.shield.fill")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .photoGlass(in: .rect(cornerRadius: 22), tint: theme.color.opacity(0.16))

                    Picker("Media", selection: $hasFiltered) {
                        Text("Photos").tag(false)
                        Text("Screenshots").tag(true)
                    }
                    .pickerStyle(.segmented)

                    let items = library.catalog.collections[hasFiltered ? .screenshots : .photos, default: []]
                    if items.isEmpty {
                        ContentUnavailableView("No photos", systemImage: "photo")
                    } else {
                        let columns = Array(repeating: GridItem(.flexible(), spacing: 7), count: sizeText.isAccessibilitySize ? 2 : 3)
                        LazyVGrid(columns: columns, spacing: 7) {
                            ForEach(items) { item in
                                Button { selection = item } label: {
                                    Color.clear
                                        .aspectRatio(1, contentMode: .fit)
                                        .overlay { PhotoImage(photo: item, style: .thumbnail) }
                                        .clipShape(.rect(cornerRadius: 15))
                                        .matchedTransitionSource(id: item.id, in: transition)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(item.dateTitle)
                                .accessibilityValue(item.resolutionTitle)
                            }
                        }
                    }
                }
                .padding(18)
            }
            .scrollIndicators(.hidden)
            .navigationTitle("Safe Share")
            .navigationBarTitleDisplayMode(.inline)
            .background { PhotoCleanerBackground() }
            .toolbar { Button("Done") { dismiss() } }
            .fullScreenCover(item: $selection) { item in
                if isMotionReduced {
                    SafeShareView(photo: item)
                } else {
                    SafeShareView(photo: item)
                        .navigationTransition(.zoom(sourceID: item.id, in: transition))
                }
            }
        }
    }
}
