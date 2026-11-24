import XCTest

final class LocalJDOrderUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        guard ProcessInfo.processInfo.environment["LOCAL_FIXTURE_CONFIRMED"] == "OWNED_DEVICE" else {
            throw NSError(domain: "LocalFixture", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Use a dedicated owned QA device and prepare the documented input files before running this plan."])
        }
    }

    @MainActor
    func testTwoRealFilesReorderSaveAndCancelPreservePersistedOrder() throws {
        let expected = try XCTUnwrap(ProcessInfo.processInfo.environment["RECOVERY_EXPECTED_COMPANY"])
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        let home = app.trackerTab("house.fill")
        XCTAssertTrue(home.waitForExistence(timeout: 8)); home.tap()
        XCTAssertTrue(app.staticTexts[expected].firstMatch.waitForExistence(timeout: 5))
        let name = "JoJoQA-JDOrder-" + String(UUID().uuidString.prefix(8))
        app.buttons["tracker.add"].tap()
        let company = app.textFields["tracker.form.company"]
        XCTAssertTrue(company.waitForExistence(timeout: 5)); company.tap(); company.typeText(name)
        app.textFields["tracker.form.position"].tap(); app.textFields["tracker.form.position"].typeText("JD ordering QA")
        let done = app.buttons["tracker.form.keyboard.done"]
        if done.exists && done.isHittable { done.tap() }
        let files = app.buttons["tracker.form.images.files"]
        scroll(app, to: files); files.tap()
        let tabs = app.tabBars["DOC.browsingModeTabBar"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        let browse = tabs.buttons.matching(NSPredicate(format: "label IN %@", ["浏览", "Browse"])).firstMatch
        if browse.exists && !browse.isSelected { browse.tap() }
        let localRoot = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH %@", "DOC.browsingRoot Source: com.apple.FileProvider.LocalStorage")).firstMatch
        if !localRoot.exists {
            let local = app.cells.matching(NSPredicate(format: "identifier IN %@", ["DOC.sidebar.item.我的iPhone", "DOC.sidebar.item.On My iPhone"])).firstMatch
            let back = app.navigationBars["FullDocumentManagerViewControllerNavigationBar"].buttons["BackButton"]
            if !local.exists && back.exists { back.tap() }
            XCTAssertTrue(local.waitForExistence(timeout: 5)); local.tap()
        }
        for stem in ["Recovery-QA-JD-A", "Recovery-QA-JD-B"] {
            let cell = app.cells.matching(NSPredicate(format: "label CONTAINS %@", stem)).firstMatch
            if !cell.waitForExistence(timeout: 8) { capture(app, "jd-native-file-selection-missing") }
            XCTAssertTrue(cell.exists); XCTAssertTrue(cell.isEnabled)
            let icon = cell.images.firstMatch
            XCTAssertTrue(icon.exists); icon.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        let open = app.buttons.matching(NSPredicate(format: "label IN %@", ["打开", "Open"])).firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 5)); XCTAssertTrue(open.isEnabled)
        capture(app, "jd-native-two-files-selected"); open.tap()
        XCTAssertTrue(app.buttons["tracker.form.image.preview.1"].waitForExistence(timeout: 8))
        let secondMenu = app.buttons["tracker.form.image.menu.1"]
        scroll(app, to: secondMenu); secondMenu.tap()
        let up = app.buttons["上移"]
        XCTAssertTrue(up.waitForExistence(timeout: 5)); up.tap()
        capture(app, "jd-two-file-order-after-up")
        app.buttons["tracker.form.save"].tap()
        XCTAssertTrue(app.buttons["tracker.form.save"].waitForNonExistence(timeout: 8))
        app.terminate(); app.launch()
        XCTAssertTrue(home.waitForExistence(timeout: 8)); home.tap()
        let row = app.staticTexts[name].firstMatch
        scroll(app, to: row); row.tap()
        let image = app.buttons["tracker.detail.jd.image.0"]
        scroll(app, to: image); image.tap()
        XCTAssertTrue(app.buttons["tracker.jd.preview.done"].waitForExistence(timeout: 5))
        capture(app, "jd-first-image-preview-after-relaunch")
        app.buttons["tracker.jd.preview.done"].tap()
        app.buttons["tracker.detail.edit"].tap()
        let firstMenu = app.buttons["tracker.form.image.menu.0"]
        scroll(app, to: firstMenu); firstMenu.tap()
        let down = app.buttons["下移"]
        XCTAssertTrue(down.waitForExistence(timeout: 5)); down.tap()
        capture(app, "jd-reordered-draft-before-discard")
        app.buttons["tracker.form.cancel"].tap()
        let discard = app.buttons.matching(identifier: "tracker.form.discard")
        XCTAssertTrue(discard.firstMatch.waitForExistence(timeout: 5)); discard.element(boundBy: discard.count - 1).tap()
        XCTAssertTrue(app.buttons["tracker.form.save"].waitForNonExistence(timeout: 5))
        app.terminate(); app.launch()
        XCTAssertTrue(home.waitForExistence(timeout: 8)); home.tap()
        scroll(app, to: row); row.tap()
        scroll(app, to: image)
        XCTAssertTrue(image.exists)
        XCTAssertTrue(app.buttons["tracker.detail.jd.image.1"].exists)
        capture(app, "jd-two-persisted-images-after-discard-and-relaunch")
    }

    @MainActor
    func testSequentialSingleFileImportsHaveDeterministicSavedAndDiscardedOrder() throws {
        let expected = try XCTUnwrap(ProcessInfo.processInfo.environment["RECOVERY_EXPECTED_COMPANY"])
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        let home = app.trackerTab("house.fill")
        XCTAssertTrue(home.waitForExistence(timeout: 8)); home.tap()
        XCTAssertTrue(app.staticTexts[expected].firstMatch.waitForExistence(timeout: 5))
        let name = "JoJoQA-JDSequential-" + String(UUID().uuidString.prefix(8))
        app.buttons["tracker.add"].tap()
        let company = app.textFields["tracker.form.company"]
        XCTAssertTrue(company.waitForExistence(timeout: 5)); company.tap(); company.typeText(name)
        app.textFields["tracker.form.position"].tap(); app.textFields["tracker.form.position"].typeText("JD ordering QA")
        let done = app.buttons["tracker.form.keyboard.done"]
        if done.exists && done.isHittable { done.tap() }
        let files = app.buttons["tracker.form.images.files"]
        for (index, stem) in ["Recovery-QA-JD-A", "Recovery-QA-JD-B"].enumerated() {
            scroll(app, to: files); files.tap()
            selectOneNativeFile(app, stem: stem)
            XCTAssertTrue(app.buttons["tracker.form.image.preview.\(index)"].waitForExistence(timeout: 8))
        }
        capture(app, "jd-controlled-initial-a-b")
        let secondMenu = app.buttons["tracker.form.image.menu.1"]
        scroll(app, to: secondMenu); secondMenu.tap()
        let up = app.buttons["上移"]
        XCTAssertTrue(up.waitForExistence(timeout: 5)); up.tap()
        capture(app, "jd-controlled-two-file-order-after-up")
        app.buttons["tracker.form.save"].tap()
        XCTAssertTrue(app.buttons["tracker.form.save"].waitForNonExistence(timeout: 8))
        app.terminate(); app.launch()
        XCTAssertTrue(home.waitForExistence(timeout: 8)); home.tap()
        let row = app.staticTexts[name].firstMatch
        scroll(app, to: row); row.tap()
        let image = app.buttons["tracker.detail.jd.image.0"]
        scroll(app, to: image); image.tap()
        XCTAssertTrue(app.buttons["tracker.jd.preview.done"].waitForExistence(timeout: 5))
        capture(app, "jd-controlled-first-image-preview-after-relaunch")
        app.buttons["tracker.jd.preview.done"].tap()
        app.buttons["tracker.detail.edit"].tap()
        let firstMenu = app.buttons["tracker.form.image.menu.0"]
        scroll(app, to: firstMenu); firstMenu.tap()
        let down = app.buttons["下移"]
        XCTAssertTrue(down.waitForExistence(timeout: 5)); down.tap()
        capture(app, "jd-controlled-reordered-draft-before-discard")
        app.buttons["tracker.form.cancel"].tap()
        let discard = app.buttons.matching(identifier: "tracker.form.discard")
        XCTAssertTrue(discard.firstMatch.waitForExistence(timeout: 5)); discard.element(boundBy: discard.count - 1).tap()
        XCTAssertTrue(app.buttons["tracker.form.save"].waitForNonExistence(timeout: 5))
        app.terminate(); app.launch()
        XCTAssertTrue(home.waitForExistence(timeout: 8)); home.tap()
        scroll(app, to: row); row.tap()
        scroll(app, to: image)
        XCTAssertTrue(image.exists)
        XCTAssertTrue(app.buttons["tracker.detail.jd.image.1"].exists)
        capture(app, "jd-controlled-two-persisted-images-after-discard-and-relaunch")
    }

    @MainActor
    private func selectOneNativeFile(_ app: XCUIApplication, stem: String) {
        let tabs = app.tabBars["DOC.browsingModeTabBar"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        let browse = tabs.buttons.matching(NSPredicate(format: "label IN %@", ["浏览", "Browse"])).firstMatch
        if browse.exists && !browse.isSelected { browse.tap() }
        let root = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH %@", "DOC.browsingRoot Source: com.apple.FileProvider.LocalStorage")).firstMatch
        if !root.exists {
            let local = app.cells.matching(NSPredicate(format: "identifier IN %@", ["DOC.sidebar.item.我的iPhone", "DOC.sidebar.item.On My iPhone"])).firstMatch
            let back = app.navigationBars["FullDocumentManagerViewControllerNavigationBar"].buttons["BackButton"]
            if !local.exists && back.exists { back.tap() }
            XCTAssertTrue(local.waitForExistence(timeout: 5)); local.tap()
        }
        let cell = app.cells.matching(NSPredicate(format: "label CONTAINS %@", stem)).firstMatch
        XCTAssertTrue(cell.waitForExistence(timeout: 8)); XCTAssertTrue(cell.isEnabled)
        cell.images.firstMatch.tap()
        let open = app.buttons.matching(NSPredicate(format: "label IN %@", ["打开", "Open"])).firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 5)); XCTAssertTrue(open.isEnabled)
        capture(app, "jd-controlled-single-native-selection-" + stem)
        open.tap()
    }

    @MainActor
    func testExistingTwoImagePreviewsAreReachable() throws {
        let name = try XCTUnwrap(ProcessInfo.processInfo.environment["JD_EXISTING_COMPANY"])
        XCTAssertTrue(name.hasPrefix("JoJoQA-JDOrder-"))
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        let home = app.trackerTab("house.fill")
        XCTAssertTrue(home.waitForExistence(timeout: 8)); home.tap()
        let row = app.staticTexts[name].firstMatch
        scroll(app, to: row); row.tap()
        for index in [1, 0] {
            let image = app.buttons["tracker.detail.jd.image.\(index)"]
            scroll(app, to: image)
            capture(app, "jd-existing-image-\(index)-before-open")
            image.tap()
            let done = app.buttons["tracker.jd.preview.done"]
            let opened = done.waitForExistence(timeout: 5)
            capture(app, "jd-existing-image-\(index)-open-result")
            XCTAssertTrue(opened, "An actual existing saved image must open its native preview")
            done.tap()
            XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        }
    }

    @MainActor
    private func scroll(_ app: XCUIApplication, to element: XCUIElement) {
        let origin = app.coordinate(withNormalizedOffset: .zero)
        for _ in 0..<35 {
            let top = app.navigationBars.allElementsBoundByIndex.last(where: { $0.isHittable })?.frame.maxY ?? 64
            let bottom = app.tabBars.allElementsBoundByIndex.first(where: { $0.isHittable })?.frame.minY ?? app.frame.maxY
            if element.exists && element.isHittable && element.frame.midY > top && element.frame.midY < bottom { return }
            let amount = min(100.0, max(30, (bottom - top) / 3))
            let mid = (top + bottom) / 2
            let down = element.exists && element.frame.minY < top
            origin.withOffset(CGVector(dx: app.frame.width - 8, dy: mid + (down ? -amount : amount)))
                .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: app.frame.width - 8, dy: mid + (down ? amount : -amount))))
        }
        capture(app, "jd-unreachable-control"); XCTFail("Expected native control not reachable")
    }

    @MainActor
    private func capture(_ app: XCUIApplication, _ name: String) {
        let image = XCTAttachment(screenshot: app.screenshot()); image.name = name; image.lifetime = .keepAlways; add(image)
        let tree = XCTAttachment(string: app.debugDescription); tree.name = name + "-hierarchy"; tree.lifetime = .keepAlways; add(tree)
    }
}
