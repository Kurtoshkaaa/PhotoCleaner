import StoreKit
import SwiftUI

struct SubscriptionView: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var store: SubscriptionStore
    @Environment(\.purchase) private var purchase
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @Environment(\.dynamicTypeSize) private var sizeText
    @Environment(\.scenePhase) private var scenePhase
    @State private var message: String?
    @State private var planSelected = SubscriptionPlan.weekly
    @State private var hasAppeared = false
    @State private var needsReload = false

    private var selected: SubscriptionOption? {
        store.options.first { $0.plan == planSelected } ?? store.options.first
    }

    /*
     MARK: - Body
     */

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                Header

                /*
                 */

                ScrollView {
                    VStack(spacing: 20) {
                        introduction(height: geometry.size.height)
                        Plans
                        Checkout
                    }
                    .padding(.vertical, 8)
                }
                .defaultScrollAnchor(.center, for: .alignment)
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
            }
            .padding(.horizontal, 22)
        }
        .background { PhotoCleanerBackground() }
        .onAppear { hasAppeared = true }
        .task { await store.loadOptions() }
        .onChange(of: scenePhase) {
            if scenePhase == .background {
                needsReload = true
            } else if
                scenePhase == .active,
                needsReload
            {
                needsReload = false
                Task { await store.loadOptions() }
            }
        }
        .onReceive(store.messages) { message = $0 }
        .alert("PhotoCleaner Pro", isPresented: Binding(
            get: { message != nil },
            set: { if !$0 { message = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message ?? "")
        }
    }

    @ViewBuilder
    private var Header: some View {
        HStack {
            Button("Restore Purchases") {
                Task { await store.restore() }
            }
            .font(.subheadline.bold())
            .foregroundStyle(theme.light)
            .padding(.vertical, 12)
            .accessibilityIdentifier("subscription-restore")

            Spacer()

            if SubscriptionConfiguration.canSkipPaywall {
                Button("Close", systemImage: "xmark", action: store.skip)
                    .labelStyle(.iconOnly)
                    .photoControlStyle()
                    .controlSize(.large)
                    .buttonBorderShape(.circle)
                    .accessibilityIdentifier("subscription-close")
                    .accessibilityHint("Continue until the app goes into the background.")
            }
        }
        .disabled(store.isProcessing)
        .padding(.top, 4)
    }

    @ViewBuilder
    private func introduction(height: CGFloat) -> some View {
        VStack(spacing: 12) {
            Image(.splashLogo)
                .resizable()
                .scaledToFit()
                .frame(height: sizeText.isAccessibilitySize ? 100 : min(192, max(96, height * 0.21)))
                .background {
                    EllipticalGradient(colors: [theme.color.opacity(0.48), .clear], endRadiusFraction: 0.5)
                        .scaleEffect(1.85)
                }
                .scaleEffect(isMotionReduced || hasAppeared ? 1 : 0.90)
                .animation(.spring(duration: 0.48), value: hasAppeared)
                .accessibilityHidden(true)

            HStack(spacing: 9) {
                Text("PhotoCleaner")
                    .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                Text("PRO")
                    .font(.system(.headline, design: .rounded, weight: .heavy))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .background(.linearGradient(colors: [theme.color, PhotoCleanerStyle.pink], startPoint: .leading, endPoint: .trailing), in: .capsule)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            VStack(alignment: .leading, spacing: 8) {
                Label("Find duplicates and similar shots", systemImage: "square.on.square")
                Label("Sort photos with unlimited swipes", systemImage: "rectangle.stack.fill")
                Label("Review every item before deleting", systemImage: "checkmark.shield.fill")
            }
            .labelStyle(SubscriptionBenefitStyle())
            .font(.subheadline.weight(.medium))
        }
    }

    @ViewBuilder
    private var Plans: some View {
        if store.options.isEmpty {
            if store.isLoading {
                ProgressView("Loading plans…").padding(.vertical, 36)
            } else {
                VStack(spacing: 12) {
                    Label("Plans unavailable", systemImage: "wifi.exclamationmark")
                        .font(.headline)
                    Text("We couldn’t load prices from the App Store. Check your connection and try again.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Try again", systemImage: "arrow.clockwise") {
                        Task { await store.loadOptions() }
                    }
                    .photoControlStyle()
                    .disabled(store.isProcessing)
                }
                .padding(20)
                .photoGlass(in: .rect(cornerRadius: 22))
            }
        } else {
            GlassEffectContainer(spacing: 6) {
                VStack(spacing: 10) {
                    ForEach(store.options) { option in
                        let isSelected = option.id == selected?.id
                        Button {
                            planSelected = option.plan
                        } label: {
                            SubscriptionRow(
                                title: option.plan.title,
                                price: option.price,
                                badge: option.trial ?? option.savings.map { "Save \($0)%" },
                                isSelected: isSelected
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("subscription-\(option.plan.rawValue)")
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
            }
            .disabled(store.isProcessing || store.hasPendingPurchase)
            .sensoryFeedback(.selection, trigger: planSelected)
        }
    }

    @ViewBuilder
    private var Checkout: some View {
        VStack(spacing: 10) {
            if let selected {
                if store.hasPendingPurchase {
                    Label("Awaiting purchase approval", systemImage: "clock")
                        .font(.headline)
                } else {
                    Button {
                        Task { await store.purchase(selected, using: purchase) }
                    } label: {
                        if store.isProcessing || store.isLoading {
                            ProgressView().tint(.white)
                        } else {
                            HStack {
                                Text(selected.trial == nil ? "Subscribe" : "Start free trial")
                                Image(systemName: "arrow.right")
                            }
                        }
                    }
                    .buttonStyle(PhotoActionStyle())
                    .disabled(store.isProcessing || store.isLoading)
                    .accessibilityIdentifier("subscription-purchase")

                    Text(getBillingText(selected))
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white.opacity(0.8))
                }
            }

            HStack(spacing: 24) {
                Link("Terms of Use", destination: URL(string: "https://google.com")!)
                Link("Privacy Policy", destination: URL(string: "https://google.com")!)
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(theme.light)
            .padding(.vertical, 9)
        }
    }

    /*
     MARK: - Helpers
     */

    private func getBillingText(_ option: SubscriptionOption) -> String {
        let billing = option.trial.map { "\($0), then \(option.price)." } ?? "\(option.price)."
        let savings = option.savings.map { " Save \($0)% vs. monthly." } ?? ""
        return "\(billing)\(savings)\nAuto-renews until canceled."
    }
}

private struct SubscriptionBenefitStyle: LabelStyle {

    /*
     MARK: - Properties
     */

    @Environment(\.cleanerTheme) private var theme

    /*
     MARK: - Body
     */

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            configuration.icon.frame(width: 23).foregroundStyle(theme.light)
            configuration.title
        }
    }
}
