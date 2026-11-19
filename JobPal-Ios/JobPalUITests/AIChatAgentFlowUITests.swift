import XCTest

final class AIChatAgentFlowUITests: XCTestCase {
    @MainActor
    func testAIStageSuggestionAndResumeActionSnapshots() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        let skip = app.buttons["onboarding.skip"]
        if skip.waitForExistence(timeout: 3) { skip.tap() }
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 8))
        // The shipping tracker disables AI. Verify its actual public boundary,
        // rather than bootstrap a fake Pro account to reach a removed screen.
        XCTAssertEqual(app.tabBars.buttons.count, 4)
        for id in ["house.fill", "envelope.fill", "chart.pie.fill", "person.fill"] {
            XCTAssertTrue(app.tabBars.buttons[id].exists)
        }
        XCTAssertFalse(app.tabBars.buttons["AI"].exists)
        XCTAssertFalse(app.tabBars.buttons["求职助手"].exists)
        app.tabBars.buttons["chart.pie.fill"].tap()
        XCTAssertTrue(app.staticTexts["求职复盘"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["优化当前简历"].exists)
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = "shipping-local-review-no-ai"; image.lifetime = .keepAlways; add(image)
    }
}
