import StoreKitTest
import XCTest

@MainActor
final class SubscriptionUITests: XCTestCase {

    /*
     MARK: - Properties
     */

    private var session: SKTestSession!
    private var app: XCUIApplication!

    /*
     MARK: - Setup
     */

    override func setUp() async throws {
        continueAfterFailure = false
        let fixture = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "PhotoCleaner", withExtension: "storekit"))
        session = try SKTestSession(contentsOf: fixture)
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        let application = try XCTUnwrap(app)
        let isolated = try XCTUnwrap(session)
        addTeardownBlock {
            application.terminate()
            isolated.clearTransactions()
            isolated.resetToDefaultState()
        }
        application.launch()
        try completeOnboardingIfNeeded()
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

    private func completeOnboardingIfNeeded() throws {
        let purchase = app.buttons["subscription-purchase"]
        if !purchase.waitForExistence(timeout: 4) {
            let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            let tracking = system.buttons["kTCCServiceUserTracking-deny-button"].firstMatch
            if tracking.exists { tracking.tap() }
            let welcome = app.buttons["Continue"].firstMatch
            if welcome.waitForExistence(timeout: 3) {
                welcome.tap()
                let access = app.buttons["Choose access"]
                XCTAssertTrue(access.waitForExistence(timeout: 5))
                access.tap()
                let decline = system.buttons["kTCCServicePhotos-deny-button"].firstMatch
                if decline.waitForExistence(timeout: 2) { decline.tap() }
                if welcome.exists { welcome.tap() }
            }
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
