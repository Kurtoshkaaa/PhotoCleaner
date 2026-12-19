import Foundation

@main
struct ProductMetricsChecks {

    /*
     MARK: - Checks
     */

    @MainActor
    static func main() {
        let suite = "PhotoCleanerChecks-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        for _ in 0..<2 {
            ProductMetrics.record(.onboardingStarted, defaults: defaults)
            ProductMetrics.record(.paywallShown, defaults: defaults)
        }
        ProductMetrics.record(.purchaseCancelled, defaults: defaults)
        let totals = ProductMetrics.counts(defaults: defaults)
        precondition(totals["onboardingStarted"] == 1)
        precondition(totals["paywallShown"] == 2)
        precondition(totals["purchaseCancelled"] == 1)
        precondition(totals["purchaseVerified"] == nil)

        defaults.set(false, forKey: ProductMetrics.keyEnabled)
        ProductMetrics.clear(defaults: defaults)
        ProductMetrics.record(.paywallShown, defaults: defaults)
        precondition(ProductMetrics.counts(defaults: defaults).isEmpty)

        defaults.set(true, forKey: ProductMetrics.keyEnabled)
        ProductMetrics.record(.purchaseVerified, defaults: defaults)
        precondition(ProductMetrics.counts(defaults: defaults) == ["purchaseVerified": 1])
        print("Local metrics, opt-out and reset checks passed")
    }
}
