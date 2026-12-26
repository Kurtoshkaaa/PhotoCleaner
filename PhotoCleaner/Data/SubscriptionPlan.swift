import Foundation
import StoreKit

enum SubscriptionConfiguration {

    /*
     MARK: - Properties
     */

    static let isPaywallEnabled = true
    // Temporary access ends the next time the app goes into the background.
    #if DEBUG
    static let canSkipPaywall = true
    #else
    static let canSkipPaywall = false
    #endif
}

enum SubscriptionPlan: String, CaseIterable, Identifiable {

    /*
     MARK: - Properties
     */

    case weekly, monthly, yearly

    var id: String { "com.kurtoshka.photoCleaner.PhotoCleaner.pro.\(rawValue)" }
    var title: String { String(localized: String.LocalizationValue(rawValue.capitalized)) }
    var periodTitle: String {
        switch self {
        case .weekly: String(localized: "week")
        case .monthly: String(localized: "month")
        case .yearly: String(localized: "year")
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
    var savingsSummary: String? = nil

    var id: String { plan.id }
    var price: String { String(localized: "\(product.displayPrice)/\(plan.periodTitle)") }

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
            var savingsSummary: String?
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
                if value > 0 {
                    savings = value
                    let amount = (monthly.price * 12 - product.price).formatted(product.priceFormatStyle)
                    savingsSummary = String(localized: "\(amount) less than 12 monthly payments")
                }
            }
            options.append(Self(plan: plan, product: product, trial: await getTrial(for: product),
                                savings: savings, savingsSummary: savingsSummary))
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
        let duration: DateComponents
        switch offer.period.unit {
        case .day: duration = DateComponents(day: count)
        case .week: duration = DateComponents(weekOfMonth: count)
        case .month: duration = DateComponents(month: count)
        case .year: duration = DateComponents(year: count)
        @unknown default: return nil
        }
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .full
        guard
            let period = formatter.string(from: duration)
        else { return nil }

        return String(localized: "\(period) free")
    }
}
