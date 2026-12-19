import StoreKitTest
import XCTest

@MainActor
final class SubscriptionUITests: XCTestCase {

    /*
     MARK: - Properties
     */

    private static var hasInstalledApplication = false
    private var session: SKTestSession!
    private var app: XCUIApplication!

    /*
     MARK: - Setup
     */

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]

        // On a clean simulator XCTest installs the app on launch. StoreKit needs
        // its registered bundle before it can attach the local configuration.
        if !Self.hasInstalledApplication {
            app.launch()
            app.terminate()
            Self.hasInstalledApplication = true
        }

        let fixture = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "PhotoCleaner", withExtension: "storekit"))
        session = try SKTestSession(contentsOf: fixture)
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        let application = try XCTUnwrap(app)
        let isolated = try XCTUnwrap(session)
        addTeardownBlock {
            application.terminate()
            isolated.clearTransactions()
            isolated.resetToDefaultState()
        }
        application.launch()
        completeOnboardingIfNeeded()
    }

    /*
     MARK: - Tests
     */

    func testPlansSkipAndReturn() throws {
        let purchase = app.buttons["subscription-purchase"]
        XCTAssertEqual(purchase.label, "Start free trial")
        XCTAssertTrue(app.buttons["subscription-weekly"].isSelected)
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        attachScreen("Weekly trial")
        app.buttons["subscription-monthly"].tap()
        XCTAssertEqual(purchase.label, "Subscribe")
        app.buttons["subscription-yearly"].tap()
        XCTAssertTrue(app.buttons["subscription-yearly"].isSelected)
        attachScreen("Annual subscription")
        app.buttons["subscription-close"].tap()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 8))
        background()
        app.activate()
        XCTAssertTrue(purchase.waitForExistence(timeout: 8))
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        app.buttons["subscription-close"].tap()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 8))
        app.terminate()
        app.launch()
        XCTAssertTrue(purchase.waitForExistence(timeout: 10))
    }

    func testTemporaryAccessOpensEveryTabWithoutPurchase() throws {
        let close = app.buttons["subscription-close"]
        close.tap()
        let tabs = app.tabBars.firstMatch
        XCTAssertTrue(tabs.waitForExistence(timeout: 8))

        for title in ["Library", "Swipe", "Review", "Home"] {
            let tab = tabs.buttons[title].firstMatch
            XCTAssertTrue(tab.waitForExistence(timeout: 5), "Missing tab \(title)")
            tab.tap()
            XCTAssertTrue(tab.wait(for: \.isSelected, toEqual: true, timeout: 5))
            XCTAssertFalse(close.exists)
        }
        XCTAssertTrue(session.allTransactions().isEmpty)
    }

    func testReplayTourKeepsTemporaryAccess() throws {
        app.buttons["subscription-close"].tap()
        let settings = app.buttons["Settings"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 8))
        settings.tap()
        let tour = app.buttons["settings-tour"].firstMatch
        XCTAssertTrue(tour.waitForExistence(timeout: 5))
        tour.tap()

        advanceTour(step: 1)
        let keep = app.buttons["practice-keep"]
        XCTAssertTrue(keep.waitForExistence(timeout: 4))
        keep.tap()
        let undo = app.buttons["practice-undo"]
        XCTAssertTrue(undo.isEnabled)
        undo.tap()
        XCTAssertFalse(undo.isEnabled)
        advanceTour(step: 2)

        let example = app.segmentedControls["compression-example"].firstMatch
        XCTAssertTrue(example.waitForExistence(timeout: 4))
        let photo = example.buttons.element(boundBy: 0)
        photo.tap()
        XCTAssertTrue(photo.isSelected)
        advanceTour(step: 3)
        let back = app.buttons["onboarding-back"]
        XCTAssertTrue(back.wait(for: \.isHittable, toEqual: true, timeout: 4))
        back.tap()
        XCTAssertTrue(photo.waitForExistence(timeout: 4))
        XCTAssertTrue(photo.isSelected)
        advanceTour(step: 3)
        advanceTour(step: 4)

        XCTAssertTrue(tour.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["subscription-close"].exists)
        XCTAssertTrue(session.allTransactions().isEmpty)
    }

    func testCatalogFailureAndManualRetry() async throws {
        app.terminate()
        try await session.setSimulatedError(.generic(.unknown), forAPI: .loadProducts)
        app.launch()

        let retry = app.buttons["Try again"]
        XCTAssertTrue(retry.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["subscription-purchase"].exists)
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        XCTAssertTrue(app.buttons["subscription-restore"].isEnabled)
        XCTAssertTrue(app.buttons["subscription-close"].isEnabled)

        try await session.setSimulatedError(nil, forAPI: .loadProducts)
        retry.tap()
        assertCatalogAvailable()
    }

    func testRestorePurchaseRelaunchAndRefund() throws {
        app.buttons["subscription-restore"].tap()
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 8))
        XCTAssertTrue(alert.staticTexts.matching(NSPredicate(format: "label CONTAINS 'No active'")).firstMatch.exists)
        alert.buttons["OK"].tap()
        app.buttons["subscription-purchase"].tap()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 12))
        let transaction = try XCTUnwrap(session.allTransactions().last)
        XCTAssertEqual(transaction.productIdentifier, "com.kurtoshka.photoCleaner.PhotoCleaner.pro.weekly")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["subscription-close"].exists)

        background()
        try session.refundTransaction(identifier: transaction.identifier)
        app.activate()
        XCTAssertTrue(app.buttons["subscription-close"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.tabBars.firstMatch.exists)
    }

    func testExpirationEndsAccessAndRemovesTrial() throws {
        app.buttons["subscription-purchase"].tap()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
        let transaction = try XCTUnwrap(session.allTransactions().last)
        try session.disableAutoRenewForTransaction(identifier: transaction.identifier)
        XCTAssertTrue(app.tabBars.firstMatch.exists)
        try session.expireSubscription(productIdentifier: transaction.productIdentifier)
        if !app.buttons["subscription-close"].waitForExistence(timeout: 5) {
            background()
            app.activate()
        }
        let purchase = app.buttons["subscription-purchase"]
        XCTAssertTrue(purchase.wait(for: \.label, toEqual: "Subscribe", timeout: 10))
        XCTAssertFalse(app.tabBars.firstMatch.exists)
    }

    func testOpenFromSettingsCancelAndSubscribeYearly() async throws {
        app.buttons["subscription-close"].tap()
        let settings = app.buttons["Settings"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 8))
        settings.tap()
        let plans = app.buttons.matching(NSPredicate(format: "label CONTAINS 'PhotoCleaner Pro'")).firstMatch
        XCTAssertTrue(plans.waitForExistence(timeout: 6))
        plans.tap()
        let yearly = app.buttons["subscription-yearly"]
        XCTAssertTrue(yearly.waitForExistence(timeout: 8))
        XCTAssertTrue(yearly.label.contains("76%"))
        yearly.tap()
        let purchase = app.buttons["subscription-purchase"]
        try await session.setSimulatedError(.generic(.userCancelled), forAPI: .purchase)
        purchase.tap()
        XCTAssertTrue(purchase.wait(for: \.isEnabled, toEqual: true, timeout: 6))
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        XCTAssertTrue(session.allTransactions().isEmpty)
        try await session.setSimulatedError(nil, forAPI: .purchase)
        purchase.tap()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(session.allTransactions().last?.productIdentifier, "com.kurtoshka.photoCleaner.PhotoCleaner.pro.yearly")
        background()
        app.activate()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["subscription-close"].exists)
        settings.tap()
        XCTAssertTrue(plans.waitForExistence(timeout: 6))
        XCTAssertTrue(plans.label.contains("Yearly"))
    }

    func testPendingThenApproved() throws {
        session.askToBuyEnabled = true
        app.buttons["subscription-monthly"].tap()
        app.buttons["subscription-purchase"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 10))
        app.alerts.firstMatch.buttons["OK"].tap()
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        let transaction = try XCTUnwrap(session.allTransactions().last)
        XCTAssertTrue(transaction.pendingAskToBuyConfirmation)
        XCTAssertEqual(transaction.productIdentifier, "com.kurtoshka.photoCleaner.PhotoCleaner.pro.monthly")
        try session.approveAskToBuyTransaction(identifier: transaction.identifier)
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
    }

    /*
     MARK: - Helpers
     */

    private func completeOnboardingIfNeeded() {
        let purchase = app.buttons["subscription-purchase"]
        if !purchase.waitForExistence(timeout: 4) {
            let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            let tracking = system.buttons["kTCCServiceUserTracking-deny-button"].firstMatch
            if tracking.exists { tracking.tap() }
            if app.buttons["onboarding-next-1"].waitForExistence(timeout: 3) {
                for step in 1...4 {
                    advanceTour(step: step)
                }
                let decline = system.buttons["kTCCServicePhotos-deny-button"].firstMatch
                if decline.waitForExistence(timeout: 2) { decline.tap() }
            }
        }
        assertCatalogAvailable()
    }

    private func advanceTour(step: Int) {
        let button = app.buttons["onboarding-next-\(step)"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        XCTAssertTrue(button.wait(for: \.isHittable, toEqual: true, timeout: 4))
        button.tap()
    }

    private func assertCatalogAvailable() {
        let purchase = app.buttons["subscription-purchase"]
        XCTAssertTrue(purchase.waitForExistence(timeout: 10), "Expected the local StoreKit catalog to load")
        for plan in ["weekly", "monthly", "yearly"] {
            XCTAssertTrue(app.buttons["subscription-\(plan)"].exists, "Missing \(plan) plan")
        }
        XCTAssertTrue(purchase.wait(for: \.isEnabled, toEqual: true, timeout: 10))
    }

    private func background() {
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5) || app.state == .runningBackgroundSuspended)
    }

    private func attachScreen(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
