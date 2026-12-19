import SwiftUI

struct OnboardingView: View {

    /*
     MARK: - Properties
     */

    @StateObject private var viewModel = OnboardingViewModel()
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @State private var stepReady: OnboardingState = .welcome

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(spacing: 20) {
            ProgressIndicator

            /*
             */

            ScrollView {
                VStack(spacing: 18) {
                    Artwork

                    layers(alignment: .top) { step in
                        Text(step.title)
                            .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                            .accessibilityAddTraits(.isHeader)
                    }

                    layers(alignment: .top) { step in
                        Text(step.description)
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .lineSpacing(3)
                    }
                    .padding(.horizontal, 8)
                }
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
            }
            .defaultScrollAnchor(.center, for: .alignment)
            .scrollBounceBehavior(.basedOnSize)

            /*
             */

            Button(action: continueOnboarding) {
                layers { step in
                    HStack {
                        Text(step.buttonTitle)
                        Image(systemName: "arrow.right")
                            .accessibilityHidden(true)
                    }
                }
            }
            .accessibilityLabel(viewModel.state.buttonTitle)
            .buttonStyle(PhotoActionStyle())
            .allowsHitTesting(stepReady == viewModel.state && !viewModel.isRequestingAccess)
            .padding(.bottom, 16)
        }
        .padding(.horizontal, 24)
        .background { PhotoCleanerBackground() }
        .task(id: viewModel.state) {
            await waitForTransition()
        }
    }

    @ViewBuilder
    private var ProgressIndicator: some View {
        HStack(spacing: 7) {
            ForEach(OnboardingState.allCases, id: \.self) { step in
                Capsule()
                    .fill(step == viewModel.state ? PhotoCleanerStyle.lavender : .white.opacity(0.22))
                    .frame(width: step == viewModel.state ? 26 : 8, height: 8)
            }
        }
        .animation(isMotionReduced ? nil : OnboardingMotion.progress, value: viewModel.state)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(viewModel.state.rawValue) of \(OnboardingState.allCases.count)")
        .padding(.top, 18)
    }

    @ViewBuilder
    private var Artwork: some View {
        Color.clear
            .aspectRatio(1.1, contentMode: .fit)
            .frame(maxWidth: 360)
            .overlay {
                layers { step in
                    let hasAppeared = step.rawValue <= viewModel.state.rawValue
                    Image(step.imageName)
                        .resizable()
                        .scaledToFit()
                        .scaleEffect(isMotionReduced || hasAppeared ? 1 : 0.95)
                        .animation(isMotionReduced ? nil : OnboardingMotion.scaleIn, value: hasAppeared)
                }
            }
            .padding(.bottom, 18)
            .accessibilityHidden(true)
    }

    /*
     MARK: - Helpers
     */

    // Each stack measures all three steps so only opacity changes during a transition.
    @ViewBuilder
    private func layers<Content: View>(
        alignment: Alignment = .center,
        @ViewBuilder content: @escaping (OnboardingState) -> Content
    ) -> some View {
        ZStack(alignment: alignment) {
            ForEach(OnboardingState.allCases, id: \.self) { step in
                let isActive = step == viewModel.state
                let animation = isActive ? OnboardingMotion.fadeIn : OnboardingMotion.fadeOut
                content(step)
                    .opacity(isActive ? 1 : 0)
                    .animation(isMotionReduced ? nil : animation, value: isActive)
                    .accessibilityHidden(!isActive)
            }
        }
    }

    /*
     MARK: - Actions
     */

    private func continueOnboarding() {
        guard
            stepReady == viewModel.state,
            !viewModel.isRequestingAccess
        else { return }

        viewModel.updateState()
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
