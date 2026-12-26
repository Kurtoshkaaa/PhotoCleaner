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
        let timeline = app.descendants(matching: .any)["subscription-timeline"].firstMatch
        XCTAssertTrue(timeline.exists)
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        attachScreen("Weekly trial")
        app.buttons["subscription-monthly"].tap()
        XCTAssertEqual(purchase.label, "Subscribe")
        XCTAssertFalse(timeline.exists)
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

    func testCalendarAndPaletteNavigation() throws {
        app.buttons["subscription-close"].tap()
        let tabs = app.tabBars.firstMatch
        XCTAssertTrue(tabs.waitForExistence(timeout: 8))
        tabs.buttons["Library"].firstMatch.tap()
        let calendar = app.buttons["library-calendar"].firstMatch
        if !calendar.waitForExistence(timeout: 6) {
            throw XCTSkip("Requires a nonempty test library with photo access.")
        }

        calendar.tap()
        let period = app.buttons["calendar-period"].firstMatch
        XCTAssertTrue(period.waitForExistence(timeout: 6))
        attachScreen("Calendar years")
        period.tap()
        XCTAssertTrue(app.navigationBars.buttons.element(boundBy: 0).waitForExistence(timeout: 4))
        attachScreen("Calendar months")
        let month = app.buttons["calendar-period"].firstMatch
        XCTAssertTrue(month.waitForExistence(timeout: 3))
        month.tap()
        XCTAssertTrue(app.buttons["calendar-period"].firstMatch.waitForExistence(timeout: 3))
        attachScreen("Calendar days")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["Done"].firstMatch.tap()
        tabs.buttons["Search"].firstMatch.tap()
        let palette = app.buttons["search-palette"].firstMatch
        XCTAssertTrue(palette.waitForExistence(timeout: 4))
        palette.tap()
        let red = app.buttons["hue-Red"].firstMatch
        XCTAssertTrue(red.waitForExistence(timeout: 3))
        red.tap()
        XCTAssertTrue(red.wait(for: \.isSelected, toEqual: true, timeout: 3))
        attachScreen("Color filtering")
        app.terminate()
        app.launch()
        completeOnboardingIfNeeded()
        app.buttons["subscription-close"].tap()
        XCTAssertTrue(tabs.waitForExistence(timeout: 8))
        tabs.buttons["Search"].firstMatch.tap()
        XCTAssertTrue(red.waitForExistence(timeout: 5))
        XCTAssertTrue(red.isSelected)
        red.tap()
        XCTAssertFalse(red.isSelected)
        XCTAssertTrue(session.allTransactions().isEmpty)
    }

    func testImpactPreviewCancelsAndSwipesUndo() throws {
        app.buttons["subscription-close"].tap()
        let tabs = app.tabBars.firstMatch
        XCTAssertTrue(tabs.waitForExistence(timeout: 8))
        tabs.buttons["Swipe"].firstMatch.tap()
        let trash = app.buttons["Trash"].firstMatch
        let undo = app.buttons["Undo last swipe"].firstMatch
        guard
            trash.waitForExistence(timeout: 5),
            trash.wait(for: \.isEnabled, toEqual: true, timeout: 5)
        else { throw XCTSkip("Requires two locally available test photos.") }

        let badge = tabs.buttons["Review"].firstMatch.value as? String
        trash.tap()
        XCTAssertTrue(undo.wait(for: \.isEnabled, toEqual: true, timeout: 4))
        guard
            trash.waitForExistence(timeout: 3),
            trash.wait(for: \.isEnabled, toEqual: true, timeout: 4)
        else {
            undo.tap()
            throw XCTSkip("Requires a second test photo.")
        }

        trash.tap()
        tabs.buttons["Review"].firstMatch.tap()
        let preview = app.buttons["review-delete"].firstMatch
        XCTAssertTrue(preview.wait(for: \.isEnabled, toEqual: true, timeout: 6))
        XCTAssertTrue(preview.label.contains("Review before deleting"))
        attachScreen("Review selection")
        preview.tap()
        XCTAssertTrue(app.navigationBars["What will remain"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["impact-delete"].isEnabled)
        attachScreen("Impact before deletion")
        app.buttons["Cancel"].firstMatch.tap()
        tabs.buttons["Swipe"].firstMatch.tap()
        for _ in 0..<2 {
            XCTAssertTrue(undo.wait(for: \.isEnabled, toEqual: true, timeout: 4))
            undo.tap()
        }
        XCTAssertEqual(tabs.buttons["Review"].firstMatch.value as? String, badge)
        XCTAssertTrue(session.allTransactions().isEmpty)
    }

    func testReverseSelectionCanBeUndone() throws {
        app.buttons["subscription-close"].tap()
        let catalog = app.buttons["home-tools"].firstMatch
        if !catalog.waitForExistence(timeout: 7) {
            throw XCTSkip("Requires photo access and test photos.")
        }

        if !catalog.isHittable { app.swipeUp() }
        catalog.tap()
        let tool = app.buttons["tool-best"].firstMatch
        XCTAssertTrue(tool.waitForExistence(timeout: 6))
        tool.tap()
        let check = app.buttons["best-check"].firstMatch
        if !check.waitForExistence(timeout: 6) {
            throw XCTSkip("Requires at least two eligible, unreviewed test photos.")
        }

        XCTAssertFalse(check.isEnabled)
        let photo = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Keep photo from ")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 4))
        photo.tap()
        XCTAssertTrue(check.wait(for: \.isEnabled, toEqual: true, timeout: 3))
        check.tap()
        let confirm = app.buttons["best-confirm"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 4))
        attachScreen("Check the remaining photos")
        confirm.tap()
        let undo = app.buttons["Undo group"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 8))
        if !undo.isHittable { app.swipeUp() }
        undo.tap()
        XCTAssertTrue(check.waitForExistence(timeout: 6))
        // Undo returns to the previous draft with the keeper still selected.
        XCTAssertTrue(photo.wait(for: \.isSelected, toEqual: true, timeout: 4))
        photo.tap()
        XCTAssertTrue(check.wait(for: \.isEnabled, toEqual: false, timeout: 3))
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
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 4))
        search.tap()
        search.typeText("review later")
        let tool = app.buttons["tool-deferred"].firstMatch
        XCTAssertTrue(tool.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["tool-best"].waitForNonExistence(timeout: 3))
        attachScreen("Filtered tools")
        if !tool.isHittable { app.swipeUp() }
        tool.tap()
        XCTAssertTrue(app.switches["Remind me"].firstMatch.waitForExistence(timeout: 6))
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(catalog.waitForExistence(timeout: 5))
        XCTAssertTrue(session.allTransactions().isEmpty)
    }

    func testPhotoTapSwipeResumeAndUndoAfterRelaunch() throws {
        app.buttons["subscription-close"].tap()
        let tabs = app.tabBars.firstMatch
        XCTAssertTrue(tabs.waitForExistence(timeout: 8))
        let review = tabs.buttons["Review"].firstMatch
        let badge = review.value as? String
        tabs.buttons["Swipe"].firstMatch.tap()
        let photo = app.descendants(matching: .any)["swipe-photo"].firstMatch
        guard
            photo.waitForExistence(timeout: 6)
        else { throw XCTSkip("Requires two available test photos and standard text size.") }

        let frameInitial = photo.frame
        let labelInitial = photo.label
        let controls = app.buttons["Photo actions"].firstMatch
        attachScreen("Photo before swipe")
        photo.tap()
        XCTAssertTrue(controls.waitForNonExistence(timeout: 4))
        XCTAssertTrue(photo.waitForExistence(timeout: 3))
        XCTAssertGreaterThan(photo.frame.height, frameInitial.height)
        attachScreen("Unobstructed photo")
        photo.tap()
        XCTAssertTrue(controls.waitForExistence(timeout: 4))
        XCTAssertEqual(photo.label, labelInitial)
        photo.swipeLeft()
        let undo = app.buttons["Undo last swipe"].firstMatch
        XCTAssertTrue(undo.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        guard
            photo.waitForExistence(timeout: 4)
        else {
            undo.tap()
            throw XCTSkip("Requires a second photo.")
        }

        XCTAssertEqual(photo.frame.height, frameInitial.height, accuracy: 1)
        XCTAssertEqual(photo.frame.width, frameInitial.width, accuracy: 1)
        XCTAssertNotEqual(review.value as? String, badge)
        attachScreen("Next photo")
        tabs.buttons["Home"].firstMatch.tap()
        let resume = app.buttons["home-resume"].firstMatch
        XCTAssertTrue(resume.waitForExistence(timeout: 6))
        attachScreen("Resume session")
        background()
        app.terminate()
        app.launch()
        completeOnboardingIfNeeded()
        app.buttons["subscription-close"].tap()
        XCTAssertTrue(resume.waitForExistence(timeout: 8))
        resume.tap()
        XCTAssertTrue(undo.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        undo.tap()
        XCTAssertTrue(photo.wait(for: \.label, toEqual: labelInitial, timeout: 6))
        XCTAssertEqual(review.value as? String, badge)
    }

    func testFinishSessionKeepsUndoWithinReach() throws {
        app.buttons["subscription-close"].tap()
        let tabs = app.tabBars.firstMatch
        XCTAssertTrue(tabs.waitForExistence(timeout: 8))
        tabs.buttons["Swipe"].firstMatch.tap()
        let progress = app.staticTexts["swipe-progress"].firstMatch
        guard
            progress.waitForExistence(timeout: 5),
            progress.label.hasPrefix("0 of "),
            let total = Int(progress.label.split(separator: " ").dropFirst(2).first ?? ""),
            (1...12).contains(total)
        else { throw XCTSkip("Requires a fresh session with 1–12 local test images.") }

        let photo = app.descendants(matching: .any)["swipe-photo"].firstMatch
        let undo = app.buttons["Undo last swipe"].firstMatch
        var frameInitial: CGRect?
        for index in 0..<total {
            XCTAssertTrue(progress.wait(for: \.label, toEqual: "\(index) of \(total) reviewed", timeout: 5))
            XCTAssertTrue(photo.waitForExistence(timeout: 5))
            if let frameInitial {
                XCTAssertEqual(photo.frame.height, frameInitial.height, accuracy: 1)
                XCTAssertEqual(photo.frame.width, frameInitial.width, accuracy: 1)
            } else {
                frameInitial = photo.frame
            }
            if index == 3 || index == 4 {
                attachScreen("Swipe sample \(index)")
            }
            photo.swipeRight()
        }

        let more = app.buttons["swipe-finish-more"].firstMatch
        XCTAssertTrue(more.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertTrue(undo.isHittable)
        XCTAssertLessThan(undo.frame.maxY, tabs.frame.minY)
        attachScreen("Session complete")
        for index in (0..<total).reversed() {
            XCTAssertTrue(undo.wait(for: \.isHittable, toEqual: true, timeout: 5))
            undo.tap()
            XCTAssertTrue(progress.wait(for: \.label, toEqual: "\(index) of \(total) reviewed", timeout: 5))
        }
        XCTAssertFalse(undo.isEnabled)
    }

    func testLocalizedToolSearchAndCheckout() throws {
        for (language, query, scale) in [
            ("en", "calendar", "L"),
            ("ru", "Календарь", "XXXL"),
            ("es", "calendario", "L")
        ] {
            app.terminate()
            app.launchArguments = [
                "-AppleLanguages", "(\(language))", "-AppleLocale", language,
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(scale)"
            ]
            app.launch()
            assertCatalogAvailable()
            let purchase = app.buttons["subscription-purchase"].firstMatch
            XCTAssertTrue(purchase.wait(for: \.isHittable, toEqual: true, timeout: 5))
            attachScreen("\(language) plans")
            app.buttons["subscription-close"].tap()
            let catalog = app.buttons["home-tools"].firstMatch
            guard
                catalog.waitForExistence(timeout: 8)
            else { throw XCTSkip("Requires a populated library and photo access.") }

            attachScreen("\(language) home")
            if !catalog.isHittable { app.swipeUp() }
            catalog.tap()
            let search = app.searchFields.firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 4))
            search.tap()
            search.typeText(query)
            let calendar = app.buttons["tool-calendar"].firstMatch
            XCTAssertTrue(calendar.waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["tool-best"].waitForNonExistence(timeout: 3))
            attachScreen("\(language) calendar search")
        }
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

    func testSettingsSearchAndPrivateReview() throws {
        app.buttons["subscription-close"].tap()
        let privacy = app.buttons["private-review"].firstMatch
        XCTAssertTrue(privacy.waitForExistence(timeout: 8))
        let initial = privacy.isSelected
        privacy.tap()
        XCTAssertTrue(privacy.wait(for: \.isSelected, toEqual: !initial, timeout: 4))
        privacy.tap()
        XCTAssertTrue(privacy.wait(for: \.isSelected, toEqual: initial, timeout: 4))

        let settings = app.buttons["Settings"].firstMatch
        XCTAssertTrue(settings.wait(for: \.isHittable, toEqual: true, timeout: 5))
        settings.tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("glass")
        let appearance = app.buttons["settings-Appearance"].firstMatch
        XCTAssertTrue(appearance.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertFalse(app.buttons["settings-tour"].exists)
        appearance.tap()
        XCTAssertTrue(app.buttons["theme-Adaptive"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.switches["settings-glass"].firstMatch.waitForExistence(timeout: 5))
        attachScreen("Appearance and glass")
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

        let organize = app.buttons["onboarding-goal-organize"].firstMatch
        XCTAssertTrue(organize.waitForExistence(timeout: 4))
        organize.tap()
        advanceTour(step: 1)
        let keep = app.buttons["practice-keep"]
        XCTAssertTrue(keep.waitForExistence(timeout: 4))
        keep.tap()
        let undo = app.buttons["practice-undo"]
        XCTAssertTrue(undo.isEnabled)
        undo.tap()
        XCTAssertFalse(undo.isEnabled)
        advanceTour(step: 2)
        XCTAssertTrue(app.buttons["onboarding-next-3"].waitForExistence(timeout: 4))
        let back = app.buttons["onboarding-back"]
        XCTAssertTrue(back.wait(for: \.isHittable, toEqual: true, timeout: 4))
        back.tap()
        XCTAssertTrue(keep.waitForExistence(timeout: 4))
        advanceTour(step: 2)
        advanceTour(step: 3)

        XCTAssertTrue(tour.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["subscription-close"].exists)
        XCTAssertTrue(session.allTransactions().isEmpty)
    }

    func testReplayTourShowsOneDemoPerGoal() throws {
        app.buttons["subscription-close"].tap()
        let settings = app.buttons["Settings"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 8))
        settings.tap()
        let tour = app.buttons["settings-tour"].firstMatch
        XCTAssertTrue(tour.waitForExistence(timeout: 5))
        tour.tap()

        let back = app.buttons["onboarding-back"]
        for (goal, identifier) in [("space", "duplicate-demo-2"), ("screenshots", "screenshot-demo-receipts")] {
            let choice = app.buttons["onboarding-goal-\(goal)"].firstMatch
            XCTAssertTrue(choice.waitForExistence(timeout: 5))
            choice.tap()
            advanceTour(step: 1)
            let demo = app.buttons[identifier].firstMatch
            XCTAssertTrue(demo.wait(for: \.isHittable, toEqual: true, timeout: 5))
            let wasSelected = demo.isSelected
            demo.tap()
            XCTAssertTrue(demo.wait(for: \.isSelected, toEqual: !wasSelected, timeout: 4))
            attachScreen("\(goal) demo")
            back.tap()
        }

        let similar = app.buttons["onboarding-goal-similar"].firstMatch
        XCTAssertTrue(similar.waitForExistence(timeout: 5))
        similar.tap()
        advanceTour(step: 1)
        let photo = app.buttons["battle-demo-2"].firstMatch
        XCTAssertTrue(photo.wait(for: \.isHittable, toEqual: true, timeout: 5))
        photo.tap()
        XCTAssertTrue(photo.wait(for: \.isSelected, toEqual: true, timeout: 4))

        XCTAssertTrue(back.wait(for: \.isHittable, toEqual: true, timeout: 4))
        back.tap()
        let videos = app.buttons["onboarding-goal-videos"].firstMatch
        XCTAssertTrue(videos.wait(for: \.isHittable, toEqual: true, timeout: 4))
        videos.tap()
        advanceTour(step: 1)
        let example = app.segmentedControls["compression-example"].firstMatch
        XCTAssertTrue(example.waitForExistence(timeout: 4))
        let sample = example.buttons.element(boundBy: 0)
        sample.tap()
        XCTAssertTrue(sample.isSelected)
        advanceTour(step: 2)
        XCTAssertTrue(app.buttons["onboarding-next-3"].waitForExistence(timeout: 4))
        back.tap()
        XCTAssertTrue(sample.waitForExistence(timeout: 4))
        XCTAssertTrue(sample.isSelected)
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
        XCTAssertTrue(yearly.label.contains("12 monthly payments"))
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
                for step in 1...3 {
                    attachScreen("First launch step \(step)")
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
