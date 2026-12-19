import Combine
import StoreKit
import SwiftUI

@MainActor
final class SubscriptionStore: ObservableObject {

    /*
     MARK: - Properties
     */

    enum Access: Equatable {
        case checking, locked, temporary, subscribed, disabled

        var canOpen: Bool {
            self == .subscribed || self == .temporary || self == .disabled
        }
    }

    @Published private(set) var access: Access = SubscriptionConfiguration.isPaywallEnabled ? .checking : .disabled
    @Published private(set) var planActive: SubscriptionPlan?
    @Published private var optionsLoaded: [SubscriptionOption]?
    @Published private(set) var isProcessing = false
    @Published private(set) var hasPendingPurchase = false
    @Published private(set) var renewalSummary: String?
    let messages = PassthroughSubject<String, Never>()

    // nil means the catalog is still being prepared. Only a completed request can show an error.
    var options: [SubscriptionOption] { optionsLoaded ?? [] }
    var isLoading: Bool { optionsLoaded == nil }

    private var taskOptions: Task<Void, Never>?
    private var revision = 0
    private var taskExpiration: Task<Void, Never>?
    private var isInBackground = false

    /*
     MARK: - Actions
     */

    func enterBackground() {
        guard
            SubscriptionConfiguration.isPaywallEnabled
        else { return }

        isInBackground = true
        resetOptions()
        revision += 1
        taskExpiration?.cancel()
        if access.canOpen { access = .checking }
    }

    func activate() async {
        // A declined Ask to Buy request may never produce a transaction.
        if isInBackground { hasPendingPurchase = false }
        isInBackground = false
        // A failed prefetch during onboarding must not become the first paywall result.
        if
            access == .checking,
            optionsLoaded?.isEmpty == true
        {
            resetOptions()
        }
        if planActive == nil { prepareOptions() }
        await checkAccess()
    }

    func skip() {
        guard
            SubscriptionConfiguration.canSkipPaywall,
            !isProcessing,
            !isInBackground,
            access == .locked
        else { return }

        access = .temporary
        resetOptions()
    }

    func showPlans() {
        if access == .temporary {
            access = .locked
            prepareOptions()
        }
    }

    func prepareOptions() {
        guard
            SubscriptionConfiguration.isPaywallEnabled,
            !isInBackground,
            access == .checking || access == .locked,
            optionsLoaded == nil,
            taskOptions == nil
        else { return }

        taskOptions = Task { [weak self] in
            let loaded = try? await SubscriptionOption.load()
            guard
                let self,
                !Task.isCancelled
            else { return }

            self.optionsLoaded = loaded ?? []
            self.taskOptions = nil
        }
    }

    func retryOptions() {
        guard
            !isLoading,
            options.isEmpty,
            !isProcessing
        else { return }

        resetOptions()
        prepareOptions()
    }

    private func resetOptions() {
        taskOptions?.cancel()
        taskOptions = nil
        optionsLoaded = nil
    }

    func purchase(_ option: SubscriptionOption, using purchaseAction: PurchaseAction) async {
        guard
            access == .locked,
            !isLoading,
            !isProcessing,
            !hasPendingPurchase,
            options.contains(where: { $0.id == option.id })
        else { return }

        guard
            AppStore.canMakePayments
        else {
            messages.send(String(localized: "Purchases are disabled on this device. Check your Screen Time settings."))
            return
        }

        isProcessing = true
        defer { isProcessing = false }
        do {
            guard
                await SubscriptionOption.getTrial(for: option.product) == option.trial
            else {
                resetOptions()
                prepareOptions()
                messages.send(String(localized: "Your trial eligibility changed. Please check the updated price before continuing."))
                return
            }

            guard
                !isInBackground,
                access == .locked
            else { return }

            ProductMetrics.record(.purchaseStarted)
            switch try await purchaseAction(option.product) {
            case .success(let result):
                await process(result)
                if
                    case .verified(let transaction) = result,
                    transaction.productID == option.id,
                    transaction.revocationDate == nil
                {
                    ProductMetrics.record(.purchaseVerified)
                }
            case .pending:
                ProductMetrics.record(.purchasePending)
                hasPendingPurchase = true
                messages.send(String(localized: "Your purchase is awaiting approval. Access will unlock automatically once Apple confirms it."))
            case .userCancelled:
                ProductMetrics.record(.purchaseCancelled)
            @unknown default:
                messages.send(String(localized: "Couldn’t confirm your purchase. Try Restore Purchases."))
            }
        } catch StoreKitError.userCancelled {
            ProductMetrics.record(.purchaseCancelled)
            return
        } catch {
            messages.send(error.localizedDescription)
        }
    }

    func restore() async {
        guard
            !isProcessing
        else { return }

        isProcessing = true
        defer { isProcessing = false }
        do {
            try await AppStore.sync()
            await checkAccess()
            if access == .locked {
                messages.send(String(localized: "No active PhotoCleaner subscription was found for this Apple Account."))
            }
        } catch StoreKitError.userCancelled {
            return
        } catch {
            messages.send(error.localizedDescription)
        }
    }

    /*
     MARK: - StoreKit
     */

    func observeTransactions() async {
        for await result in StoreKit.Transaction.updates {
            if Task.isCancelled { return }
            await process(result)
        }
    }

    func observeStatus() async {
        for await status in Product.SubscriptionInfo.Status.updates {
            if Task.isCancelled { return }
            if
                case .verified(let transaction) = status.transaction,
                SubscriptionPlan.getPlan(for: transaction.productID) != nil
            {
                await checkAccess()
            }
        }
    }

    func checkAccess() async {
        guard
            SubscriptionConfiguration.isPaywallEnabled,
            !isInBackground
        else { return }

        revision += 1
        let request = revision
        // StoreKit includes auto-renewable subscriptions in their billing grace period.
        for await result in StoreKit.Transaction.currentEntitlements {
            guard
                case .verified(let transaction) = result,
                transaction.productType == .autoRenewable,
                transaction.revocationDate == nil,
                !transaction.isUpgraded,
                let plan = SubscriptionPlan.getPlan(for: transaction.productID)
            else { continue }

            guard
                request == revision,
                !Task.isCancelled
            else { return }

            if planActive != plan { renewalSummary = nil }
            planActive = plan
            hasPendingPurchase = false
            access = .subscribed
            resetOptions()
            scheduleCheck(at: transaction.expirationDate)
            Task { [weak self] in
                let summary = await Self.getRenewalSummary(for: transaction)
                guard
                    let self,
                    request == self.revision
                else { return }

                self.renewalSummary = summary
            }
            return
        }

        guard
            request == revision,
            !Task.isCancelled
        else { return }

        taskExpiration?.cancel()
        planActive = nil
        renewalSummary = nil
        if access != .temporary {
            access = .locked
            prepareOptions()
        }
    }

    private func process(_ result: VerificationResult<StoreKit.Transaction>) async {
        guard
            case .verified(let transaction) = result
        else {
            messages.send(String(localized: "Apple couldn’t verify the transaction. Try Restore Purchases."))
            return
        }

        guard
            SubscriptionPlan.getPlan(for: transaction.productID) != nil,
            transaction.productType == .autoRenewable
        else { return }

        hasPendingPurchase = false
        await checkAccess()
        await transaction.finish()
    }

    private static func getRenewalSummary(for transaction: StoreKit.Transaction) async -> String? {
        guard
            let status = await transaction.subscriptionStatus,
            case .verified(let latest) = status.transaction,
            latest.id == transaction.id,
            case .verified(let renewal) = status.renewalInfo
        else { return nil }

        if status.state == .inGracePeriod {
            return String(localized: "Your payment needs attention. Manage your subscription to keep access.")
        }

        guard
            let date = transaction.expirationDate?.formatted(date: .abbreviated, time: .omitted)
        else { return nil }

        let prefix = transaction.offer?.paymentMode == .freeTrial ? String(localized: "Free trial · ") : ""
        return prefix + (renewal.willAutoRenew ? String(localized: "Renews on \(date)") : String(localized: "Access until \(date)"))
    }

    private func scheduleCheck(at expiration: Date?) {
        taskExpiration?.cancel()
        guard
            let expiration
        else { return }

        let delay = expiration.timeIntervalSinceNow
        taskExpiration = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay > 0 ? delay + 1 : 60))
            guard
                !Task.isCancelled
            else { return }

            await self?.checkAccess()
        }
    }
}
