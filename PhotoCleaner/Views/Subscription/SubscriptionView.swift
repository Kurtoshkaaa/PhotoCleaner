import Photos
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
    @Environment(\.isPrivateReview) private var isPrivateReview
    @AppStorage(CleanupFocus.key) private var focus: CleanupFocus = .space
    var firstPlan: SmartCleanPlan?
    @State private var suggestions: SmartCleanPlan?
    @Environment(\.scenePhase) private var scenePhase
    @State private var message: String?
    @State private var planSelected = SubscriptionPlan.weekly
    @State private var hasAppeared = false

    private var highlightedBenefit: CleanupFocus.Benefit? {
        focus == .space || focus == .videos ? .compress : focus.benefits.first
    }

    private var selected: SubscriptionOption? {
        store.options.first { $0.plan == planSelected } ?? store.options.first
    }

    /*
     MARK: - Body
     */

    var body: some View {
        GeometryReader { geometry in
            let isCompact = geometry.size.height < 720 || sizeText >= .xxLarge
            // At very large text sizes, keep the full page reachable in one scroll.
            let isInline = geometry.size.height < 480 || sizeText >= .accessibility3 ||
                (sizeText.isAccessibilitySize && geometry.size.height < 650)
            VStack(spacing: 0) {
                if !isInline { Header }

                /*
                 */

                ScrollView {
                    VStack(spacing: isCompact ? 12 : 16) {
                        if isInline { Header }
                        introduction(isCompact: isCompact)
                        Plans
                        if isInline {
                            Checkout
                            LegalLinks
                        }
                    }
                    .padding(.vertical, 8)
                }
                .defaultScrollAnchor(.center, for: .alignment)
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)

                if !isInline {
                    Checkout
                    LegalLinks
                }
            }
            .padding(.horizontal, isCompact ? 16 : 22)
            .frame(maxWidth: 540)
            .frame(maxWidth: .infinity)
        }
        .background { PhotoCleanerBackground() }
        .onAppear {
            if !hasAppeared { ProductMetrics.record(.paywallShown) }
            hasAppeared = true
        }
        .task(id: scenePhase) { await loadSuggestions() }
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
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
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
    private func introduction(isCompact: Bool) -> some View {
        VStack(spacing: 12) {
            let layout = sizeText.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 9))
                : AnyLayout(HStackLayout(spacing: 9))
            layout {
                Text("PhotoCleaner")
                    .font(.system(isCompact ? .title2 : .title, design: .rounded, weight: .heavy))
                Text("PRO")
                    .foregroundStyle(.white)
                    .font(.system(.headline, design: .rounded, weight: .heavy))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .background(.linearGradient(colors: [theme.color, PhotoCleanerStyle.pink], startPoint: .leading, endPoint: .trailing), in: .capsule)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            if let suggestions {
                preview(suggestions)
            } else {
                SubscriptionDemo(focus: focus, height: isCompact ? 78 : 100)
                    .id(focus)
            }

            if !isCompact {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(focus.benefits.filter { $0 != highlightedBenefit }, id: \.rawValue) { benefit in
                        Label(LocalizedStringKey(benefit.rawValue), systemImage: benefit.symbol)
                    }
                }
                .labelStyle(SubscriptionBenefitStyle())
                .font(.subheadline.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private func preview(_ plan: SmartCleanPlan) -> some View {
        HStack(spacing: 16) {
            if !sizeText.isAccessibilitySize {
                Image(systemName: "photo.stack.fill")
                    .font(.title.bold())
                    .foregroundStyle(.white)
                    .frame(width: 58, height: 58)
                    .background(theme.color.gradient, in: .rect(cornerRadius: 18))
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("From your recent photos and videos")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.light)
                Text(plan.volume.bytes > 0 ? "\(plan.volume.title) to review" : "^[\(plan.count) item](inflect: true) to review")
                    .font(.system(.title2, design: .rounded, weight: .heavy))
                if let suggestion = focus.getSuggestions(for: plan).first {
                    Label("\(suggestion.kind.title) · \(suggestion.items.count)", systemImage: suggestion.kind.symbol)
                        .font(.subheadline.weight(.medium))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .photoGlass(in: .rect(cornerRadius: 26), tint: theme.color.opacity(0.1))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("subscription-recent")
    }

    @ViewBuilder
    private var Plans: some View {
        if store.options.isEmpty {
            if store.isLoading {
                ProgressView("Loading plans…").padding(.vertical, 36)
            } else {
                VStack(spacing: 12) {
                    Label("Plans unavailable", systemImage: "exclamationmark.circle")
                        .font(.headline)
                    Text("We couldn’t load prices from the App Store. Please try again in a moment.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Try again", systemImage: "arrow.clockwise", action: store.retryOptions)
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
                                badge: option.trial ?? option.savings.map { String(localized: "Save \($0)%") },
                                isSelected: isSelected,
                                detail: option.savingsSummary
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
        if let selected {
            VStack(spacing: 8) {
                if store.hasPendingPurchase {
                    Label("Awaiting purchase approval", systemImage: "clock")
                        .font(.headline)
                } else {
                    if let trial = selected.trial {
                        SubscriptionTimeline(trial: trial, price: selected.price)
                    } else {
                        Text(selected.price)
                            .font(.subheadline.weight(.semibold))
                    }
                    Button {
                        Task { await store.purchase(selected, using: purchase) }
                    } label: {
                        if store.isProcessing {
                            ProgressView().tint(.white)
                        } else {
                            HStack {
                                Text(selected.trial == nil ? "Subscribe" : "Start free trial")
                                    .fixedSize(horizontal: false, vertical: true)
                                if !sizeText.isAccessibilitySize {
                                    Image(systemName: "arrow.right").accessibilityHidden(true)
                                }
                            }
                        }
                    }
                    .buttonStyle(PhotoActionStyle())
                    .disabled(store.isProcessing)
                    .accessibilityIdentifier("subscription-purchase")

                    Text("Auto-renews until canceled.")
                        .font(.footnote)
                        .foregroundStyle(PhotoCleanerStyle.secondaryText)
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 10)
        }
    }

    @ViewBuilder
    private var LegalLinks: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 24) { Links }
                .fixedSize(horizontal: true, vertical: false)
            HStack(spacing: 18) {
                Link("Terms", destination: ReleaseConfiguration.terms)
                    .accessibilityLabel("Terms of Use")
                Link("Privacy", destination: ReleaseConfiguration.privacy)
                    .accessibilityLabel("Privacy Policy")
            }
            .padding(.vertical, 12)
            .fixedSize(horizontal: true, vertical: false)
            VStack(spacing: 0) { Links }
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(theme.light)
        .multilineTextAlignment(.center)
    }

    @ViewBuilder
    private var Links: some View {
        Link("Terms of Use", destination: ReleaseConfiguration.terms)
            .padding(.vertical, 12)
        Link("Privacy Policy", destination: ReleaseConfiguration.privacy)
            .padding(.vertical, 12)
    }

    /*
     MARK: - Actions
     */

    private func loadSuggestions() async {
        if scenePhase == .inactive { return }
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard
            !isPrivateReview,
            scenePhase == .active,
            status == .authorized || status == .limited
        else {
            suggestions = nil
            return
        }

        guard
            suggestions == nil
        else { return }

        if let firstPlan {
            suggestions = firstPlan.count > 0 ? firstPlan : nil
            return
        }

        guard
            let plan = await FirstReviewSample.loadRecentPlan(),
            !Task.isCancelled,
            plan.count > 0,
            PHPhotoLibrary.authorizationStatus(for: .readWrite) == status
        else { return }

        withAnimation(isMotionReduced ? nil : .easeOut(duration: 0.3)) {
            suggestions = plan
        }
    }
}

private struct SubscriptionBenefitStyle: LabelStyle {

    /*
     MARK: - Properties
     */

    @Environment(\.cleanerTheme) private var theme
    @ScaledMetric(relativeTo: .subheadline) private var iconWidth: CGFloat = 23

    /*
     MARK: - Body
     */

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            configuration.icon.frame(width: iconWidth).foregroundStyle(theme.light)
            configuration.title
        }
    }
}
