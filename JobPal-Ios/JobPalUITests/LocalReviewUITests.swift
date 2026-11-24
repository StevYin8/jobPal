import XCTest

final class LocalReviewUITests: XCTestCase {
    @MainActor
    func testStatusAndPeriodControlsAtMaximumText() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        if app.buttons["onboarding.skip"].waitForExistence(timeout: 3) { app.buttons["onboarding.skip"].tap() }

        let home = app.trackerTab("house.fill")
        XCTAssertTrue(home.waitForExistence(timeout: 5))
        home.tap()
        XCTAssertTrue(home.isSelected)
        let filter = app.buttons["tracker.status.filter"]
        for _ in 0..<8 where !filter.isHittable { app.swipeUp() }
        XCTAssertTrue(filter.isHittable)
        filter.tap()
        let offer = app.buttons["已录用"].firstMatch
        XCTAssertTrue(offer.waitForExistence(timeout: 5))
        offer.tap()
        XCTAssertTrue(filter.label.contains("已录用") || (filter.value as? String) == "已录用")

        app.trackerTab("chart.pie.fill").tap()
        let period = app.buttons["tracker.review.period"]
        XCTAssertTrue(period.waitForExistence(timeout: 5))
        XCTAssertTrue(period.isHittable)
        period.tap()
        let month = app.buttons["近30天"].firstMatch
        XCTAssertTrue(month.waitForExistence(timeout: 5))
        month.tap()
        if !period.isHittable { app.navigationBars.buttons["BackButton"].firstMatch.tap() }
        XCTAssertTrue(period.waitForExistence(timeout: 5))
        XCTAssertTrue(period.label.contains("近30天") || (period.value as? String) == "近30天")
    }

    @MainActor
    func testReviewPeriodAndBrandEntryAreReachable() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        let skip = app.buttons["onboarding.skip"]
        if skip.waitForExistence(timeout: 4) { skip.tap() }
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
        app.tabBars.buttons.element(boundBy: 2).tap()
        XCTAssertTrue(app.staticTexts["求职复盘"].waitForExistence(timeout: 5))
        app.buttons["近30天"].tap()
        app.buttons["全部"].tap()
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "review-real-entry"; attachment.lifetime = .keepAlways; add(attachment)
        app.tabBars.buttons.element(boundBy: 3).tap()
        let about = app.staticTexts["关于我们"]
        for _ in 0..<8 {
            if about.exists && about.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(about.waitForExistence(timeout: 3))
        about.tap()
        XCTAssertTrue(app.images["JobPal · JoJo信笺伙伴"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["tracker.about.local.description"].label.contains("无需登录"))
        XCTAssertFalse(app.staticTexts["AI 智能助手"].exists)
        XCTAssertFalse(app.staticTexts["JD 智能匹配"].exists)
        XCTAssertFalse(app.staticTexts["跨平台数据互联"].exists)
        let brand = XCTAttachment(screenshot: app.screenshot())
        brand.name = "approved-brand-about"; brand.lifetime = .keepAlways; add(brand)
        app.terminate(); app.launch()
        app.tabBars.buttons.element(boundBy: 2).tap()
        XCTAssertTrue(app.staticTexts["求职复盘"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testAboutLocalCapabilitiesAtMaximumText() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        if app.buttons["onboarding.skip"].waitForExistence(timeout: 3) { app.buttons["onboarding.skip"].tap() }
        app.trackerTab("person.fill").tap()
        let about = app.staticTexts["关于我们"]
        for _ in 0..<12 where !about.isHittable { app.swipeUp() }
        XCTAssertTrue(about.isHittable); about.tap()
        XCTAssertTrue(app.images["JobPal · JoJo信笺伙伴"].waitForExistence(timeout: 5))
        let top = XCTAttachment(screenshot: app.screenshot())
        top.name = "about-local-maximum-top"; top.lifetime = .keepAlways; add(top)
        let backup = app.descendants(matching: .any).matching(identifier: "tracker.about.feature.externaldrive").firstMatch
        for _ in 0..<20 where !backup.isHittable { app.swipeUp() }
        XCTAssertTrue(backup.isHittable, "本地备份说明在最大字号下仍可滚动到达")
        XCTAssertTrue(backup.label.contains("本地备份与恢复"))
        let features = XCTAttachment(screenshot: app.screenshot())
        features.name = "about-local-maximum-backup"; features.lifetime = .keepAlways; add(features)
    }
}
