import Photos
import SwiftUI

struct SwipeAlbumPicker: View {

    /*
     MARK: - Properties
     */

    let photo: PhotoItem
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @AppStorage("swipeUp") private var up = SwipeShortcut.favorite
    @AppStorage("swipeDown") private var down = SwipeShortcut.tomorrow
    @AppStorage("swipePinnedAlbums") private var pins = ""
    @State private var albums: [SwipeAlbum]?
    @State private var isCreating = false
    @State private var isSaving = false
    @State private var name = ""
    @State private var search = ""
    @State private var messageError: String?
    @State private var selection = PresentationDetent.medium

    private var title: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var pinned: Set<String> { Set(pins.split(separator: "|").map(String.init)) }

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if let albums {
                        let chosen = pinned
                        let visible = search.isEmpty ? albums : albums.filter { $0.title.localizedStandardContains(search) }
                        let favorites = visible.filter { chosen.contains($0.id) }
                        let others = visible.filter { !chosen.contains($0.id) }

                        if albums.count > 7 {
                            SearchField
                        }

                        NewAlbum
                        if !favorites.isEmpty {
                            rows(favorites, isPinned: true)
                        }
                        if !others.isEmpty {
                            rows(others, isPinned: false)
                        }

                        if
                            !search.isEmpty,
                            visible.isEmpty
                        {
                            Text("No matches").foregroundStyle(.secondary)
                        }
                        if
                            up != .album,
                            down != .album
                        {
                            Button("Use for upward swipes", systemImage: "arrow.up") { up = .album }
                                .photoControlStyle()
                                .controlSize(.large)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 10)
                        }
                    } else {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                }
                .padding(18)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .animation(isMotionReduced ? nil : .snappy(duration: 0.24), value: pins)
            .background { PhotoCleanerBackground() }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    HStack(spacing: 10) {
                        PhotoImage(photo: photo, style: .thumbnail)
                            .frame(width: 34, height: 36)
                            .clipShape(.rect(cornerRadius: 9))
                            .accessibilityHidden(true)
                        Text("Keep in album").font(.headline)
                            .accessibilityAddTraits(.isHeader)
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                }
                if isSaving {
                    ToolbarItem(placement: .confirmationAction) { ProgressView() }
                }
            }
            .disabled(isSaving)
            .alert("New album", isPresented: $isCreating) {
                TextField("Album name", text: $name)
                Button("Create album") { save(.new(title)) }
                    .disabled(title.isEmpty)
                Button("Cancel", role: .cancel) {}
            }
            .alert("Keep in album", isPresented: Binding(
                get: { messageError != nil },
                set: { if !$0 { messageError = nil } }
            )) {
                Button("OK", role: .cancel) {
                    if albums == nil { dismiss() }
                }
            } message: {
                Text(messageError ?? "")
            }
            .task {
                do {
                    albums = try await SwipeAlbum.loadAlbums(for: photo.id)
                } catch {
                    if !Task.isCancelled { messageError = error.localizedDescription }
                }
            }
        }
        .interactiveDismissDisabled(isSaving)
        .presentationDetents([.medium, .large], selection: $selection)
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder
    private var SearchField: some View {
        HStack {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search albums", text: $search)
                .autocorrectionDisabled()
                .onTapGesture { selection = .large }
        }
        .padding(14)
        .photoGlass(in: .capsule)
    }

    @ViewBuilder
    private var NewAlbum: some View {
        Button {
            name = search
            isCreating = true
        } label: {
            Label("New album", systemImage: "plus")
                .font(.headline)
                .foregroundStyle(theme.light)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity)
                .photoGlass(in: .capsule, isInteractive: true)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("swipe-new-album")
    }

    @ViewBuilder
    private func rows(_ items: [SwipeAlbum], isPinned: Bool) -> some View {
        Text(isPinned ? "Pinned albums" : "Albums")
            .font(.subheadline.bold())
            .foregroundStyle(.secondary)
            .padding(.top, 6)
        ForEach(items) { album in
            HStack(spacing: 4) {
                Button { save(.existing(album.id)) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: album.isMember ? "checkmark.circle.fill" : "rectangle.stack.fill")
                            .font(.title3)
                            .foregroundStyle(album.isMember ? Color.mint : theme.light)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(verbatim: album.title)
                                .multilineTextAlignment(.leading)
                                .font(.headline)
                            if album.isMember {
                                Text("Already in album")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 15)
                    .contentShape(.rect)
                }
                Button(isPinned ? "Unpin album" : "Pin album", systemImage: isPinned ? "pin.fill" : "pin") {
                    togglePin(album.id)
                }
                .labelStyle(.iconOnly)
                .foregroundStyle(isPinned ? theme.light : .secondary)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
                .accessibilityValue(Text(verbatim: album.title))
            }
            .buttonStyle(.plain)
            .padding(.leading, 16)
            .padding(.trailing, 6)
            .photoGlass(in: .rect(cornerRadius: 22))
        }
    }

    /*
     MARK: - Actions
     */

    private func togglePin(_ identifier: String) {
        var choices = pinned
        if !choices.insert(identifier).inserted { choices.remove(identifier) }
        pins = choices.sorted().joined(separator: "|")
    }

    private func save(_ destination: SwipeAlbum.Destination) {
        guard
            !isSaving
        else { return }

        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await library.saveToAlbum(photo, destination: destination)
                dismiss()
            } catch let error as PHPhotosError where error.code == .userCancelled {
                return
            } catch {
                messageError = error.localizedDescription
            }
        }
    }
}
