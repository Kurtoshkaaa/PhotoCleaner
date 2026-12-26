import SwiftUI

struct MomentsView: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var moments: [MediaMoment]?
    @State private var isTravel = false

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 16) {
                    Picker("Show", selection: $isTravel) {
                        Text("Events").tag(false)
                        Text("Trips").tag(true)
                    }
                    .pickerStyle(.segmented)

                    if isTravel {
                        TravelList(closeAction: { dismiss() })
                    } else if let moments {
                        if moments.isEmpty {
                            ContentUnavailableView("No events yet", systemImage: "photo.stack", description: Text("Photos taken close together in time and place will appear here."))
                        }
                        ForEach(moments) { moment in
                            NavigationLink {
                                MomentDetail(moment: moment, closeAction: { dismiss() })
                            } label: {
                                cover(moment)
                            }
                            .buttonStyle(.plain)
                        }
                    } else {
                        LibrarySkeleton()
                    }
                }
                .padding(18)
            }
            .scrollIndicators(.hidden)
            .navigationTitle(isTravel ? "Trips" : "Events")
            .background { PhotoCleanerBackground() }
            .toolbar { Button("Done") { dismiss() } }
        }
        .task { moments = await MediaMoment.group(library.photos, albums: library.catalog.albums) }
    }

    @ViewBuilder
    private func cover(_ moment: MediaMoment) -> some View {
        VStack(alignment: .leading) {
            Spacer(minLength: 84)
            Label(moment.title, systemImage: moment.hasLocation ? "mappin.circle.fill" : "calendar")
                .font(.system(.title2, design: .rounded, weight: .bold))
            Text("\(moment.items.count) items · \(moment.volume.title)").font(.headline)
        }
        .multilineTextAlignment(.leading)
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if let first = moment.items.first {
                PhotoImage(photo: first, style: .thumbnail)
                    .overlay { LinearGradient(colors: [.clear, .black.opacity(0.88)], startPoint: .top, endPoint: .bottom) }
            }
        }
        .clipShape(.rect(cornerRadius: 26))
    }
}

struct MomentDetail: View {

    /*
     MARK: - Properties
     */

    let moment: MediaMoment
    let closeAction: () -> Void
    var isMonth = false
    var isSuggestion = false
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel
    @State private var selected = Set<String>()
    @State private var isNaming = false
    @State private var isSaving = false
    @State private var hasCreatedAlbum = false
    @State private var name = ""
    @State private var message: String?

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(spacing: 12) {
            Group {
                if isSuggestion {
                    Text("Tap photos to include or exclude them. The originals stay in your library.")
                } else {
                    Text(isMonth ? "Choose the photos you kept to create a monthly album." : "Select the photos to keep or save to an album. Swipe through the rest.")
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            PhotoGrid(photos: moment.items, isSelecting: true, idsSelected: $selected)
            Button("Create album · \(selected.count)", systemImage: "folder.badge.plus") {
                name = moment.title
                isNaming = true
            }
            .photoControlStyle()
            .disabled(selected.isEmpty || isSaving || hasCreatedAlbum)
            if
                !isMonth,
                !isSuggestion
            {
                Button(selected.isEmpty ? "Swipe collection" : "Keep selected and swipe the rest") {
                    let fresh = selected.subtracting(library.session.idsKept)
                    if !fresh.isEmpty { library.review(fresh, decision: .keep) }
                    guard
                        moment.items.contains(where: {
                            !library.isProtected($0) && !library.session.isReviewed($0.id) && library.session.later[$0.id] == nil
                        })
                    else {
                        closeAction()
                        return
                    }

                    library.startCollection(moment.title, items: moment.items)
                    navigation.showSwipe()
                    closeAction()
                }
                .buttonStyle(PhotoActionStyle())
                .disabled(isSaving)
            }
        }
        .padding().background { PhotoCleanerBackground() }
        .navigationTitle(moment.title).navigationBarTitleDisplayMode(.inline)
        .task(id: moment.id) {
            if isSuggestion {
                selected = Set(moment.items.map(\.id))
                return
            }
            let kept = library.session.idsKept
            selected = Set(moment.items.lazy.map(\.id).filter(kept.contains))
        }
        .alert("Create album", isPresented: $isNaming) {
            TextField("Album", text: $name)
            Button("Create", action: saveAlbum).disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Cancel", role: .cancel) {}
        }
        .alert("PhotoCleaner", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(message ?? "") }
    }

    /*
     MARK: - Actions
     */

    private func saveAlbum() {
        let selection = selected
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await MediaMoment.createAlbum(title: name, ids: selection)
                if isSuggestion {
                    hasCreatedAlbum = true
                } else {
                    let fresh = selection.subtracting(library.session.idsKept)
                    if !fresh.isEmpty { library.review(fresh, decision: .keep) }
                }
                library.refresh()
                message = String(localized: "Album created")
            } catch {
                message = error.localizedDescription
            }
        }
    }
}
