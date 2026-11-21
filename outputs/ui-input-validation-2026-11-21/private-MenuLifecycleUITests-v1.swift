import XCTest

final class MenuLifecycleUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor
    func testResultSheetCanCancelAndReopenRepeatedlyWithoutWriting() {
        let app = launch()
        let name = "JoJoQA-ResultReopen-" + String(UUID().uuidString.prefix(6))
        create(app, company: name, position: "Result lifecycle QA")
        addInterview(app, company: name)
        let interview = app.staticTexts["视频面试"].firstMatch
        reach(app, interview); interview.tap()
        let result = app.buttons["tracker.interview.result"]
        for index in 0..<4 {
            reach(app, result); result.tap()
            XCTAssertTrue(app.buttons["tracker.interview.result.choice.success"].waitForExistence(timeout: 5))
            capture(app, "result-reopen-\(index)")
            let cancel = app.buttons["tracker.interview.result.cancel"]
            cancel.tap()
            XCTAssertTrue(cancel.waitForNonExistence(timeout: 5))
            XCTAssertEqual(app.staticTexts["tracker.interview.result.value"].label, "无结果")
        }
        reach(app, result); result.tap()
        let success = app.buttons["tracker.interview.result.choice.success"]
        XCTAssertTrue(success.waitForExistence(timeout: 5)); success.tap()
        XCTAssertTrue(app.buttons["tracker.interview.result.cancel"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["tracker.interview.result.value"].label, "成功")
        home(app)
        remove(app, company: name)
    }

    @MainActor
    func testMaximumTextCanDeleteThenOpenTallRecordMenu() {
        let app = launch()
        let prefix = "JoJoQA-MenuAnchor-" + String(UUID().uuidString.prefix(6))
        let tall = prefix + " International Opportunity Long Company Name"
        let recent = prefix + " Recent"
        create(app, company: tall, position: "Product design and iOS engineering long role title")
        addInterview(app, company: tall)
        home(app)
        create(app, company: recent, position: "Recent QA")
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch(); home(app)
        remove(app, company: recent)
        let action = more(app, company: tall)
        for index in 0..<3 {
            reach(app, action)
            capture(app, "tall-menu-before-\(index)")
            let nav = app.navigationBars.allElementsBoundByIndex.last(where: { $0.isHittable })!
            let outside = app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: app.frame.midX, dy: nav.frame.midY))
            action.tap()
            let delete = app.buttons.matching(NSPredicate(format: "label IN %@", ["删除", "Delete"])).firstMatch
            XCTAssertTrue(delete.waitForExistence(timeout: 5), "One visible more-button tap must open the real action menu")
            capture(app, "tall-menu-open-\(index)")
            let cancel = app.buttons.matching(NSPredicate(format: "label IN %@", ["取消", "Cancel"])).firstMatch
            if cancel.exists { cancel.tap() } else { outside.tap() }
            XCTAssertTrue(delete.waitForNonExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts[tall].firstMatch.exists)
        }
        remove(app, company: tall)
    }

    @MainActor private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        if app.buttons["onboarding.skip"].waitForExistence(timeout: 3) { app.buttons["onboarding.skip"].tap() }
        home(app)
        return app
    }

    @MainActor private func home(_ app: XCUIApplication) {
        let tab = app.trackerTab("house.fill")
        XCTAssertTrue(tab.waitForExistence(timeout: 8)); tab.tap()
        for _ in 0..<5 where !app.buttons["tracker.add"].isHittable {
            let back = app.navigationBars.buttons["BackButton"].firstMatch
            if back.exists { back.tap() }
        }
        XCTAssertTrue(app.buttons["tracker.add"].waitForExistence(timeout: 5))
    }

    @MainActor private func create(_ app: XCUIApplication, company: String, position: String) {
        home(app); app.buttons["tracker.add"].tap()
        let field = app.textFields["tracker.form.company"]
        XCTAssertTrue(field.waitForExistence(timeout: 5)); field.tap(); field.typeText(company)
        if app.buttons["tracker.form.keyboard.done"].exists { app.buttons["tracker.form.keyboard.done"].tap() }
        let role = app.textFields["tracker.form.position"]
        reach(app, role); role.tap(); role.typeText(position)
        if app.buttons["tracker.form.keyboard.done"].exists { app.buttons["tracker.form.keyboard.done"].tap() }
        app.buttons["tracker.form.save"].tap()
        XCTAssertTrue(app.buttons["tracker.form.save"].waitForNonExistence(timeout: 5))
    }

    @MainActor private func addInterview(_ app: XCUIApplication, company: String) {
        let row = app.staticTexts[company].firstMatch
        reach(app, row); row.tap()
        let add = app.buttons["tracker.detail.addInterview"]
        reach(app, add); add.tap()
        let save = app.buttons["tracker.interview.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5)); save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))
    }

    @MainActor private func more(_ app: XCUIApplication, company: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label ENDSWITH %@", "tracker.job.actions.", company)).firstMatch
    }

    @MainActor private func remove(_ app: XCUIApplication, company: String) {
        let action = more(app, company: company)
        reach(app, action); action.tap()
        let delete = app.buttons.matching(NSPredicate(format: "label IN %@", ["删除", "Delete"])).firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 5)); delete.tap()
        let confirm = app.buttons.matching(identifier: "tracker.record.confirm")
        XCTAssertTrue(confirm.firstMatch.waitForExistence(timeout: 5))
        let live = confirm.allElementsBoundByIndex.last(where: { $0.isHittable })!
        live.tap()
        XCTAssertTrue(confirm.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(action.waitForNonExistence(timeout: 5))
    }

    @MainActor private func reach(_ app: XCUIApplication, _ element: XCUIElement) {
        for _ in 0..<25 {
            let top = app.navigationBars.allElementsBoundByIndex.last(where: { $0.isHittable })?.frame.maxY ?? 80
            let bottom = app.tabBars.allElementsBoundByIndex.first(where: { $0.isHittable })?.frame.minY ?? app.frame.maxY
            if element.exists && element.isHittable && element.frame.minY >= top + 4 && element.frame.maxY <= bottom - 4 { return }
            let down = element.exists && element.frame.minY < top
            let mid = (top + bottom) / 2
            let origin = app.coordinate(withNormalizedOffset: .zero)
            origin.withOffset(CGVector(dx: app.frame.width - 8, dy: mid + (down ? -80 : 80)))
                .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: app.frame.width - 8, dy: mid + (down ? 80 : -80))))
        }
        capture(app, "menu-unreachable")
        XCTFail("Expected real control must be fully visible above the tab bar")
    }

    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let picture = XCTAttachment(screenshot: app.screenshot())
        picture.name = name; picture.lifetime = .keepAlways; add(picture)
    }
}
