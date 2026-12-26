import Photos
import SwiftUI

struct BattlePair: Identifiable {
    let first: PhotoItem
    let second: PhotoItem
    let round: Int
    var id: Int { round }
}

struct BattleComparison: View {

    /*
     MARK: - Properties
     */

    let pair: BattlePair
    let selectAction: (String?) -> Void
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.isPrivateReview) private var isPrivateReview
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @Environment(\.dynamicTypeSize) private var sizeText
    @AppStorage("battleSplit") private var isSplit = false
    @AppStorage("swipeHaptic") private var haptic = SwipeHaptic.medium
    @State private var zoom = ComparisonZoom()
    @State private var match: BattleAnalysis.Match?
    @State private var fraction = 0.5
    @State private var isReversed = false
    @State private var ready = Set<String>()
    @State private var retry = 0
    @State private var canRetry = false
    @GestureState private var zoomActive: ComparisonZoom?
    @GestureState private var isHoldingImage = false
    @GestureState private var isHoldingControl = false

    private var isShowingSecond: Bool { (isHoldingImage || isHoldingControl) != isReversed }
    private var isLoaded: Bool { ready.contains(pair.first.id) && ready.contains(pair.second.id) }
    private var isSplitActive: Bool { isLoaded && isSplit }

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(spacing: 12) {
            Header
            GeometryReader { geometry in
                let size = geometry.size
                ZStack {
                    layer(pair.first, in: size)
                    layer(pair.second, in: size)
                        .mask(alignment: .trailing) {
                            Rectangle().frame(width: size.width * (isSplitActive ? 1 - fraction : isShowingSecond ? 1 : 0))
                        }
                }
                .environment(\.isPrivateReview, false)
                .id(retry)
                .frame(width: size.width, height: size.height)
                .clipped()
                .contentShape(.rect)
                .privateMedia(photo: pair.first)
                .gesture(magnification(in: size), isEnabled: isLoaded)
                .simultaneousGesture(pan(in: size), isEnabled: zoom.scale > 1)
                .simultaneousGesture(hold, isEnabled: !isSplit && isLoaded && !isPrivateReview)
                .onTapGesture(count: 2) { point in toggleZoom(around: point, in: size) }
                .overlay(alignment: .top) { Labels }
                .overlay {
                    if isSplitActive { divider(in: size) }
                }
                .overlay {
                    if !isLoaded {
                        if canRetry {
                            Button("Retry download", systemImage: "arrow.clockwise") { retry += 1 }
                                .photoControlStyle()
                                .controlSize(.large)
                        } else {
                            ProgressView()
                                .padding(16)
                                .photoGlass(in: .circle)
                        }
                    }
                }
            }
            .background(.black)

            /*
             */

            BattleInsights(pair: pair, isLoaded: isLoaded, selection: match?.id, focusAction: focus)
            if isSplit {
                Label("Drag the divider", systemImage: "arrow.left.and.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 10)
            } else {
                HoldControl
            }

            HStack(spacing: 10) {
                choice(pair.first, title: "Keep A")
                choice(pair.second, title: "Keep B")
            }
            .disabled(!isLoaded)
            .padding(.horizontal, 16)
        }
        .padding(.vertical, 8)
        .background {
            LinearGradient(colors: [theme.color.opacity(0.26), .black, theme.color.opacity(0.18)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .background(.black)
                .ignoresSafeArea()
        }
        .environment(\.colorScheme, .dark)
        .onChange(of: zoom.scale) {
            if zoom.scale <= 1 { match = nil }
        }
        .sensoryFeedback(trigger: isShowingSecond) { _, _ in haptic.impact }
        .sensoryFeedback(.selection, trigger: isSplit) { _, _ in haptic != .off }
        .task(id: retry) {
            canRetry = false
            do {
                try await Task.sleep(for: .seconds(6))
                canRetry = true
            } catch {}
        }
    }

    @ViewBuilder
    private var Header: some View {
        HStack(spacing: 12) {
            Button("Close", systemImage: "xmark") { selectAction(nil) }
                .accessibilityIdentifier("compare-close")
                .labelStyle(.iconOnly)
                .photoControlStyle()
                .buttonBorderShape(.circle)
            Picker("Compare A/B", selection: $isSplit) {
                Text("Hold").tag(false)
                Text("Split").tag(true)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("compare-mode")
            .frame(maxWidth: 350)
            Button(zoom.scale == 1 ? "Zoom both" : "Reset zoom",
                   systemImage: zoom.scale == 1 ? "plus.magnifyingglass" : "minus.magnifyingglass") {
                toggleZoom(around: CGPoint(x: 0.5, y: 0.5), in: CGSize(width: 1, height: 1))
            }
            .labelStyle(.iconOnly)
            .photoControlStyle()
            .buttonBorderShape(.circle)
            .disabled(!isLoaded)
        }
        .controlSize(.large)
        .padding(.horizontal, 16)
    }

    @ViewBuilder
    private var Labels: some View {
        HStack {
            if isSplitActive || !isShowingSecond { badge("A") }
            Spacer()
            if isSplitActive || isShowingSecond { badge("B") }
        }
        .padding(12)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var HoldControl: some View {
        Label("Hold to swap", systemImage: "arrow.left.arrow.right")
            .font(.subheadline.bold())
            .padding(.horizontal, 22)
            .padding(.vertical, 13)
            .photoGlass(in: .capsule, tint: isShowingSecond ? theme.color : nil)
            .contentShape(.capsule)
            .gesture(DragGesture(minimumDistance: 0).updating($isHoldingControl) { _, state, _ in
                state = true
            })
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("Swap photos")
            .accessibilityValue(Text(verbatim: isShowingSecond ? "B" : "A"))
            .accessibilityAction { isReversed.toggle() }
    }

    @ViewBuilder
    private func badge(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.system(.headline, design: .rounded, weight: .heavy))
            .padding(.horizontal, 15)
            .padding(.vertical, 10)
            .background(.black.opacity(0.76), in: .capsule)
    }

    @ViewBuilder
    private func choice(_ photo: PhotoItem, title: LocalizedStringKey) -> some View {
        Button { selectAction(photo.id) } label: {
            HStack(spacing: 8) {
                if !sizeText.isAccessibilitySize {
                    PhotoImage(photo: photo, style: .thumbnail)
                        .frame(width: 36, height: 36)
                        .clipShape(.circle)
                        .accessibilityHidden(true)
                }
                Text(title).font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, sizeText.isAccessibilitySize ? 15 : 9)
            .frame(maxWidth: .infinity)
            .photoGlass(in: .capsule, tint: theme.color, isInteractive: true)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func layer(_ photo: PhotoItem, in size: CGSize) -> some View {
        let transform = zoomActive ?? zoom
        let correction = photo.id == pair.second.id ? match?.correction ?? .zero : .zero
        PhotoImage(photo: photo, style: .preview) { isReady in
            if isReady {
                ready.insert(photo.id)
            } else {
                ready.remove(photo.id)
            }
        }
        .scaleEffect(transform.scale)
        .offset(transform.getOffset(image: getSize(photo), in: size, correction: correction))
        .frame(width: size.width, height: size.height)
        .clipped()
        .background(.black)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func divider(in size: CGSize) -> some View {
        Rectangle()
            .fill(.white)
            .frame(width: 2)
            .shadow(color: .black.opacity(0.7), radius: 3)
            .overlay {
                Image(systemName: "arrow.left.and.right")
                    .font(.subheadline.bold())
                    .frame(width: 44, height: 44)
                    .photoGlass(in: .circle, tint: theme.color, isInteractive: true)
                    .overlay { Circle().strokeBorder(.white.opacity(0.7)) }
            }
            .frame(width: 48)
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("pair"))
                .onChanged { value in
                    updateDivider(value.location.x / max(1, size.width))
                })
            .position(x: size.width * fraction, y: size.height * 0.5)
            .coordinateSpace(.named("pair"))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Drag the divider")
            .accessibilityValue(Text(Double(fraction), format: .percent.precision(.fractionLength(0))))
            .accessibilityAdjustableAction { direction in
                updateDivider(fraction + (direction == .increment ? 0.1 : -0.1))
            }
    }

    /*
     MARK: - Gestures
     */

    private var hold: some Gesture {
        LongPressGesture(minimumDuration: 0.16)
            .sequenced(before: DragGesture(minimumDistance: 0))
            .updating($isHoldingImage) { value, state, _ in
                if case .second(true, _) = value { state = true }
            }
    }

    private func pan(in size: CGSize) -> some Gesture {
        let image = getSize(isShowingSecond && !isSplit ? pair.second : pair.first)
        return DragGesture(minimumDistance: 10)
            .updating($zoomActive) { value, state, _ in
                state = zoom.panned(by: value.translation, image: image, in: size)
            }
            .onEnded { value in
                zoom = zoom.panned(by: value.translation, image: image, in: size)
            }
    }

    private func magnification(in size: CGSize) -> some Gesture {
        func getZoom(_ value: MagnifyGesture.Value) -> ComparisonZoom {
            let anchor = value.startAnchor
            let point = CGPoint(x: anchor.x * size.width, y: anchor.y * size.height)
            let isSecond = isSplit ? anchor.x >= fraction : isShowingSecond
            return zoom.zoomed(by: value.magnification, around: point, image: getSize(isSecond ? pair.second : pair.first), in: size)
        }
        return MagnifyGesture()
            .updating($zoomActive) { value, state, _ in state = getZoom(value) }
            .onEnded { value in zoom = getZoom(value) }
    }

    /*
     MARK: - Actions
     */

    private func focus(_ target: BattleAnalysis.Match) {
        withAnimation(isMotionReduced ? nil : .snappy(duration: 0.28)) {
            match = target
            zoom = .focused(on: target.first.region)
            fraction = 0.5
        }
    }

    private func toggleZoom(around point: CGPoint, in size: CGSize) {
        guard
            isLoaded
        else { return }

        let isSecond = isSplit ? point.x > size.width * fraction : isShowingSecond
        let image = getSize(isSecond ? pair.second : pair.first)
        withAnimation(isMotionReduced ? nil : .snappy(duration: 0.22)) {
            zoom = zoom.scale > 1 ? ComparisonZoom() : zoom.zoomed(by: 2.5, around: point, image: image, in: size)
        }
    }

    private func updateDivider(_ position: CGFloat) {
        fraction = min(0.94, max(0.06, position))
    }

    private func getSize(_ photo: PhotoItem) -> CGSize {
        CGSize(width: photo.asset.pixelWidth, height: photo.asset.pixelHeight)
    }
}
