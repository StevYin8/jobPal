import XCTest

final class LocalReviewUITests: XCTestCase {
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
        let brand = XCTAttachment(screenshot: app.screenshot())
        brand.name = "approved-brand-about"; brand.lifetime = .keepAlways; add(brand)
        app.terminate(); app.launch()
        app.tabBars.buttons.element(boundBy: 2).tap()
        XCTAssertTrue(app.staticTexts["求职复盘"].waitForExistence(timeout: 5))
    }
}
