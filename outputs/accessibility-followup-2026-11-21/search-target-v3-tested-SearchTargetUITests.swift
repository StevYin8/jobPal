import XCTest

final class SearchTargetUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LOCAL_FIXTURE_CONFIRMED"] == "OWNED_DEVICE")
    }

    @MainActor func testClearTargetDefaultText() { inspect(maximum: false) }
    @MainActor func testClearTargetMaximumText() { inspect(maximum: true) }

    @MainActor private func inspect(maximum: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        if maximum { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        if app.buttons["onboarding.skip"].waitForExistence(timeout: 3) { app.buttons["onboarding.skip"].tap() }
        let home = app.trackerTab("house.fill")
        XCTAssertTrue(home.waitForExistence(timeout: 8)); home.tap()
        let company = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "JoJoQA-Notification-")).firstMatch
        XCTAssertTrue(company.waitForExistence(timeout: 5))
        let query = String(company.label.suffix(8))
        XCTAssertEqual(query.count, 8)
        let field = app.textFields["tracker.search"]
        XCTAssertTrue(field.exists && field.isHittable)
        let emptyValue = field.value as? String
        for (index, point) in [CGVector(dx: -21, dy: -21), CGVector(dx: 21, dy: -21), CGVector(dx: -21, dy: 21), CGVector(dx: 21, dy: 21)].enumerated() {
            field.tap(); field.typeText(query + "\n")
            XCTAssertEqual(field.value as? String, query)
            let named = app.buttons.matching(NSPredicate(format: "identifier IN %@ OR label IN %@", ["tracker.search.clear", "xmark.circle.fill"], ["清除文本", "清除文字", "清除搜索", "Clear text", "Clear Text", "Clear", "xmark.circle.fill"])).firstMatch
            let byImage = app.buttons.containing(.image, identifier: "xmark.circle.fill").firstMatch
            let clear = named.exists ? named : byImage
            let tree = XCTAttachment(string: app.debugDescription)
            tree.name = "search-native-elements-\(maximum)-\(index)"; tree.lifetime = .keepAlways; add(tree)
            XCTAssertTrue(clear.exists && clear.isHittable, "Locate the real clear control before measuring its target")
            let frame = XCTAttachment(string: "maximum=\(maximum) label=\(clear.label) identifier=\(clear.identifier) frame=\(clear.frame) field=\(field.frame) offset=\(point)")
            frame.name = "search-clear-native-frame-\(maximum)-\(index)"; frame.lifetime = .keepAlways; add(frame)
            capture(app, "search-before-corner-\(maximum)-\(index)")
            clear.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(point).tap()
            let cleared = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in (field.value as? String) == emptyValue }, object: nil)
            let result = XCTWaiter.wait(for: [cleared], timeout: 5)
            capture(app, "search-after-corner-\(maximum)-\(index)")
            XCTAssertEqual(result, .completed, "Every corner within a 44pt square centered on the real clear control must clear the actual query")
            XCTAssertTrue(company.exists, "Clearing restores the same real QA record")
        }
    }

    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = name; image.lifetime = .keepAlways; add(image)
    }
}
