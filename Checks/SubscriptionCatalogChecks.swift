import StoreKit

// Run with SubscriptionCatalog.swift outside the application target.
@main
struct SubscriptionCatalogChecks {

    /*
     MARK: - Checks
     */

    @MainActor
    static func main() async {
        do {
            try await checkCatalog()
        } catch {
            print(error)
            exit(1)
        }
    }

    @MainActor
    private static func checkCatalog() async throws {
        var attempts = 0
        let plans = try await SubscriptionCatalog.load { () -> [String] in
            attempts += 1
            switch attempts {
            case 1: return []
            case 2: throw StoreKitError.networkError(URLError(.timedOut))
            default: return ["weekly", "monthly", "yearly"]
            }
        }
        try expect(plans.count == 3 && attempts == 3, "Recover after an empty response and a network error")

        attempts = 0
        let partial = try await SubscriptionCatalog.load {
            attempts += 1
            return ["weekly"]
        }
        try expect(partial == ["weekly"] && attempts == 1, "Use available products immediately")

        attempts = 0
        let empty = try await SubscriptionCatalog.load { () -> [String] in
            attempts += 1
            return []
        }
        try expect(empty.isEmpty && attempts == 3, "Stop after three empty responses")

        attempts = 0
        do {
            _ = try await SubscriptionCatalog.load { () -> [String] in
                attempts += 1
                throw StoreKitError.notAvailableInStorefront
            }
            throw Failure(message: "Expected a storefront error")
        } catch StoreKitError.notAvailableInStorefront {
            try expect(attempts == 1, "Do not retry a storefront restriction")
        }

        attempts = 0
        let request = Task {
            try await SubscriptionCatalog.load { () -> [String] in
                attempts += 1
                withUnsafeCurrentTask { $0?.cancel() }
                return []
            }
        }
        do {
            _ = try await request.value
            throw Failure(message: "Expected cancellation")
        } catch is CancellationError {
            try expect(attempts == 1, "Cancel before the next request")
        }
        print("5 subscription catalog checks passed")
    }

    /*
     MARK: - Helpers
     */

    private struct Failure: Error {
        let message: String
    }

    private static func expect(_ condition: Bool, _ message: String) throws {
        guard
            condition
        else { throw Failure(message: message) }
    }
}
