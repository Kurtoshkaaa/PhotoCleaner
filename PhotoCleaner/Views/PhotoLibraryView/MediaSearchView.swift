import SwiftUI

struct MediaSearchView: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel
    @AppStorage("searchFilterDraft") private var filters = Data()
    @State private var query = MediaQuery()
    @State private var isPaletteOpen = false
    @State private var hasRestoredFilters = false
    @State private var matches: [PhotoItem] = []
    @State private var isFiltering = false
    @State private var isRunning = false
    @State private var isShowingRules = false
    @State private var isIndexing = false
    @State private var draft: SavedRule?
    @State private var parsed: SearchPhrase?
    @State private var resultQuery = MediaQuery()
    @State private var revision = UUID()
    @Environment(\.cleanerTheme) private var theme

    /*
     MARK: - Body
     */

    var body: some View {
        PhotoPage(title: "Search") {
            HStack {
                Image(systemName: "magnifyingglass")
                TextField("Describe a photo or video", text: $query.text)
                    .submitLabel(.search)
                    .accessibilityIdentifier("media-query")
                if !query.text.isEmpty || query.hasFilters {
                    Button("Reset", systemImage: "xmark.circle.fill") { query = MediaQuery() }
                        .labelStyle(.iconOnly)
                }
                Menu {
                    Button("Smart rules", systemImage: "slider.horizontal.below.rectangle") { isShowingRules = true }
                    Button("Save filters", systemImage: "bookmark") {
                        draft = SavedRule(name: query.text, query: resultQuery)
                    }
                    .disabled(isRunning)
                    Button("Search inside photos", systemImage: "text.viewfinder") { isIndexing = true }
                } label: {
                    Image(systemName: "bookmark").frame(width: 36, height: 44)
                }
                .accessibilityLabel("Smart rules")
                .accessibilityIdentifier("search-rules")
                Button("Filters", systemImage: "slider.horizontal.3") {
                    query = query.applying(SearchPhrase(query.text))
                    isFiltering = true
                }
                    .labelStyle(.iconOnly)
                    .photoControlStyle()
                    .accessibilityIdentifier("search-filters")
            }
            .padding(12).photoGlass(in: .rect(cornerRadius: 22))

            if parsed?.hasConditions == true {
                Button {
                    query = resultQuery
                    isFiltering = true
                } label: {
                    Criteria
                }
                .buttonStyle(.plain)
                .accessibilityHint("Edit filters")
                .accessibilityIdentifier("search-criteria")
            } else {
                Categories
            }

            if isPaletteOpen || query.hue != nil {
                HuePalette(selection: $query.hue)
            }

            Results
        }
        .scrollDismissesKeyboard(.interactively)
        .sheet(isPresented: $isShowingRules) { SavedRulesView() }
        .sheet(item: $draft) { RuleEditor(rule: $0) }
        .sheet(isPresented: $isIndexing, onDismiss: { revision = UUID() }) {
            NavigationStack {
                TextSearchSettings()
                    .toolbar { Button("Done") { isIndexing = false } }
            }
        }
        .sheet(isPresented: $isFiltering) { Filters }
        .onAppear {
            guard
                !hasRestoredFilters
            else { return }

            hasRestoredFilters = true
            if
                let saved = try? JSONDecoder().decode(MediaQuery.self, from: filters),
                saved.start <= saved.end
            {
                isPaletteOpen = saved.hue != nil
                query = saved
            }
        }
        .onChange(of: query) {
            var durable = query.applying(SearchPhrase(query.text))
            durable.text = ""
            filters = durable.hasFilters ? (try? JSONEncoder().encode(durable)) ?? Data() : Data()
            isRunning = true
            parsed = nil
            revision = UUID()
        }
        .onChange(of: isFiltering) { revision = UUID() }
        .onChange(of: library.session.idsMarked.count) { revision = UUID() }
        .onChange(of: library.session.idsKept.count) { revision = UUID() }
        .onChange(of: navigation.sectionSelected) { revision = UUID() }
        .onReceive(library.$catalog) { _ in revision = UUID() }
        .task(id: revision) { await findMatches() }
    }

    @ViewBuilder
    private var Categories: some View {
        ScrollView(.horizontal) {
            HStack {
                Button("Find by color", systemImage: "paintpalette.fill") {
                    if query.hue != nil {
                        query.hue = nil
                        isPaletteOpen = false
                    } else {
                        isPaletteOpen.toggle()
                    }
                }
                .font(.subheadline.bold())
                .padding(12).photoGlass(in: .capsule)
                .accessibilityIdentifier("search-palette")
                ForEach(CollectionKind.allCases) { kind in
                    let isSelected = query.category == kind
                    Button { query.category = isSelected ? nil : kind } label: {
                        Label(kind.title, systemImage: kind.symbol)
                            .font(.subheadline.bold()).padding(12)
                            .foregroundStyle(isSelected ? Color.white : Color.primary)
                            .photoGlass(in: .capsule, tint: isSelected ? theme.color : nil)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private var Results: some View {
        if isRunning {
            LibrarySkeleton()
        } else if
            matches.isEmpty,
            query.hue != nil,
            library.scan == nil || library.scan?.isPartial == true
        {
            ContentUnavailableView("Find by color", systemImage: "paintpalette",
                                   description: Text("Scan your photos on this device to see matches by color."))
        } else if matches.isEmpty {
            ContentUnavailableView {
                DeckArtwork(symbol: "magnifyingglass")
                Text("No matches")
            } actions: {
                if library.scanProgress == nil {
                    Button("Scan on device", action: library.startScan).photoControlStyle()
                } else {
                    ProgressView(value: library.scanProgress)
                }
            }
        } else {
            HStack {
                Text("\(matches.count) items").font(.subheadline.bold())
                Spacer()
                Button("Swipe", systemImage: "rectangle.stack") {
                    if resultQuery.status == .later {
                        library.revisit(matches)
                    } else {
                        library.startCollection(String(localized: "Search"), items: matches, titleKey: "Search")
                    }
                    navigation.showSwipe()
                }
                .photoControlStyle()
                .disabled(!matches.contains { item in
                    !library.session.isReviewed(item.id) && !library.isProtected(item)
                        && (query.status == .later || library.session.later[item.id] == nil)
                })
            }
            PhotoGrid(photos: matches, isLibrary: true, idsSelected: .constant([]))
        }
    }

    @ViewBuilder
    private var Criteria: some View {
        HStack {
            Image(systemName: "sparkles").foregroundStyle(theme.light)
            Text(criteria.joined(separator: " · "))
                .font(.subheadline.bold())
                .multilineTextAlignment(.leading)
            Spacer(minLength: 4)
            Image(systemName: "pencil")
        }
        .padding(14)
        .photoGlass(in: .rect(cornerRadius: 18), isInteractive: true)
    }

    private var criteria: [String] {
        var parts: [String] = []
        if let category = resultQuery.category { parts.append(category.title) }
        if resultQuery.megabytes > 0 { parts.append("≥ " + (Int64(resultQuery.megabytes) * 1_000_000).fileSizeTitle) }
        if resultQuery.daysOlder > 0 { parts.append(String(localized: "Older than") + " " + String(localized: "\(resultQuery.daysOlder) days")) }
        if resultQuery.seconds > 0 { parts.append("≥ " + Duration.seconds(resultQuery.seconds).formatted(.units(width: .abbreviated))) }
        if resultQuery.hasDates {
            parts.append(resultQuery.start.formatted(date: .abbreviated, time: .omitted) + " – " +
                         resultQuery.end.formatted(date: .abbreviated, time: .omitted))
        }
        return parts
    }

    @ViewBuilder
    private var Filters: some View {
        NavigationStack {
            Form {
                RuleFields(query: $query)
                Button("Reset") { query = MediaQuery() }
            }
            .scrollIndicators(.hidden)
            .scrollContentBackground(.hidden).background { PhotoCleanerBackground() }
            .navigationTitle("Filters")
            .toolbar { Button("Done") { isFiltering = false } }
        }
    }

    /*
     MARK: - Actions
     */

    private func findMatches() async {
        guard
            navigation.sectionSelected == .search,
            !isFiltering
        else { return }

        isRunning = true
        do {
            try await Task.sleep(for: .milliseconds(180))
        } catch { return }

        let phrase = SearchPhrase(query.text)
        let effective = query.applying(phrase)
        let results = await effective.find(items: library.photos, catalog: library.catalog, session: library.session,
                                           shouldProtect: library.isProtectingFavorites)
        guard
            !Task.isCancelled
        else { return }

        parsed = phrase
        resultQuery = effective
        matches = results
        isRunning = false
    }
}
