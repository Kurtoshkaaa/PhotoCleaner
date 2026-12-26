import Photos
import SwiftUI

struct DeletionImpactView: View {

    /*
     MARK: - Properties
     */

    let safety: ReviewSafety
    let confirmAction: () -> Void
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @State private var isConfirming = false
    @State private var selected: PhotoItem?
    @State private var isInspecting = false

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    Summary
                    if !safety.groups.isEmpty {
                        Button("Check important items · \(safety.idsImportant.count)", systemImage: "exclamationmark.shield.fill") {
                            isInspecting = true
                        }
                        .photoControlStyle()
                    }
                    if !safety.originals.isEmpty {
                        strip("Staying in these groups", identifiers: safety.originals)
                    } else if !safety.idsRemainingPreview.isEmpty {
                        strip("Staying in Photos", identifiers: safety.idsRemainingPreview)
                    }
                    strip("Selected for deletion", identifiers: safety.idsRemoving, isRemoving: true)
                    if !safety.albums.isEmpty {
                        Text("Items removed from albums").font(.headline)
                        ForEach(safety.albums) { album in
                            LabeledContent(album.title, value: album.items.count.formatted())
                                .padding(14).photoGlass(in: .rect(cornerRadius: 18))
                        }
                    }
                }
                .padding(18)
            }
            .scrollIndicators(.hidden)
            .background { PhotoCleanerBackground() }
            .navigationTitle("What will remain")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Cancel") { dismiss() } }
            .safeAreaInset(edge: .bottom) {
                Button { isConfirming = true } label: {
                    Label("Delete ^[\(safety.ids.count) item](inflect: true)", systemImage: "trash.fill")
                }
                .buttonStyle(PhotoActionStyle(isDestructive: true))
                .accessibilityIdentifier("impact-delete")
                .padding(18)
                .disabled(safety.request.revision != library.reviewRevision)
                .confirmationDialog("Delete from your library?", isPresented: $isConfirming, titleVisibility: .visible) {
                    Button("Delete", role: .destructive, action: confirmAction)
                    Button("Cancel", role: .cancel) {}
                } message: {
                    if !safety.groups.isEmpty {
                        Text("Your selection includes potentially important items. Make sure you have checked them.")
                    } else if safety.request.isSessionOnly {
                        Text("Only items from this session will be deleted. Other items will stay in Review.")
                    } else {
                        Text("You can recover deleted photos in the Photos app.")
                    }
                }
            }
        }
        .sheet(isPresented: $isInspecting) { ReviewSafetyView(safety: safety) }
        .fullScreenCover(item: $selected) { PhotoPreview(photo: $0, isInspecting: true) }
    }

    @ViewBuilder
    private func strip(_ title: LocalizedStringKey, identifiers: [String], isRemoving: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: isRemoving ? "trash" : "checkmark.circle")
                .font(.headline)
                .foregroundStyle(isRemoving ? Color.pink : theme.light)

            ScrollView(.horizontal) {
                LazyHStack(spacing: 8) {
                    ForEach(identifiers, id: \.self) { identifier in
                        if let item = library.getItem(identifier) {
                            Button { selected = item } label: {
                                PhotoImage(photo: item, style: .thumbnail)
                                    .frame(width: 105, height: 125)
                                    .clipShape(.rect(cornerRadius: 18))
                                    .overlay(alignment: .bottomTrailing) {
                                        if library.session.idsKept.contains(identifier) {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundStyle(.white, .green).padding(7)
                                        }
                                    }
                            }
                            .accessibilityLabel(item.dateTitle)
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    @ViewBuilder
    private var Summary: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(library.status == .limited ? "Accessible items left" : "Remaining in Photos", systemImage: "photo.stack.fill")
            Text(safety.countRemaining, format: .number)
                .font(.system(.largeTitle, design: .rounded, weight: .heavy))
            if safety.countProtected > 0 {
                Label("Protected · \(safety.countProtected)", systemImage: "shield.fill")
            }
            if safety.request.isSessionOnly {
                Text("Only items from this session will be deleted. Other items will stay in Review.")
                    .font(.footnote)
            }
        }
        .font(.headline)
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(theme.color.gradient, in: .rect(cornerRadius: 26))
    }
}
