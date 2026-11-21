import XCTest

/// Exercise real Settings on the explicitly owned QA simulator. This does not
/// replace the original strict test of the notification deep link.
final class PermissionReturnUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LOCAL_FIXTURE_CONFIRMED"] == "OWNED_DEVICE")
    }

    @MainActor
    func testNotificationPermissionReturnRefreshesOpenEditor() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        if app.buttons["onboarding.skip"].waitForExistence(timeout: 3) { app.buttons["onboarding.skip"].tap() }
        let home = app.trackerTab("house.fill")
        XCTAssertTrue(home.waitForExistence(timeout: 8)); home.tap()
        let company = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "JoJoQA-Notification-")).firstMatch
        XCTAssertTrue(company.waitForExistence(timeout: 5)); company.tap()
        let edit = app.buttons["tracker.detail.nextAction"]
        reveal(app, edit); edit.tap()
        let title = app.textFields["tracker.next.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        let initialTitle = title.value as? String
        let warning = app.staticTexts["系统通知尚未允许，行动仍会保存在本机。"].firstMatch
        let settings = app.buttons["tracker.next.settings"]
        XCTAssertTrue(warning.waitForExistence(timeout: 5))
        reveal(app, settings)
        capture(app, "permission-editor-before-settings")
        settings.tap()
        let preferences = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        XCTAssertTrue(preferences.wait(for: .runningForeground, timeout: 8))
        capture(preferences, "permission-actual-settings-entry")
        let authorization = try notificationSwitch(preferences)
        XCTAssertEqual(authorization.value as? String, "0", "Require the actual existing denied state before changing it")
        // Register cleanup before granting. No preference/database injection.
        addTeardownBlock { await self.restoreDeniedPermission(preferences, app: app) }
        capture(preferences, "permission-native-denied-control")
        authorization.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        waitForValue(authorization, "1")
        capture(preferences, "permission-native-allowed-control")
        app.activate()
        XCTAssertTrue(app.buttons["tracker.next.save"].waitForExistence(timeout: 5), "The same editor must remain open after returning")
        XCTAssertEqual(title.value as? String, initialTitle)
        capture(app, "permission-editor-after-real-grant")
        XCTAssertTrue(warning.waitForNonExistence(timeout: 8), "The open editor must re-read the actual permission after returning")
        XCTAssertFalse(settings.exists)
        capture(app, "permission-editor-refreshed")
    }

    @MainActor private func notificationSwitch(_ preferences: XCUIApplication) throws -> XCUIElement {
        if isJobPalPermissionPage(preferences) { return authorization(preferences) }
        let backLabels = ["设置", "Settings", "App", "Apps", "JobPal 求职记", "JobPal", "通知", "Notifications", "返回", "Back"]
        for _ in 0..<8 {
            let back = preferences.navigationBars.buttons.matching(NSPredicate(format: "label IN %@", backLabels)).firstMatch
            if !back.exists || !back.isHittable { break }
            back.tap()
        }
        try tapRow(preferences, names: ["App", "Apps"])
        try tapRow(preferences, names: ["JobPal 求职记", "JobPal"])
        try tapRow(preferences, names: ["通知", "Notifications"])
        guard isJobPalPermissionPage(preferences) else {
            capture(preferences, "permission-native-page-not-confirmed")
            throw NSError(domain: "LocalPermissionValidation", code: 1, userInfo: [NSLocalizedDescriptionKey: "Require JobPal identity and its actual notification switch before any change"])
        }
        return authorization(preferences)
    }

    @MainActor private func isJobPalPermissionPage(_ preferences: XCUIApplication) -> Bool {
        authorization(preferences).exists && ["JobPal 求职记", "JobPal"].contains { name in
            preferences.navigationBars[name].exists || preferences.navigationBars.buttons[name].exists
        }
    }

    @MainActor private func authorization(_ preferences: XCUIApplication) -> XCUIElement {
        preferences.switches.matching(NSPredicate(format: "identifier == %@ OR label IN %@", "ALLOW_NOTIFICATIONS_ID", ["允许通知", "Allow Notifications"])).firstMatch
    }

    @MainActor private func tapRow(_ preferences: XCUIApplication, names: [String]) throws {
        for _ in 0..<12 {
            let predicate = NSPredicate(format: "label IN %@", names)
            let button = preferences.buttons.matching(predicate).firstMatch
            let cell = preferences.cells.matching(predicate).firstMatch
            let text = preferences.staticTexts.matching(predicate).firstMatch
            for element in [button, cell, text] where element.exists && element.isHittable {
                element.tap(); return
            }
            preferences.swipeUp()
        }
        capture(preferences, "permission-required-settings-row-missing")
        let tree = XCTAttachment(string: preferences.debugDescription)
        tree.name = "permission-settings-native-elements"; tree.lifetime = .keepAlways; add(tree)
        throw NSError(domain: "LocalPermissionValidation", code: 2, userInfo: [NSLocalizedDescriptionKey: "Could not find the required actual Settings row: \(names)"])
    }

    @MainActor private func restoreDeniedPermission(_ preferences: XCUIApplication, app: XCUIApplication) {
        preferences.activate()
        let control = authorization(preferences)
        guard isJobPalPermissionPage(preferences) else {
            capture(preferences, "permission-cleanup-page-missing")
            XCTFail("Restore requires the same confirmed JobPal notification page; never change another app")
            return
        }
        if control.value as? String == "1" { control.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap() }
        waitForValue(control, "0")
        capture(preferences, "permission-native-original-denied-restored")
        app.activate()
        let cancel = app.buttons["tracker.next.cancel"]
        if cancel.waitForExistence(timeout: 5) { cancel.tap() }
        let discard = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label IN %@", "tracker.next.confirm", ["放弃修改", "Discard Changes", "Discard changes"])).firstMatch
        if discard.waitForExistence(timeout: 2) { discard.tap() }
    }

    @MainActor private func waitForValue(_ element: XCUIElement, _ value: String) {
        let expected = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in element.exists && element.value as? String == value }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [expected], timeout: 8), .completed)
    }

    @MainActor private func reveal(_ app: XCUIApplication, _ element: XCUIElement) {
        for _ in 0..<20 {
            if element.exists && element.isHittable { return }
            app.swipeUp()
        }
        capture(app, "permission-app-control-not-reachable")
        XCTFail("The real App control must be reachable before tapping it")
    }

    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = name; image.lifetime = .keepAlways; add(image)
    }
}
