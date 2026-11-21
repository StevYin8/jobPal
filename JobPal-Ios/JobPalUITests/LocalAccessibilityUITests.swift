import XCTest

/// Native automated checks supplement, but do not replace, on-device VoiceOver.
final class LocalAccessibilityUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
        _ = try XCTUnwrap(
            ProcessInfo.processInfo.environment["LOCAL_FIXTURE_CONFIRMED"] == "OWNED_DEVICE" ? true : nil,
            "Run only on the explicitly owned local QA device"
        )
    }

    @MainActor
    func testTrackerAccessibility() throws {
        try audit(tab: "house.fill", name: "tracker")
    }

    @MainActor
    func testReviewAccessibility() throws {
        try audit(tab: "chart.pie.fill", name: "review")
    }

    @MainActor
    func testProfileAccessibility() throws {
        try audit(tab: "person.fill", name: "profile")
    }

    @MainActor
    private func audit(tab: String, name: String) throws {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        if app.buttons["onboarding.skip"].waitForExistence(timeout: 3) {
            app.buttons["onboarding.skip"].tap()
        }
        let target = app.trackerTab(tab)
        XCTAssertTrue(target.waitForExistence(timeout: 8))
        target.tap()
        XCTAssertTrue(target.isSelected)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "accessibility-\(name)-before-audit"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        // Preserve every native finding; no issue is filtered or suppressed.
        var issueNumber = 0
        try app.performAccessibilityAudit { issue in
            issueNumber += 1
            let element = issue.element
            let details: [String: String] = [
                "type": String(issue.auditType.rawValue),
                "summary": issue.compactDescription,
                "description": issue.detailedDescription,
                "identifier": element?.identifier ?? "",
                "label": element?.label ?? "",
                "frame": element.map { String(describing: $0.frame) } ?? ""
            ]
            let data = try JSONSerialization.data(withJSONObject: details, options: [.sortedKeys])
            let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
            attachment.name = "accessibility-\(name)-issue-\(issueNumber)"
            attachment.lifetime = .keepAlways
            self.add(attachment)
            return false
        }
    }
}
