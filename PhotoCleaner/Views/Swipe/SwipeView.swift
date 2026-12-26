import SwiftUI

struct SwipeView: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel
    @Environment(\.dynamicTypeSize) private var sizeText
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverEnabled

    @Environment(\.isPrivateReview) private var isPrivateReview
    @Environment(\.scenePhase) private var phase
    @AppStorage("swipeFilmstrip") private var isFilmstripEnabled = true
    @State private var previewNext: PhotoItem?
    @State private var countPreloaded = MediaBudget.preloadCount
    @AppStorage("swipeReach") private var reach = SwipeReach.middle
    @AppStorage("swipeReversed") private var isReversed = false
    @AppStorage("swipeHaptic") private var haptic = SwipeHaptic.medium
    @State private var isTimerPaused = false
    @State private var idCompressible: String?
    @State private var itemCompression: PhotoItem?
    @State private var isGoalReached = false
    @Namespace private var transitionCard
    @State private var photoPreview: PhotoItem?
    @State private var isSummaryVisible = false
    @State private var isChoosingSession = false
    @State private var isZoomed = false
    @State private var photoDetails: PhotoItem?
    @Environment(\.cleanerTheme) private var theme
    @State private var idsReady = Set<String>()
    @State private var decision: SwipeSession.Decision?
    @State private var recentItem: PhotoItem?
    @GestureState private var undoDistance = 0.0
    @State private var undoOrigin: SwipeSession.Decision?
    @State private var isShowingHistory = false
    @State private var isFocusMode = false
    @State private var areControlsHidden = false
    @State private var groupBattle: MediaSection?
    @State private var itemAlbum: PhotoItem?
    @State private var shouldShowGoalAfterBattle = false
    @State private var accents: [String: Color] = [:]
    @State private var feedback: SwipeCard.Feedback?

    private var isFocused: Bool { isFocusMode && !library.photosVisible.isEmpty }

    private var canHideControls: Bool {
        guard
            isFocused,
            !isVoiceOverEnabled,
            !sizeText.isAccessibilitySize,
            session.timeRemaining == nil,
            let identifier = session.idsVisible.first,
            idsReady.contains(identifier)
        else { return false }

        return true
    }

    private var shouldHideControls: Bool { canHideControls && areControlsHidden }

    private var canRunTimer: Bool {
        guard
            navigation.sectionSelected == .swipe,
            !navigation.isSettingsPresented,
            !isShowingHistory,
            !isChoosingSession,
            !library.isFavoriting,
            photoPreview == nil,
            previewNext == nil,
            itemCompression == nil,
            groupBattle == nil,
            itemAlbum == nil,
            !isGoalReached,
            recentItem == nil,
            photoDetails == nil,
            let identifier = session.idsVisible.first
        else { return false }

        return idsReady.contains(identifier)
    }

    private var photoAccent: Color? {
        guard
            !isPrivateReview,
            theme != .pureBlack,
            let identifier = session.idsVisible.first
        else { return nil }

        return accents[identifier] ?? theme.color
    }

    private var photoGlow: Color? {
        guard
            let photoAccent
        else { return nil }

        let strength = feedback?.strength ?? 0
        return photoAccent
            .mix(with: feedback?.tint ?? photoAccent, by: strength * 0.88)
            .opacity(0.38 + strength * 0.34)
    }

    private var durationUndo: Double { isMotionReduced ? 0.12 : 0.36 }

    private var undoTransition: AnyTransition {
        guard
            !isMotionReduced,
            let undoOrigin
        else { return .opacity }

        if
            undoOrigin == .trash,
            !isFocused
        {
            return .scale(scale: 0.18, anchor: .bottomTrailing)
                .combined(with: .offset(y: 96))
                .combined(with: .opacity)
        }

        return .move(edge: undoOrigin.goesRight(isReversed: isReversed) ? .trailing : .leading)
            .combined(with: .scale(scale: 0.94, anchor: .bottom))
            .combined(with: .opacity)
    }

    private var session: SwipeSession {
        library.session
    }

    /*
     MARK: - Body
     */

    var body: some View {
        PhotoPage(title: "Swipe", isHeaderVisible: !isFocused, glow: photoGlow) {
            if library.photos.isEmpty {
                ContentUnavailableView {
                    DeckArtwork(symbol: "photo.stack.fill")
                    Text("No photos yet")
                } description: {
                    Text("Photos you add to your library will appear here.")
                }
            } else if let photo = library.photosVisible.first {
                if !isFocused { ProgressHeader }

                /*
                 */

                Color.clear
                    .overlay {
                        CardStack
                            .disabled(isTimerPaused)
                            .padding(.horizontal, isFocused ? -20 : 0)
                            .ignoresSafeArea(edges: isFocused ? .vertical : [])
                    }
                    .matchedTransitionSource(id: "current", in: transitionCard)
                    .overlay(alignment: .topLeading) {
                        if !isFocused {
                            battleLink(for: photo)
                                .padding(14)
                        }
                    }
                    .overlay {
                        if
                            !isMotionReduced, undoDistance > 0, session.canUndo,
                            let item = session.lastSwipe.flatMap(library.getItem)
                        {
                            PhotoImage(photo: item, style: .thumbnail)
                                .frame(width: 90, height: 110)
                                .clipShape(.rect(cornerRadius: 20))
                                .shadow(radius: 8)
                                .scaleEffect(min(1.5, 0.7 + undoDistance / 120))
                                .allowsHitTesting(false)
                        }
                    }
                    .overlay {
                        if isTimerPaused {
                            Button("Resume", systemImage: "play.fill") { isTimerPaused = false }
                                .photoControlStyle()
                                .controlSize(.large)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(.black.opacity(0.7), in: .rect(cornerRadius: 30))
                        }
                    }
                    .overlay {
                        if isFocused { cinemaControls(for: photo) }
                    }
                    .transition(.asymmetric(insertion: undoTransition, removal: .identity))
                    .task(id: photo.id) { await library.measureIfNeeded(photo) }
                    .task(id: photo.id) {
                        let allowed = await CompressionLibrary.canCompress(photo)
                        if !Task.isCancelled { idCompressible = allowed ? photo.id : nil }
                    }
                    .padding(.bottom, isFocused ? 0 : 12)

                /*
                 */

                if !isFocused && !sizeText.isAccessibilitySize {
                    Group {
                        if isFilmstripEnabled {
                            SwipeFilmstrip(decision: $recentItem) { previewNext = $0 }
                        } else {
                            RecentDecisions(item: $recentItem)
                        }
                    }
                    .disabled(decision != nil || undoOrigin != nil || isTimerPaused)
                }

                if !isFocused { decisions(for: photo) }
            } else {
                SessionSummary
            }
        }
        .statusBarHidden(isFocused)
        .onChange(of: photoAccent, initial: true) {
            if theme == .adaptive { AdaptivePalette.shared.select(photoAccent) }
        }
        .onChange(of: phase, initial: true) {
            countPreloaded = phase == .active ? MediaBudget.preloadCount : 0
        }
        .onReceive(NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)) { _ in
            if phase == .active { countPreloaded = MediaBudget.preloadCount }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            if phase == .active { countPreloaded = MediaBudget.preloadCount }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.batteryLevelDidChangeNotification)) { _ in
            if phase == .active { countPreloaded = MediaBudget.preloadCount }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            countPreloaded = 0
        }
        .fullScreenCover(item: $previewNext) { PhotoPreview(photo: $0, isInspecting: true) }
        .task(id: canHideControls && !areControlsHidden && canRunTimer) {
            guard
                canHideControls,
                !areControlsHidden,
                canRunTimer
            else { return }

            do {
                try await Task.sleep(for: .seconds(3.5))
                areControlsHidden = true
            } catch {}
        }
        .fullScreenCover(item: $groupBattle, onDismiss: finishBattle) { group in
            if isMotionReduced {
                match(for: group)
            } else {
                match(for: group).navigationTransition(.zoom(sourceID: "current", in: transitionCard))
            }
        }
        .sheet(item: $recentItem) { item in
            DecisionEditor(photo: item)
        }
        .sheet(item: $itemAlbum) { item in
            SwipeAlbumPicker(photo: item)
        }
        .animation(isMotionReduced ? nil : .easeInOut(duration: 0.24), value: photoAccent)
        .task(id: undoOrigin) {
            guard
                undoOrigin != nil
            else { return }

            // Image loading may animate indefinitely. Only lock input for the card transition.
            do {
                try await Task.sleep(for: .seconds(durationUndo))
                undoOrigin = nil
            } catch {}
        }
        .onChange(of: session.batch?.timerID) { isTimerPaused = false }
        .onChange(of: session.idsVisible.first) {
            if phase == .active { countPreloaded = MediaBudget.preloadCount }
            feedback = nil
            if session.idsVisible.isEmpty { isFocusMode = false }
        }
        .sheet(item: $itemCompression) { item in
            NavigationStack {
                CompressionEditor(item: item) { itemCompression = nil }
                    .toolbar {
                        Button("Close", systemImage: "xmark") { itemCompression = nil }
                    }
            }
        }
        .onChange(of: library.volumeMarked.bytes) { previous, value in
            let ledger = library.ledger
            if
                ledger.hasGoal,
                ledger.completed + previous < ledger.target,
                ledger.completed + value >= ledger.target,
                navigation.sectionSelected == .swipe
            {
                if groupBattle == nil {
                    isGoalReached = true
                } else {
                    shouldShowGoalAfterBattle = true
                }
            }
        }
        .sensoryFeedback(.success, trigger: isGoalReached) { _, reached in reached && haptic != .off }
        .alert("Selection target reached", isPresented: $isGoalReached) {
            Button("Review trash", action: navigation.showReview)
            Button("Keep swiping", role: .cancel) {}
        } message: {
            Text("Check the selected files before deleting. Nothing has been removed yet.")
        }
        .sheet(isPresented: $isShowingHistory) {
            SwipeHistoryView()
        }
        .sheet(isPresented: $isChoosingSession) {
            SessionPicker()
        }
        .sheet(item: $photoDetails) { photo in
            PhotoDetails(photo: photo)
        }
        .fullScreenCover(item: $photoPreview) { photo in
            if isMotionReduced {
                PhotoPreview(photo: photo, isSwipe: true, isZoomed: isZoomed)
            } else {
                PhotoPreview(photo: photo, isSwipe: true, isZoomed: isZoomed)
                    .navigationTransition(.zoom(sourceID: "current", in: transitionCard))
            }
        }
        .sensoryFeedback(trigger: session.countReviewed) { _, _ in haptic.impact }
    }

    @ViewBuilder
    private var CardStack: some View {
        let next = session.idsUpcoming
        let isReady = next.first.map(idsReady.contains) ?? false
        let depth = isReady ? countPreloaded : min(1, countPreloaded)
        let photos = next.prefix(1 + depth).compactMap(library.getItem)
        ZStack {
            ForEach(Array(photos.enumerated()), id: \.element.id) { index, item in
                let isCurrent = item.id == photos.first?.id
                SwipeCard(
                    photo: item,
                    isFocused: isFocused,
                    isReversed: isReversed,
                    haptic: haptic,
                    accent: $accents[item.id],
                    updateFeedbackAction: { feedback = $0 },
                    isCurrent: isCurrent,
                    isRevealed: isCurrent || (decision != nil && index == 1),
                    depth: isCurrent ? 0 : max(0, CGFloat(index) - (isMotionReduced ? 0 : CGFloat(decision == nil ? feedback?.strength ?? 0 : 1))),
                    isReady: idsReady.contains(item.id),
                    decision: isCurrent ? decision : nil,
                    setReadyAction: { setReady($0, for: item.id) },
                    canSkip: session.canSkip,
                    toggleControlsAction: {
                        if canHideControls { areControlsHidden.toggle() }
                    },
                    previewAction: { zoom in
                        isZoomed = zoom
                        photoPreview = item
                    },
                    favoriteAction: { library.favorite(item) },
                    albumAction: { itemAlbum = item },
                    postponeAction: { library.postpone(item.id, days: $0) },
                    moveAction: { library.skip(item.id) },
                    swipeAction: { swipe($0, photo: item) }
                )
                .zIndex(Double(3 - index))
                .transition(.asymmetric(insertion: isCurrent ? undoTransition : .opacity, removal: .identity))
                .allowsHitTesting(undoOrigin == nil)
            }
        }
    }

    /*
     MARK: - Progress
     */

    @ViewBuilder
    private func battleLink(for photo: PhotoItem) -> some View {
        if
            !photo.isVideo,
            library.catalog.positionsSimilar[photo.id] != nil
        {
            SwipeSeriesButton(item: photo) { groupBattle = $0 }
                .opacity(feedback == nil ? 1 : 0)
                .disabled(isTimerPaused || decision != nil || undoOrigin != nil || feedback != nil)
        }
    }

    @ViewBuilder
    private func match(for group: MediaSection) -> some View {
        NavigationStack {
            if let game = PhotoBattle(identifiers: group.items.map(\.id)) {
                BattleMatch(group: group, game: game, closeAction: { groupBattle = nil })
            }
        }
    }

    @ViewBuilder
    private func cinemaControls(for photo: PhotoItem) -> some View {
        VStack(spacing: 8) {
            ProgressLine
            VStack(alignment: .leading, spacing: 10) {
                ProgressHeader
                battleLink(for: photo)
            }
            .background {
                LinearGradient(colors: [.black.opacity(0.66), .clear], startPoint: .top, endPoint: .bottom)
                    .padding(.horizontal, -20)
                    .padding(.bottom, -26)
                    .ignoresSafeArea(edges: .top)
                    .allowsHitTesting(false)
            }
            .opacity(shouldHideControls ? 0 : 1)
            .allowsHitTesting(!shouldHideControls)
            .accessibilityHidden(shouldHideControls)

            Spacer(minLength: 0)

            decisions(for: photo)
                .background {
                    LinearGradient(colors: [.clear, .black.opacity(0.76)], startPoint: .top, endPoint: .bottom)
                        .padding(.horizontal, -20)
                        .padding(.top, -40)
                        .ignoresSafeArea(edges: .bottom)
                        .allowsHitTesting(false)
                }
                .opacity(shouldHideControls ? 0 : 1)
                .allowsHitTesting(!shouldHideControls)
                .accessibilityHidden(shouldHideControls)
        }
        .padding(.top, 8)
        .environment(\.colorScheme, .dark)
        .animation(isMotionReduced ? nil : .easeInOut(duration: 0.22), value: shouldHideControls)
    }

    @ViewBuilder
    private func decisions(for photo: PhotoItem) -> some View {
        PhotoDecisionBar {
            if reach == .left { UndoButton }
            decisionButton(.getChoice(isRight: false, isReversed: isReversed), photo: photo)
            if reach == .middle { UndoButton }
            decisionButton(.getChoice(isRight: true, isReversed: isReversed), photo: photo)
            if reach == .right { UndoButton }
        }
        .frame(maxWidth: reach == .middle ? .infinity : 320)
        .frame(maxWidth: .infinity, alignment: reach == .left ? .leading : .trailing)
        .disabled(isTimerPaused)
        .allowsHitTesting(decision == nil && undoOrigin == nil)
        .padding(.top, 4)
        .padding(.bottom, 12)
    }

    @ViewBuilder
    private var ProgressLine: some View {
        ProgressView(value: Double(session.countReviewed), total: Double(max(1, session.ids.count)))
            .tint(theme.light)
            .shadow(color: theme.color.opacity(0.72), radius: 5)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }

    @ViewBuilder
    private var ProgressHeader: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                if isFocused {
                    Button("Exit cinema mode", systemImage: "xmark", action: toggleFocus)
                        .labelStyle(.iconOnly)
                        .photoControlStyle()
                        .controlSize(.large)
                        .buttonBorderShape(.circle)
                } else {
                    let title = session.timeRemaining == nil ? session.title : String(localized: "Modes")
                    Button {
                        isChoosingSession = true
                    } label: {
                        ViewThatFits(in: .horizontal) {
                            Label(title, systemImage: "line.3.horizontal.decrease")
                            Text(title)
                            Label("Modes", systemImage: "line.3.horizontal.decrease")
                            Image(systemName: "line.3.horizontal.decrease")
                        }
                        .lineLimit(1)
                    }
                    .photoControlStyle()
                    .accessibilityLabel(title)
                }

                Spacer(minLength: 0)

                if let timerID = session.batch?.timerID {
                    SwipeTimerButton(timerID: timerID, canRun: canRunTimer, isPaused: $isTimerPaused)
                        .id(timerID)
                        .layoutPriority(1)
                } else if isFocused {
                    Text("\(session.countReviewed) / \(session.ids.count)")
                        .font(.subheadline.bold())
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .accessibilityLabel("\(session.countReviewed) of \(session.ids.count) reviewed")
                } else if !sizeText.isAccessibilitySize && !isFilmstripEnabled {
                    UpcomingPhotos
                }

                if isFocused {
                    Spacer(minLength: 0)
                } else {
                    Button("Decision history", systemImage: "clock.arrow.circlepath") {
                        isShowingHistory = true
                    }
                    .labelStyle(.iconOnly)
                    .photoControlStyle()
                    .controlSize(.large)
                    .buttonBorderShape(.circle)
                    .disabled(session.idsHistory.isEmpty)
                }

                PhotoMenu
            }
            .disabled(decision != nil || undoOrigin != nil)
            .padding(.top, isFocused ? 6 : 0)

            if !isFocused {
                if library.ledger.hasGoal {
                    GoalMeter(ledger: library.ledger, selected: library.volumeMarked.bytes)
                } else {
                    DecisionCounts
                }
            }

            if !isFocused { ProgressLine }
        }
        .animation(isMotionReduced ? nil : .snappy(duration: 0.24), value: session.countReviewed)
    }

    @ViewBuilder
    private var PhotoMenu: some View {
        if let item = library.photosVisible.first {
            Menu {
                Menu("Later", systemImage: "clock") {
                    ForEach([1, 7, 30], id: \.self) { days in
                        Button(days == 1 ? "Tomorrow" : days == 7 ? "In a week" : "In 30 days") {
                            library.postpone(item.id, days: days)
                        }
                    }
                }
                Button(isFocused ? "Exit cinema mode" : "Cinema mode", systemImage: "viewfinder", action: toggleFocus)
                    .accessibilityIdentifier("swipe-cinema")
                if !isFocused {
                    Toggle("Decision filmstrip", systemImage: "film", isOn: $isFilmstripEnabled)
                }
                if isFocused {
                    Button("View full photo", systemImage: "arrow.up.left.and.arrow.down.right") {
                        isZoomed = false
                        photoPreview = item
                    }
                    Button("Decision history", systemImage: "clock.arrow.circlepath") {
                        isShowingHistory = true
                    }
                    .disabled(session.idsHistory.isEmpty)
                }

                Divider()
                Button("Favorite and keep", systemImage: "heart.fill") { library.favorite(item) }
                    .disabled(isTimerPaused)
                Button("Keep in album", systemImage: "rectangle.stack.fill") { itemAlbum = item }
                    .disabled(isTimerPaused)
                    .accessibilityIdentifier("swipe-album")
                Button("Move to end", systemImage: "arrow.down.to.line") { library.skip(item.id) }
                    .disabled(!session.canSkip || isTimerPaused)
                Button("Compress", systemImage: "arrow.down.right.and.arrow.up.left") {
                    itemCompression = item
                }
                .disabled(idCompressible != item.id)
                Button("Details", systemImage: "info.circle") { photoDetails = item }
            } label: {
                Label("Photo actions", systemImage: "ellipsis")
                    .labelStyle(.iconOnly)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
        }
    }

    @ViewBuilder
    private var DecisionCounts: some View {
        HStack(spacing: 14) {
            ViewThatFits(in: .horizontal) {
                Text("\(session.countReviewed) of \(session.ids.count) reviewed")
                Text("\(session.countReviewed)/\(session.ids.count)")
            }
            .foregroundStyle(.secondary)
            .accessibilityLabel("\(session.countReviewed) of \(session.ids.count) reviewed")

            Spacer(minLength: 0)

            ViewThatFits(in: .horizontal) {
                Label(library.volumeMarked.title, systemImage: "trash.fill")
                Label("\(session.idsMarked.count)", systemImage: "trash.fill")
            }
            .foregroundStyle(PhotoCleanerStyle.pink)
            .accessibilityLabel("\(session.idsMarked.count) in trash, \(library.volumeMarked.title)")

            Label("\(session.countKept)", systemImage: "checkmark.circle.fill")
                .foregroundStyle(theme.light)
                .accessibilityLabel("\(session.countKept) kept")
        }
        .font(sizeText.isAccessibilitySize ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .monospacedDigit()
        .contentTransition(.numericText())
    }

    @ViewBuilder
    private var UpcomingPhotos: some View {
        let items = session.idsUpcoming.dropFirst().compactMap(library.getItem)
        HStack(spacing: -18) {
            ForEach(Array(items.enumerated()), id: \.element.id) { position, item in
                PhotoImage(photo: item, style: .thumbnail)
                    .frame(width: 29, height: 35)
                    .clipShape(.rect(cornerRadius: 7))
                    .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(.white.opacity(0.7)) }
                    .rotationEffect(.degrees(Double(position - 1) * 8))
                    .zIndex(Double(items.count - position))
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func decisionButton(_ choice: SwipeSession.Decision, photo: PhotoItem) -> some View {
        let isKeeping = choice == .keep
        Button(isKeeping ? "Keep" : "Trash", systemImage: isKeeping ? "checkmark" : "trash.fill") {
            swipe(choice, photo: photo)
        }
        .buttonStyle(PhotoActionStyle(isDestructive: !isKeeping))
        .modifier(SwipeButtonFeedback(decision: choice, feedback: feedback))
        .disabled(!isKeeping && !idsReady.contains(photo.id))
    }

    @ViewBuilder
    private var UndoButton: some View {
        Button("Undo last swipe", systemImage: "arrow.uturn.backward", action: undoSwipe)
            .foregroundStyle(.primary)
            .labelStyle(.iconOnly)
            .photoControlStyle()
            .buttonBorderShape(.circle)
            .controlSize(.extraLarge)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .disabled(!session.canUndo)
            .scaleEffect(isMotionReduced ? 1 : 1 + min(undoDistance / 350, 0.2))
            .simultaneousGesture(DragGesture(minimumDistance: 12)
                .updating($undoDistance) { value, distance, _ in distance = max(0, -value.translation.height) }
                .onEnded { value in
                    if value.translation.height < -55 { undoSwipe() }
                })
    }

    @ViewBuilder
    private var SessionSummary: some View {
        ScrollView {
            VStack(spacing: 18) {
                if session.ids.isEmpty {
                    DeckArtwork(symbol: "photo.stack")
                    Text("Nothing to swipe")
                        .font(.system(.title, design: .rounded, weight: .bold))
                    Text("Try another collection. Protected favorites stay out of swipe sessions.")
                        .foregroundStyle(.secondary)
                } else {
                    let kept = session.getRecentDecisions(limit: 5, onlyKept: true).compactMap(library.getItem)
                    SessionFinish(
                        title: session.isTimeUp ? "Time’s up!" : "All caught up!",
                        subtitle: session.title,
                        symbol: session.timeRemaining != nil ? "timer" : session.isQuick ? "bolt.fill" : "checkmark",
                        countKept: session.countKept,
                        countMarked: session.countMarked,
                        total: session.ids.count,
                        highlights: kept
                    )
                    .scaleEffect(isMotionReduced || isSummaryVisible ? 1 : 0.92)
                    .animation(isMotionReduced ? nil : .spring(duration: 0.45), value: isSummaryVisible)
                }

                if
                    session.isQuick,
                    !session.nextQuick.isEmpty
                {
                    Button("Next \(session.nextQuick.count) photos", systemImage: "bolt.fill", action: library.startQuick)
                        .buttonStyle(PhotoActionStyle())
                }

                if
                    session.isTimeUp,
                    session.countReviewed < session.ids.count
                {
                    Button("Another minute", systemImage: "timer") {
                        library.startTimedSession(session.ids.filter { !session.isReviewed($0) })
                    }
                    .buttonStyle(PhotoActionStyle())
                }

                if !session.idsMarked.isEmpty {
                    Button("Review trash", systemImage: "trash", action: navigation.showReview)
                        .buttonStyle(PhotoActionStyle())
                }

                Button("Change collection", systemImage: "line.3.horizontal.decrease") {
                    isChoosingSession = true
                }
                .photoControlStyle()
                .controlSize(.large)

                if !session.idsHistory.isEmpty {
                    Button("Decision history", systemImage: "clock.arrow.circlepath") {
                        isShowingHistory = true
                    }
                    .photoControlStyle()
                    .controlSize(.large)
                }

                if session.countKept > 0 {
                    Button("Start over", systemImage: "arrow.clockwise", action: library.startOver)
                        .photoControlStyle()
                        .controlSize(.large)
                }

                if
                    session.canUndo,
                    !session.isTimeUp
                {
                    Button("Undo last swipe", systemImage: "arrow.uturn.backward", action: undoSwipe)
                        .photoControlStyle()
                        .controlSize(.large)
                }
            }
            .multilineTextAlignment(.center)
            .padding(.vertical, 20)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollIndicators(.hidden)
        .onAppear { isSummaryVisible = true }
        .onDisappear { isSummaryVisible = false }
        .sensoryFeedback(.success, trigger: isSummaryVisible) { _, visible in
            visible && haptic != .off && (session.isQuick || session.isTimeUp) && !session.ids.isEmpty
        }
    }

    /*
     MARK: - Actions
     */

    private func undoSwipe() {
        guard
            decision == nil,
            undoOrigin == nil,
            let last = session.undoDecision
        else { return }

        undoOrigin = last
        withAnimation(isMotionReduced ? .linear(duration: durationUndo) : .spring(duration: durationUndo, bounce: 0.13)) {
            library.undo()
        }
    }

    private func toggleFocus() {
        areControlsHidden = false
        withAnimation(isMotionReduced ? nil : .snappy(duration: 0.28)) {
            isFocusMode.toggle()
        }
    }

    private func finishBattle() {
        if shouldShowGoalAfterBattle {
            shouldShowGoalAfterBattle = false
            isGoalReached = true
        }
    }

    private func setReady(_ isReady: Bool, for id: String) {
        if isReady {
            idsReady.insert(id)
        } else {
            idsReady.remove(id)
        }
    }

    private func swipe(_ choice: SwipeSession.Decision, photo: PhotoItem) {
        guard
            decision == nil,
            undoOrigin == nil,
            choice == .keep || idsReady.contains(photo.id)
        else { return }

        withAnimation(isMotionReduced ? .linear(duration: 0.1) : .easeOut(duration: 0.22)) {
            decision = choice
        } completion: {
            library.swipe(photo.id, decision: choice)
            decision = nil
        }
    }
}
