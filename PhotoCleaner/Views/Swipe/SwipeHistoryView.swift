import SwiftUI

struct SwipeHistoryView: View {

    /*
     MARK: - Properties
     */

    private enum Filter {
        case all, kept, trash
    }

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.dynamicTypeSize) private var sizeText

    @State private var filter = Filter.all
    @State private var preview: PhotoItem?

    private var identifiers: [String] {
        let session = library.session
        switch filter {
        case .all: return session.idsHistory
        case .kept: return session.idsHistory.filter(session.idsKept.contains)
        case .trash: return session.idsHistory.filter(session.idsMarked.contains)
        }
    }

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            let visible = identifiers
            VStack(spacing: 14) {
                Picker("Decisions", selection: $filter) {
                    Text("All").tag(Filter.all)
                    Text("Kept").tag(Filter.kept)
                    Text("In trash").tag(Filter.trash)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 20)

                /*
                 */

                if visible.isEmpty {
                    ContentUnavailableView("No decisions here", systemImage: "clock.arrow.circlepath")
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            Text("Tap a photo to preview it. Items in Trash stay in Photos until you delete them in Review.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.bottom, 4)

                            ForEach(visible.reversed(), id: \.self) { identifier in
                                if let item = library.getItem(identifier) {
                                    historyRow(item)
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 16)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
            }
            .background { PhotoCleanerBackground() }
            .navigationTitle("Decision history")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") { dismiss() }
                        .labelStyle(.iconOnly)
                        .tint(theme.color)
                }
            }
            .fullScreenCover(item: $preview) { item in
                PhotoPreview(photo: item)
            }
        }
    }

    @ViewBuilder
    private func historyRow(_ item: PhotoItem) -> some View {
        let isMarked = library.session.idsMarked.contains(item.id)
        HStack(spacing: 8) {
            Button {
                preview = item
            } label: {
                HStack(spacing: 12) {
                    PhotoImage(photo: item, style: .thumbnail)
                        .frame(width: 56, height: 64)
                        .clipShape(.rect(cornerRadius: 14))
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.dateTitle).font(.headline)
                        if !sizeText.isAccessibilitySize {
                            Text(item.detailTitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        let status: LocalizedStringKey = isMarked ? "In trash" : "Kept"
                        ViewThatFits(in: .horizontal) {
                            Label(status, systemImage: isMarked ? "trash.fill" : "checkmark.circle.fill")
                            Text(status)
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isMarked ? PhotoCleanerStyle.pink : theme.light)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Preview and change this decision")

            /*
             */

            if library.isProtected(item) {
                Image(systemName: "lock.fill")
                    .foregroundStyle(theme.light)
                    .frame(width: 44, height: 44)
                    .accessibilityLabel("Protected favorite")
            } else {
                Button(isMarked ? "Keep photo" : "Move to Review", systemImage: isMarked ? "arrow.uturn.backward" : "trash") {
                    library.review([item.id], decision: isMarked ? .keep : .trash)
                }
                .labelStyle(.iconOnly)
                .foregroundStyle(isMarked ? theme.light : PhotoCleanerStyle.pink)
                .photoControlStyle()
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .accessibilityHint(isMarked ? "Remove from trash" : "Mark for review before deleting")
            }
        }
        .padding(12)
        .photoGlass(in: .rect(cornerRadius: 24))
    }
}
