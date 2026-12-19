import OSLog
import StoreKit

@MainActor
enum SubscriptionCatalog {

    /*
     MARK: - Properties
     */

    private static let logger = Logger(subsystem: "PhotoCleaner", category: "SubscriptionCatalog")

    /*
     MARK: - Actions
     */

    static func load<Item>(requestAction: () async throws -> [Item]) async throws -> [Item] {
        // An empty response can be temporary. Keep partial catalogs usable immediately.
        for delay in [Duration.milliseconds(400), .seconds(1)] {
            try Task.checkCancellation()
            do {
                let items = try await requestAction()
                if !items.isEmpty { return items }
                logger.notice("StoreKit returned an empty catalog. Retrying.")
            } catch StoreKitError.networkError, StoreKitError.systemError, StoreKitError.unknown, is URLError {
                logger.notice("StoreKit product request failed. Retrying.")
            }
            try await Task.sleep(for: delay)
        }

        try Task.checkCancellation()
        let items = try await requestAction()
        if items.isEmpty {
            logger.error("StoreKit returned no products after three requests.")
        }
        return items
    }
}
