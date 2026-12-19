import StoreKit

enum SubscriptionConfiguration {

    /*
     MARK: - Properties
     */

    static let isPaywallEnabled = true
    // Temporary access ends the next time the app goes into the background.
    static let canSkipPaywall = true
}

enum SubscriptionPlan: String, CaseIterable, Identifiable {

    /*
     MARK: - Properties
     */

    case weekly, monthly, yearly

    var id: String { "com.kurtoshka.photoCleaner.PhotoCleaner.pro.\(rawValue)" }
    var title: String { rawValue.capitalized }
    var periodTitle: String {
        switch self {
        case .weekly: "week"
        case .monthly: "month"
        case .yearly: "year"
        }
    }

    private var periodUnit: Product.SubscriptionPeriod.Unit {
        switch self {
        case .weekly: .week
        case .monthly: .month
        case .yearly: .year
        }
    }

    /*
     MARK: - Helpers
     */

    func matches(_ product: Product) -> Bool {
        guard
            product.id == id,
            product.type == .autoRenewable,
            let period = product.subscription?.subscriptionPeriod,
            period.value == 1,
            period.unit == periodUnit
        else { return false }

        return true
    }

    static func getPlan(for identifier: String) -> Self? {
        allCases.first { $0.id == identifier }
    }
}

struct SubscriptionOption: Identifiable {

    /*
     MARK: - Properties
     */

    let plan: SubscriptionPlan
    let product: Product
    let trial: String?
    let savings: Int?

    var id: String { plan.id }
    var price: String { "\(product.displayPrice)/\(plan.periodTitle)" }

    /*
     MARK: - Helpers
     */

    static func load() async throws -> [Self] {
        let identifiers = SubscriptionPlan.allCases.map(\.id)
        let products = try await SubscriptionCatalog.load {
            try await Product.products(for: identifiers)
        }
        let monthly = products.first(where: SubscriptionPlan.monthly.matches)
        var options: [Self] = []
        for plan in SubscriptionPlan.allCases {
            guard
                let product = products.first(where: plan.matches)
            else { continue }

            var savings: Int?
            if
                plan == .yearly,
                let monthly,
                monthly.price > 0,
                monthly.priceFormatStyle.currencyCode == product.priceFormatStyle.currencyCode,
                monthly.subscription?.subscriptionGroupID == product.subscription?.subscriptionGroupID
            {
                var percent = 100 * (1 - product.price / (monthly.price * 12))
                var rounded = Decimal.zero
                NSDecimalRound(&rounded, &percent, 0, .down)
                let value = NSDecimalNumber(decimal: rounded).intValue
                if value > 0 { savings = value }
            }
            options.append(Self(plan: plan, product: product, trial: await getTrial(for: product), savings: savings))
        }
        return options
    }

    static func getTrial(for product: Product) async -> String? {
        guard
            let subscription = product.subscription,
            let offer = subscription.introductoryOffer,
            offer.paymentMode == .freeTrial,
            await subscription.isEligibleForIntroOffer
        else { return nil }

        let count = offer.period.value * offer.periodCount
        let unit: String
        switch offer.period.unit {
        case .day: unit = "day"
        case .week: unit = "week"
        case .month: unit = "month"
        case .year: unit = "year"
        @unknown default: return nil
        }
        return "\(count) \(unit)\(count == 1 ? "" : "s") free"
    }
}
