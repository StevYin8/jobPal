import XCTest

/// Read-only navigation on the explicitly owned QA device. No model injection.
final class AccessibilityViewportUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LOCAL_FIXTURE_CONFIRMED"] == "OWNED_DEVICE")
    }

    @MainActor
    func testReviewRespondsToActualSystemFontChange() {
        let app = launch(tab: "chart.pie.fill")
        let row = app.buttons["tracker.review.distribution.saved"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        let title = app.staticTexts["意向清单"].firstMatch
        reach(app, title)
        let count = row.staticTexts["2"].firstMatch
        XCTAssertTrue(count.exists, "Use the two existing owned saved QA records, never seed a count")
        let titleHeight = title.frame.height
        let countHeight = count.frame.height
        XCTAssertGreaterThan(titleHeight, 0)
        XCTAssertGreaterThan(countHeight, 0)
        attach(app, "review-font-default")
        FileHandle.standardOutput.write(Data("REVIEW_FONT_READY\n".utf8))
        let growth = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            // List virtualizes the row when larger preceding content pushes it
            // out of the viewport. Reveal that same real row before measuring.
            if !title.exists { app.swipeUp(); return false }
            return title.frame.height > titleHeight * 1.3
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [growth], timeout: 90), .completed)
        reach(app, title)
        XCTAssertGreaterThan(title.frame.height, titleHeight * 1.3)
        XCTAssertGreaterThan(count.frame.height, countHeight * 1.3)
        XCTAssertGreaterThanOrEqual(count.frame.minY, top(app) + 4)
        XCTAssertLessThanOrEqual(count.frame.maxY, app.tabBars.firstMatch.frame.minY - 4)
        attach(app, "review-font-maximum")
        let frames = [
            ["label": title.label, "defaultHeight": String(describing: titleHeight), "maximumFrame": String(describing: title.frame)],
            ["label": count.label, "defaultHeight": String(describing: countHeight), "maximumFrame": String(describing: count.frame)]
        ]
        let data = try! JSONSerialization.data(withJSONObject: frames, options: [.sortedKeys])
        let evidence = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        evidence.name = "review-font-actual-frames"; evidence.lifetime = .keepAlways; add(evidence)
        row.tap()
        XCTAssertTrue(app.navigationBars["意向清单"].waitForExistence(timeout: 5))
        let jobs = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "tracker.review.job."))
        XCTAssertEqual(jobs.count, 2)
        attach(app, "review-font-maximum-real-records")
    }

    @MainActor
    func testProfileLowerViewportNativeAudit() throws {
        let app = launch(tab: "person.fill")
        reach(app, app.staticTexts["关于我们"].firstMatch)
        try audit(app, name: "profile-lower")
    }

    @MainActor
    func testReviewLowerViewportNativeAudit() throws {
        let app = launch(tab: "chart.pie.fill")
        reach(app, app.staticTexts["未更新天数"].firstMatch, requireHittable: false)
        try audit(app, name: "review-lower")
    }

    @MainActor private func launch(tab: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        if app.buttons["onboarding.skip"].waitForExistence(timeout: 3) { app.buttons["onboarding.skip"].tap() }
        let button = app.trackerTab(tab)
        XCTAssertTrue(button.waitForExistence(timeout: 8)); button.tap()
        XCTAssertTrue(button.isSelected)
        return app
    }

    @MainActor private func reach(_ app: XCUIApplication, _ element: XCUIElement, requireHittable: Bool = true) {
        for _ in 0..<24 {
            let top = top(app)
            let bottom = app.tabBars.firstMatch.frame.minY
            if element.exists && (!requireHittable || element.isHittable) && element.frame.minY >= top + 4 && element.frame.maxY <= bottom - 4 { return }
            if element.exists && element.frame.minY < top + 4 { app.swipeDown() } else { app.swipeUp() }
        }
        attach(app, "viewport-target-not-visible")
        let details = XCTAttachment(string: "exists=\(element.exists) frame=\(element.exists ? String(describing: element.frame) : "missing") top=\(top(app)) bottom=\(app.tabBars.firstMatch.frame.minY)")
        details.name = "viewport-target-failure-bounds"; details.lifetime = .keepAlways; add(details)
        XCTFail("Target text must be completely visible before measurement or audit")
    }

    @MainActor private func top(_ app: XCUIApplication) -> CGFloat {
        app.navigationBars.allElementsBoundByIndex.last(where: { $0.isHittable })?.frame.maxY ?? 64
    }

    @MainActor private func audit(_ app: XCUIApplication, name: String) throws {
        attach(app, name + "-before-audit")
        let viewport = XCTAttachment(string: app.debugDescription)
        viewport.name = name + "-native-elements"; viewport.lifetime = .keepAlways; add(viewport)
        var number = 0
        try app.performAccessibilityAudit { issue in
            number += 1
            let details = ["type": String(issue.auditType.rawValue), "summary": issue.compactDescription,
                           "description": issue.detailedDescription, "label": issue.element?.label ?? "",
                           "identifier": issue.element?.identifier ?? "",
                           "frame": issue.element.map { String(describing: $0.frame) } ?? ""]
            let data = try JSONSerialization.data(withJSONObject: details, options: [.sortedKeys])
            let evidence = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
            evidence.name = name + "-issue-\(number)"; evidence.lifetime = .keepAlways; self.add(evidence)
            return false // Preserve every original audit type and finding.
        }
    }

    @MainActor private func attach(_ app: XCUIApplication, _ name: String) {
        let evidence = XCTAttachment(screenshot: app.screenshot())
        evidence.name = name; evidence.lifetime = .keepAlways; add(evidence)
    }
}
