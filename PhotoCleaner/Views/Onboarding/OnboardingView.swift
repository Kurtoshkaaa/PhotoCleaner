import SwiftUI

struct OnboardingView: View {

    /*
     MARK: - Properties
     */

    var isReplay = false
    @StateObject private var viewModel = OnboardingViewModel()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.dynamicTypeSize) private var sizeText
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @AppStorage("swipeReversed") private var isReversed = false
    @State private var stepReady: OnboardingState = .goal
    @State private var scrollPosition = ScrollPosition(edge: .top)

    private var isDemo: Bool {
        viewModel.state != .goal && viewModel.state != .permissions && viewModel.state != .screenshots
    }

    private var canAdvance: Bool { stepReady == viewModel.state && !viewModel.isRequestingAccess }

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(spacing: 16) {
            Header

            GeometryReader { geometry in
                let isCompact = geometry.size.height < 520
                let shouldLeadWithText = sizeText.isAccessibilitySize || (isCompact && sizeText >= .xxLarge)
                ScrollView {
                    ZStack {
                        VStack(spacing: isCompact ? 16 : 26) {
                            if shouldLeadWithText { Introduction }

                            Artwork
                                .frame(maxWidth: min(360, geometry.size.height * (isCompact ? 0.54 : 0.6)))

                            if !shouldLeadWithText { Introduction }
                        }
                        .opacity(isDemo ? 1 : 0)
                        .frame(height: isDemo ? nil : 0)
                        .allowsHitTesting(isDemo)
                        .accessibilityHidden(!isDemo)

                        if !isDemo {
                            PersonalizedPage
                                .id(viewModel.state)
                                .transition(.opacity)
                        }
                    }
                    .animation(isMotionReduced ? nil : .easeOut(duration: 0.28), value: viewModel.state)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                }
                .scrollPosition($scrollPosition)
                .defaultScrollAnchor(.center, for: .alignment)
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
                .onChange(of: viewModel.state) {
                    scrollPosition.scrollTo(edge: .top)
                }
            }

            /*
             */

            ProgressIndicator
            ContinueButton
        }
        .padding(.horizontal, 24)
        .background { PhotoCleanerBackground() }
        .onAppear {
            if !isReplay { ProductMetrics.record(.onboardingStarted) }
        }
        .task(id: viewModel.state) {
            await waitForTransition()
        }
    }

    @ViewBuilder
    private var Header: some View {
        ZStack {
            layers { step in
                Label(step.feature, systemImage: step.symbol)
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(theme.light)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 50)

            HStack {
                if viewModel.state != .goal {
                    headerButton("Back", symbol: "chevron.left", tapAction: viewModel.goBack)
                        .accessibilityIdentifier("onboarding-back")
                        .allowsHitTesting(canAdvance)
                } else {
                    Color.clear.frame(width: 44, height: 44)
                }

                Spacer()
                if isReplay {
                    headerButton("Close", symbol: "xmark") { dismiss() }
                }
            }
        }
        .padding(.top, 6)
    }

    @ViewBuilder
    private func headerButton(_ title: LocalizedStringKey, symbol: String, tapAction: @escaping () -> Void) -> some View {
        Button(action: tapAction) {
            Image(systemName: symbol)
                .font(.headline.bold())
                .frame(width: 44, height: 44)
                .photoGlass(in: .circle, isInteractive: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    @ViewBuilder
    private var PersonalizedPage: some View {
        VStack(spacing: 22) {
            introduction(viewModel.state)
            if viewModel.state == .goal {
                GoalPicker(selection: $viewModel.focus)
            } else {
                PlanExample(focus: viewModel.focus, isScreenshots: viewModel.state == .screenshots)
            }
        }
        .frame(maxWidth: 470)
    }

    @ViewBuilder
    private var Introduction: some View {
        layers(alignment: .top) { step in
            if step != .goal && step != .permissions && step != .screenshots {
                introduction(step)
            }
        }
    }

    @ViewBuilder
    private func introduction(_ step: OnboardingState) -> some View {
        VStack(spacing: 14) {
            Text(step.title(for: viewModel.focus))
                .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            Text(step.getDescription(focus: viewModel.focus, isReversed: isReversed, isReplay: isReplay))
                .font(.body)
                .foregroundStyle(PhotoCleanerStyle.secondaryText)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 6)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 470)
    }

    @ViewBuilder
    private var ContinueButton: some View {
        Button(action: continueOnboarding) {
            layers { step in
                HStack {
                    Text(buttonTitle(step))
                    Image(systemName: isReplay && step == .permissions ? "checkmark" : "arrow.right")
                        .accessibilityHidden(true)
                }
            }
        }
        .accessibilityLabel(buttonTitle(viewModel.state))
        .accessibilityIdentifier("onboarding-next-\(viewModel.index + 1)")
        .buttonStyle(PhotoActionStyle())
        .allowsHitTesting(canAdvance)
        .frame(maxWidth: 470)
        .padding(.bottom, 16)
    }

    @ViewBuilder
    private var ProgressIndicator: some View {
        HStack(spacing: 7) {
            ForEach(viewModel.steps, id: \.self) { step in
                Capsule()
                    .fill(step == viewModel.state ? theme.light : .primary.opacity(0.22))
                    .frame(width: step == viewModel.state ? 26 : 8, height: 8)
            }
        }
        .animation(isMotionReduced ? nil : OnboardingMotion.progress, value: viewModel.state)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(viewModel.index + 1) of \(viewModel.steps.count)")
    }

    @ViewBuilder
    private var Artwork: some View {
        Color.clear
            .aspectRatio(sizeText.isAccessibilitySize ? 0.8 : 1.1, contentMode: .fit)
            .background {
                EllipticalGradient(colors: [theme.color.opacity(0.35), .clear], endRadiusFraction: 0.5)
                    .scaleEffect(1.36)
            }
            .overlay {
                layers { step in
                    let isActive = step == viewModel.state
                    Group {
                        switch step {
                        case .goal, .permissions, .screenshots:
                            EmptyView()
                        case .battle:
                            BattleExample()
                        case .smartClean:
                            Image(.onboardingImageStep3)
                                .resizable()
                                .scaledToFit()
                                .accessibilityHidden(true)
                        case .swiping:
                            PracticeDeck()
                        case .compression:
                            CompressionExample()
                        }
                    }
                    .scaleEffect(isMotionReduced || isActive ? 1 : 0.95)
                    .animation(isMotionReduced ? nil : OnboardingMotion.scaleIn, value: isActive)
                }
            }
    }

    /*
     MARK: - Helpers
     */

    // Measure all pages together so changing the copy never moves the artwork or controls.
    @ViewBuilder
    private func layers<Content: View>(
        alignment: Alignment = .center,
        @ViewBuilder content: @escaping (OnboardingState) -> Content
    ) -> some View {
        ZStack(alignment: alignment) {
            ForEach(viewModel.steps, id: \.self) { step in
                let isActive = step == viewModel.state
                let animation = isActive ? OnboardingMotion.fadeIn : OnboardingMotion.fadeOut
                content(step)
                    .opacity(isActive ? 1 : 0)
                    .animation(isMotionReduced ? nil : animation, value: isActive)
                    .allowsHitTesting(isActive)
                    .accessibilityHidden(!isActive)
            }
        }
    }

    /*
     MARK: - Actions
     */

    private func buttonTitle(_ step: OnboardingState) -> LocalizedStringKey {
        guard
            step != .permissions
        else { return isReplay ? "Done" : "Choose access" }

        if
            let index = viewModel.steps.firstIndex(of: step),
            viewModel.steps.indices.contains(index + 1),
            viewModel.steps[index + 1] == .swiping
        {
            return "Try swiping"
        }
        return "Continue"
    }

    private func continueOnboarding() {
        guard
            canAdvance
        else { return }

        if
            isReplay,
            viewModel.state == .permissions
        {
            dismiss()
        } else {
            viewModel.updateState()
        }
    }

    private func waitForTransition() async {
        if
            !isMotionReduced,
            stepReady != viewModel.state
        {
            do {
                try await Task.sleep(for: .seconds(OnboardingMotion.durationTransition))
            } catch {
                return
            }
        }
        stepReady = viewModel.state
    }
}

#Preview {
    OnboardingView()
}
