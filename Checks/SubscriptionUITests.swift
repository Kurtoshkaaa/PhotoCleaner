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

        for title in ["Library", "Swipe", "Search", "Review", "Home"] {
            let tab = tabs.buttons[title].firstMatch
            XCTAssertTrue(tab.waitForExistence(timeout: 5), "Missing tab \(title)")
            tab.tap()
            XCTAssertTrue(tab.wait(for: \.isSelected, toEqual: true, timeout: 5))
            XCTAssertFalse(close.exists)
        }
        XCTAssertTrue(session.allTransactions().isEmpty)
    }

    func testTemporaryAccessParsesSearchAndPreparesRule() throws {
        app.buttons["subscription-close"].tap()
        let search = app.tabBars.buttons["Search"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 8))
        search.tap()
        let field = app.textFields["media-query"].firstMatch
        if
            !field.waitForExistence(timeout: 5),
            app.buttons["Open Settings"].firstMatch.exists
        {
            throw XCTSkip("This scenario requires Photos permission on the simulator.")
        }

        field.tap()
        field.typeText("Videos over 1 GB")
        let criteria = app.buttons["search-criteria"].firstMatch
        XCTAssertTrue(criteria.waitForExistence(timeout: 6))
        let applied = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS 'All videos' AND label CONTAINS 'GB'"),
            object: criteria
        )
        XCTAssertEqual(XCTWaiter.wait(for: [applied], timeout: 6), .completed)
        app.buttons["search-rules"].firstMatch.tap()
        app.buttons["Save filters"].firstMatch.tap()
        let save = app.buttons["save-rule"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 6))
        XCTAssertTrue(save.isEnabled)
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(criteria.waitForExistence(timeout: 5))
        XCTAssertTrue(session.allTransactions().isEmpty)
    }

    func testTemporaryAccessOpensReviewLaterFromCatalog() throws {
        app.buttons["subscription-close"].tap()
        let catalog = app.buttons["home-tools"].firstMatch
        if
            !catalog.waitForExistence(timeout: 8),
            app.buttons["Open Settings"].firstMatch.exists || app.staticTexts["Your library is empty"].exists
        {
            throw XCTSkip("Requires photo access and a nonempty test library.")
        }

        XCTAssertTrue(catalog.exists)
        if !catalog.isHittable { app.swipeUp() }
        catalog.tap()
        let tool = app.buttons["tool-deferred"].firstMatch
        XCTAssertTrue(tool.waitForExistence(timeout: 5))
        if !tool.isHittable { app.swipeUp() }
        tool.tap()
        XCTAssertTrue(app.switches["Remind me"].firstMatch.waitForExistence(timeout: 6))
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(catalog.waitForExistence(timeout: 5))
        XCTAssertTrue(session.allTransactions().isEmpty)
    }

    func testCinemaAndAlbumPickerKeepCurrentPhoto() throws {
        app.buttons["subscription-close"].tap()
        let swipe = app.tabBars.buttons["Swipe"].firstMatch
        XCTAssertTrue(swipe.waitForExistence(timeout: 8))
        swipe.tap()
        let actions = app.buttons["Photo actions"].firstMatch
        guard
            actions.waitForExistence(timeout: 6)
        else { throw XCTSkip("Requires an unreviewed test photo.") }

        actions.tap()
        app.buttons["swipe-cinema"].firstMatch.tap()
        let close = app.buttons["Exit cinema mode"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 3))
        close.tap()
        XCTAssertTrue(swipe.waitForExistence(timeout: 5))
        actions.tap()
        app.buttons["swipe-album"].firstMatch.tap()
        XCTAssertTrue(app.buttons["swipe-new-album"].firstMatch.waitForExistence(timeout: 6))
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(actions.waitForExistence(timeout: 6))
        XCTAssertTrue(session.allTransactions().isEmpty)
    }

    func testSolidNavigationLeavesSwipeControlsAccessible() throws {
        app.terminate()
        app.launchArguments += ["-photoCleanerGlassEnabled", "NO"]
        app.launch()
        completeOnboardingIfNeeded()
        app.buttons["subscription-close"].tap()

        let swipe = app.buttons["Swipe"].firstMatch
        XCTAssertTrue(swipe.waitForExistence(timeout: 8))
        XCTAssertFalse(app.tabBars.buttons["Home"].firstMatch.exists)
        swipe.tap()
        XCTAssertTrue(swipe.wait(for: \.isSelected, toEqual: true, timeout: 5))

        // The decision bar is available when this simulator has granted access to photos.
        let undo = app.buttons["Undo last swipe"].firstMatch
        if undo.waitForExistence(timeout: 2) {
            XCTAssertLessThan(undo.frame.maxY, swipe.frame.minY)
        }
        let home = app.buttons["Home"].firstMatch
        home.tap()
        XCTAssertTrue(home.wait(for: \.isSelected, toEqual: true, timeout: 5))
    }

    func testReplayTourKeepsTemporaryAccess() throws {
        app.buttons["subscription-close"].tap()
        let settings = app.buttons["Settings"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 8))
        settings.tap()
        let tour = app.buttons["settings-tour"].firstMatch
        XCTAssertTrue(tour.waitForExistence(timeout: 5))
        tour.tap()

        let space = app.buttons["onboarding-goal-space"].firstMatch
        XCTAssertTrue(space.waitForExistence(timeout: 4))
        space.tap()
        advanceTour(step: 1)
        advanceTour(step: 2)
        let keep = app.buttons["practice-keep"]
        XCTAssertTrue(keep.waitForExistence(timeout: 4))
        keep.tap()
        let undo = app.buttons["practice-undo"]
        XCTAssertTrue(undo.isEnabled)
        undo.tap()
        XCTAssertFalse(undo.isEnabled)
        advanceTour(step: 3)

        let example = app.segmentedControls["compression-example"].firstMatch
        XCTAssertTrue(example.waitForExistence(timeout: 4))
        let photo = example.buttons.element(boundBy: 0)
        photo.tap()
        XCTAssertTrue(photo.isSelected)
        advanceTour(step: 4)
        let back = app.buttons["onboarding-back"]
        XCTAssertTrue(back.wait(for: \.isHittable, toEqual: true, timeout: 4))
        back.tap()
        XCTAssertTrue(photo.waitForExistence(timeout: 4))
        XCTAssertTrue(photo.isSelected)
        advanceTour(step: 4)
        advanceTour(step: 5)

        XCTAssertTrue(tour.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["subscription-close"].exists)
        XCTAssertTrue(session.allTransactions().isEmpty)
    }

    func testReplayTourReordersDemosByGoal() throws {
        app.buttons["subscription-close"].tap()
        let settings = app.buttons["Settings"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 8))
        settings.tap()
        let tour = app.buttons["settings-tour"].firstMatch
        XCTAssertTrue(tour.waitForExistence(timeout: 5))
        tour.tap()

        let similar = app.buttons["onboarding-goal-similar"].firstMatch
        XCTAssertTrue(similar.waitForExistence(timeout: 5))
        similar.tap()
        advanceTour(step: 1)
        let photo = app.buttons["battle-demo-2"].firstMatch
        XCTAssertTrue(photo.wait(for: \.isHittable, toEqual: true, timeout: 5))
        photo.tap()
        XCTAssertTrue(photo.wait(for: \.isSelected, toEqual: true, timeout: 4))

        let back = app.buttons["onboarding-back"]
        XCTAssertTrue(back.wait(for: \.isHittable, toEqual: true, timeout: 4))
        back.tap()
        let videos = app.buttons["onboarding-goal-videos"].firstMatch
        XCTAssertTrue(videos.wait(for: \.isHittable, toEqual: true, timeout: 4))
        videos.tap()
        advanceTour(step: 1)
        XCTAssertTrue(app.segmentedControls["compression-example"].firstMatch.waitForExistence(timeout: 4))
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
                for step in 1...5 {
                    advanceTour(step: step)
                }
                let decline = system.buttons["kTCCServicePhotos-deny-button"].firstMatch
                if decline.waitForExistence(timeout: 2) { decline.tap() }
                let preview = app.buttons["plan-continue"]
                if preview.waitForExistence(timeout: 4) { preview.tap() }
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
