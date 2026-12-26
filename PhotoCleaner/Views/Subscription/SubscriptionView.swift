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
    @AppStorage(CleanupFocus.key) private var focus: CleanupFocus = .space
    var firstPlan: SmartCleanPlan?
    @State private var suggestions: SmartCleanPlan?
    @Environment(\.scenePhase) private var scenePhase
    @State private var message: String?
    @State private var planSelected = SubscriptionPlan.weekly
    @State private var hasAppeared = false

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
        .onAppear {
            if !hasAppeared { ProductMetrics.record(.paywallShown) }
            hasAppeared = true
        }
        .task(id: scenePhase) {
            suggestions = nil
            let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
            guard
                scenePhase == .active,
                status == .authorized || status == .limited
            else { return }

            if let firstPlan {
                suggestions = firstPlan.count > 0 ? firstPlan : nil
                return
            }
            let snapshot = await MediaLibrarySnapshot.fetch(includeAlbums: false)
            let session = await SwipeSessionStore().load()
            let plan = await SmartCleanPlan.prepare(
                catalog: snapshot.catalog, keeping: (session?.idsKept ?? []).union((session?.later ?? [:]).keys),
                marked: session?.idsMarked ?? [],
                protectFavorites: UserDefaults.standard.object(forKey: "protectFavorites") as? Bool ?? true
            )
            guard
                !Task.isCancelled,
                plan.count > 0,
                PHPhotoLibrary.authorizationStatus(for: .readWrite) == status
            else { return }

            withAnimation(isMotionReduced ? nil : .easeOut(duration: 0.3)) { suggestions = plan }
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

            let layout = sizeText.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 9))
                : AnyLayout(HStackLayout(spacing: 9))
            layout {
                Text("PhotoCleaner")
                    .font(.system(.largeTitle, design: .rounded, weight: .heavy))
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

            VStack(alignment: .leading, spacing: 8) {
                if let suggestions {
                    Label(suggestions.volume.bytes > 0 ? "\(suggestions.volume.title) to review" : "^[\(suggestions.count) item](inflect: true) to review",
                          systemImage: "sparkles")
                        .font(.headline.bold())
                    if let benefit = focus.benefits.first {
                        Label(LocalizedStringKey(benefit.rawValue), systemImage: benefit.symbol)
                    }
                    ForEach(suggestions.suggestions.prefix(1)) { suggestion in
                        Label("\(suggestion.kind.title) · \(suggestion.items.count)", systemImage: suggestion.kind.symbol)
                    }
                } else {
                    ForEach(focus.benefits, id: \.rawValue) { benefit in
                        Label(LocalizedStringKey(benefit.rawValue), systemImage: benefit.symbol)
                    }
                }
            }
            .labelStyle(SubscriptionBenefitStyle())
            .font(.subheadline.weight(.medium))
            .fixedSize(horizontal: false, vertical: true)
        }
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
                        if store.isProcessing {
                            ProgressView().tint(.white)
                        } else {
                            HStack {
                                Text(selected.trial == nil ? "Subscribe" : "Start free trial")
                                Image(systemName: "arrow.right")
                            }
                        }
                    }
                    .buttonStyle(PhotoActionStyle())
                    .disabled(store.isProcessing)
                    .accessibilityIdentifier("subscription-purchase")

                    Text(getBillingText(selected))
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(PhotoCleanerStyle.secondaryText)
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 24) { LegalLinks }
                    .fixedSize(horizontal: true, vertical: false)
                VStack(spacing: 12) { LegalLinks }
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(theme.light)
            .multilineTextAlignment(.center)
            .padding(.vertical, 9)
        }
    }

    @ViewBuilder
    private var LegalLinks: some View {
        Link("Terms of Use", destination: ReleaseConfiguration.terms)
        Link("Privacy Policy", destination: ReleaseConfiguration.privacy)
    }

    /*
     MARK: - Helpers
     */

    private func getBillingText(_ option: SubscriptionOption) -> String {
        let billing = option.trial.map { String(localized: "\($0), then \(option.price).") } ?? "\(option.price)."
        let savings = option.savings.map { String(localized: " Save \($0)% vs. monthly.") } ?? ""
        return String(localized: "\(billing)\(savings)\nAuto-renews until canceled.")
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
