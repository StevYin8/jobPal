import XCTest

final class AboutBrandSnapshotUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        _ = try XCTUnwrap(ProcessInfo.processInfo.environment["LOCAL_FIXTURE_CONFIRMED"] == "OWNED_DEVICE" ? true : nil)
    }

    @MainActor func testLightDefaultBrandInVisibleViewport() { inspect(style: "light", large: false) }
    @MainActor func testDarkMaximumBrandInVisibleViewport() { inspect(style: "dark", large: true) }

    @MainActor private func inspect(style: String, large: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        if app.buttons["onboarding.skip"].waitForExistence(timeout: 3) { app.buttons["onboarding.skip"].tap() }
        let profile = app.trackerTab("person.fill")
        XCTAssertTrue(profile.waitForExistence(timeout: 8)); profile.tap()
        let appearance = app.buttons["tracker.profile.appearance"]
        reach(app, appearance); appearance.tap()
        let option = app.buttons["tracker.appearance." + style]
        XCTAssertTrue(option.waitForExistence(timeout: 5)); option.tap()
        XCTAssertTrue(option.isSelected)
        app.navigationBars.buttons["BackButton"].tap()
        let about = app.staticTexts["关于我们"].firstMatch
        reach(app, about); about.tap()
        let brand = app.images["JobPal · JoJo信笺伙伴"]
        XCTAssertTrue(brand.waitForExistence(timeout: 5))
        reach(app, brand, requireHittable: false)
        let key = "brand-" + style + (large ? "-maximum" : "-default")
        attach(XCTAttachment(screenshot: brand.screenshot()), key + "-element-first")
        attach(XCTAttachment(screenshot: app.screenshot()), key + "-viewport-first")
        XCTAssertEqual(brand.frame.width, 100, accuracy: 1)
        XCTAssertEqual(brand.frame.height, 100, accuracy: 1)
        XCTAssertTrue(app.staticTexts["JobPal"].firstMatch.exists)
        attach(XCTAttachment(screenshot: brand.screenshot()), key + "-element-second")
        attach(XCTAttachment(screenshot: app.screenshot()), key + "-viewport-second")
        let detail = XCTAttachment(string: "label=\(brand.label) frame=\(brand.frame) hittable=\(brand.isHittable)")
        attach(detail, key + "-native-frame")
        app.navigationBars.buttons["BackButton"].tap()
        reach(app, appearance); appearance.tap()
        app.buttons["tracker.appearance.system"].tap()
        XCTAssertTrue(app.buttons["tracker.appearance.system"].isSelected)
    }

    @MainActor private func reach(_ app: XCUIApplication, _ element: XCUIElement, requireHittable: Bool = true) {
        for _ in 0..<30 {
            let top = app.navigationBars.allElementsBoundByIndex.last(where: { $0.isHittable })?.frame.maxY ?? 64
            let bottom = app.tabBars.firstMatch.exists ? app.tabBars.firstMatch.frame.minY : app.frame.maxY
            if element.exists && (!requireHittable || element.isHittable) && element.frame.minY >= top + 4 && element.frame.maxY <= bottom - 4 { return }
            if element.exists && element.frame.minY < top { app.swipeDown() } else { app.swipeUp() }
        }
        attach(XCTAttachment(screenshot: app.screenshot()), "brand-not-fully-visible")
        XCTFail("The complete real control or Logo must be visible before its tap or capture")
    }

    private func attach(_ attachment: XCTAttachment, _ name: String) {
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
}
