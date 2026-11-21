import XCTest

/// Read-only App probe. The host changes only the owned simulator's actual
/// content_size after SYSTEM_FONT_READY, and restores it after this test.
final class SystemFontResponseUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LOCAL_FIXTURE_CONFIRMED"] == "OWNED_DEVICE")
    }

    @MainActor
    func testProfileRespondsToActualSystemFontChangeWhileRunning() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        if app.buttons["onboarding.skip"].waitForExistence(timeout: 3) { app.buttons["onboarding.skip"].tap() }
        let profile = app.trackerTab("person.fill")
        XCTAssertTrue(profile.waitForExistence(timeout: 8)); profile.tap()
        let edit = app.buttons["tracker.profile.edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        let beforeEdit = edit.frame.height
        XCTAssertGreaterThan(beforeEdit, 0)
        let names = ["自定义求职流程", "邮箱连接", "设置"]
        var before: [String: CGFloat] = [:]
        for name in names {
            let label = app.staticTexts[name].firstMatch
            XCTAssertTrue(label.waitForExistence(timeout: 5))
            XCTAssertGreaterThan(label.frame.height, 0)
            before[name] = label.frame.height
        }
        attach(app, "system-font-before")
        FileHandle.standardOutput.write(Data("SYSTEM_FONT_READY before_edit_height=\(beforeEdit)\n".utf8))
        let grew = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            edit.exists && edit.frame.height > beforeEdit * 1.3
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [grew], timeout: 90), .completed,
                       "The running App must respond to the owned simulator's real system font change")
        attach(app, "system-font-live-change")
        var observations: [[String: String]] = []
        for name in names {
            let label = app.staticTexts[name].firstMatch
            for _ in 0..<15 {
                let top = app.navigationBars.firstMatch.frame.maxY
                let bottom = app.tabBars.firstMatch.frame.minY
                if label.exists && label.isHittable && label.frame.minY >= top + 4 && label.frame.maxY <= bottom - 4 { break }
                if label.exists && label.frame.minY < top + 4 { app.swipeDown() } else { app.swipeUp() }
            }
            XCTAssertTrue(label.exists && label.isHittable)
            XCTAssertGreaterThanOrEqual(label.frame.minY, app.navigationBars.firstMatch.frame.maxY + 4)
            XCTAssertLessThanOrEqual(label.frame.maxY, app.tabBars.firstMatch.frame.minY - 4)
            let normal = before[name]!
            XCTAssertGreaterThan(label.frame.height, normal * 1.3)
            observations.append(["label": name, "defaultHeight": String(describing: normal), "maximumFrame": String(describing: label.frame)])
            attach(app, "system-font-maximum-" + name)
        }
        let data = try! JSONSerialization.data(withJSONObject: observations, options: [.sortedKeys])
        let evidence = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        evidence.name = "system-font-actual-frames"; evidence.lifetime = .keepAlways; add(evidence)
        // This probe does not suppress or reinterpret the original audit findings.
    }

    @MainActor private func attach(_ app: XCUIApplication, _ name: String) {
        let evidence = XCTAttachment(screenshot: app.screenshot())
        evidence.name = name; evidence.lifetime = .keepAlways; add(evidence)
    }
}
