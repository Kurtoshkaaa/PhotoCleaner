import SwiftUI

struct PhotosLibraryView: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel

    private enum Grouping: String, CaseIterable {
        case all = "All items"
        case months = "Months"
        case years = "Years"
        case videos = "Videos"
    }

    @AppStorage("libraryGrouping") private var grouping = Grouping.all
    @State private var isCalendarPresented = false
    @AppStorage("galleryColumns") private var density = 3
    @State private var jumpTarget: String?
    @State private var isSelecting = false
    @State private var idsSelected = Set<String>()

    private var sections: [MediaSection] {
        switch grouping {
        case .months: library.catalog.months
        case .years: library.catalog.years
        default: []
        }
    }

    private var items: [PhotoItem] {
        grouping == .videos ? library.catalog.collections[.videos, default: []] : library.photos
    }

    /*
     MARK: - Body
     */

    var body: some View {
        PhotoPage(title: "Library") {
            if library.photos.isEmpty {
                ContentUnavailableView("No photos yet", systemImage: "photo.stack", description: Text("Photos you add to your library will appear here."))
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        ItemSummary.fixedSize()
                        Spacer(minLength: 0)
                        SelectionButton
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        ItemSummary
                        SelectionButton
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(.headline)
                .foregroundStyle(.secondary)

                /*
                 */

                if items.isEmpty {
                    ContentUnavailableView("No videos yet", systemImage: "video")
                } else {
                    PhotoGrid(
                        photos: items, sections: sections, isSelecting: isSelecting, isLibrary: true,
                        positionKey: "gridPosition." + grouping.rawValue, jumpTarget: $jumpTarget, idsSelected: $idsSelected
                    )
                    .id(grouping)
                }
                if isSelecting {
                    SelectionBar
                }
            }
        }
        .sheet(isPresented: $isCalendarPresented) { TimeMachineView() }
        .onReceive(library.$photos) { photos in
            if isSelecting {
                idsSelected.formIntersection(photos.map(\.id))
            }
        }
    }

    @ViewBuilder
    private var ItemSummary: some View {
        if isSelecting {
            Text("\(idsSelected.count) selected")
        } else {
            HStack {
                Button("Time Machine", systemImage: "calendar.badge.clock") { isCalendarPresented = true }
                    .labelStyle(.iconOnly)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
                    .accessibilityIdentifier("library-calendar")
                Menu {
                    Picker("Show", selection: $grouping) {
                        ForEach(Grouping.allCases, id: \.self) { option in
                            Text(LocalizedStringKey(option.rawValue)).tag(option)
                        }
                    }
                    .pickerStyle(.inline)
                    Picker("Columns", selection: $density) {
                        ForEach(2...5, id: \.self) { value in
                            Text(value, format: .number).tag(value)
                        }
                    }
                    if !sections.isEmpty {
                        Menu("Jump to date") {
                            ForEach(sections) { section in
                                Button(section.title) { jumpTarget = section.id }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(LocalizedStringKey(grouping.rawValue))
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption.bold())
                    }
                }
                .foregroundStyle(.tint)
                .accessibilityLabel("Show")
                .accessibilityValue(Text(LocalizedStringKey(grouping.rawValue)))
                Text(items.count, format: .number)
                    .fixedSize()
            }
        }
    }

    @ViewBuilder
    private var SelectionButton: some View {
        Button(isSelecting ? "Cancel" : "Select", action: toggleSelection)
            .disabled(items.isEmpty && !isSelecting)
            .foregroundStyle(.primary)
            .photoControlStyle()
            .controlSize(.large)
    }

    @ViewBuilder
    private var SelectionBar: some View {
        let protected = idsSelected.filter { id in
            library.catalog.byID[id].map(library.isProtected) ?? false
        }
        if !protected.isEmpty {
            Label("Protected items will stay in your library.", systemImage: "heart.fill")
                .font(.footnote)
        }

        PhotoDecisionBar {
            Button("Trash", systemImage: "trash.fill") {
                reviewSelection(.trash)
            }
            .buttonStyle(PhotoActionStyle(isDestructive: true))
            .disabled(protected.count == idsSelected.count)

            Button("Keep", systemImage: "checkmark") {
                reviewSelection(.keep)
            }
            .buttonStyle(PhotoActionStyle())
        }
        .disabled(idsSelected.isEmpty)
        .padding(.bottom, 12)
    }

    /*
     MARK: - Actions
     */

    private func toggleSelection() {
        isSelecting.toggle()
        idsSelected.removeAll()
    }

    private func reviewSelection(_ decision: SwipeSession.Decision) {
        library.review(idsSelected, decision: decision)
        toggleSelection()
        if decision == .trash {
            navigation.showReview()
        }
    }
}
