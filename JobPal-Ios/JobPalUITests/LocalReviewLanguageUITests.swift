import XCTest

final class LocalReviewLanguageUITests: XCTestCase {
    @MainActor
    func testReviewLanguageSwitchPersistsAcrossRelaunch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        if app.buttons["onboarding.skip"].waitForExistence(timeout: 3) { app.buttons["onboarding.skip"].tap() }
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
        func languagePage() {
            let profile = app.trackerTab("person.fill")
            XCTAssertTrue(profile.waitForExistence(timeout: 5)); profile.tap()
            let entry = app.buttons["tracker.profile.language"]
            for _ in 0..<3 {
                let back = app.navigationBars.buttons["BackButton"].firstMatch
                if entry.isHittable || !back.exists { break }
                back.tap()
            }
            for _ in 0..<12 where !entry.isHittable { app.swipeUp() }
            XCTAssertTrue(entry.isHittable); entry.tap()
            XCTAssertTrue(app.buttons["tracker.language.en"].waitForExistence(timeout: 5))
        }
        func choose(_ id: String) {
            let button = app.buttons[id]
            XCTAssertTrue(button.waitForExistence(timeout: 5)); button.tap()
            // Check before any tab navigation can refresh the tab item titles.
            if id == "tracker.language.en" {
                tabTitles(["Home", "Mail", "Analytics", "Profile"], name: "tabs-english-immediately-after-switch")
            } else if id == "tracker.language.zh-Hans" {
                tabTitles(["首页", "邮件", "数据", "我的"], name: "tabs-chinese-immediately-after-switch")
            }
            // Language changes rebuild the tab navigation. Reopen the real
            // settings page before checking the saved selection.
            languagePage()
            XCTAssertTrue(app.buttons[id].isSelected)
        }
        func review(_ title: String, period: String) {
            let tab = app.trackerTab("chart.pie.fill")
            XCTAssertTrue(tab.waitForExistence(timeout: 5)); tab.tap()
            XCTAssertTrue(tab.isSelected)
            XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5))
            let picker = app.segmentedControls["tracker.review.period"]
            XCTAssertTrue(picker.buttons[period].exists); picker.buttons[period].tap()
            let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: picker.buttons[period])
            XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed)
            XCTAssertTrue(picker.buttons[period].isSelected)
        }
        func tabTitles(_ expected: [String], name: String) {
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = name; image.lifetime = .keepAlways; add(image)
            let tree = XCTAttachment(string: app.tabBars.debugDescription)
            tree.name = name + "-native-tab-labels"; tree.lifetime = .keepAlways; add(tree)
            for (identifier, title) in zip(["house.fill", "envelope.fill", "chart.pie.fill", "person.fill"], expected) {
                let tab = app.trackerTab(identifier)
                XCTAssertTrue(tab.waitForExistence(timeout: 5))
                let translated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", title), object: tab)
                XCTAssertEqual(XCTWaiter.wait(for: [translated], timeout: 5), .completed,
                               "The visible tab title must change to \(title) without relaunching")
                XCTAssertEqual(tab.label, title)
            }
        }
        languagePage()
        guard let original = ["system", "zh-Hans", "en"].map({ "tracker.language." + $0 }).first(where: { app.buttons[$0].isSelected }) else {
            XCTFail("The original language selection must be visible before changing it"); return
        }
        addTeardownBlock {
            await MainActor.run {
                if app.state == .notRunning { app.launch() }
                languagePage(); choose(original)
            }
        }
        choose("tracker.language.en")
        review("Job search review", period: "Last 30 days")
        XCTAssertFalse(app.staticTexts["求职复盘"].exists)
        let english = XCTAttachment(screenshot: app.screenshot())
        english.name = "review-language-english"; english.lifetime = .keepAlways; add(english)
        tryEnglishRecordFlow(app)
        app.terminate(); app.launch()
        tabTitles(["Home", "Mail", "Analytics", "Profile"], name: "tabs-english-after-relaunch")
        review("Job search review", period: "All time")
        languagePage(); choose("tracker.language.zh-Hans")
        review("求职复盘", period: "近30天")
        app.terminate(); app.launch()
        review("求职复盘", period: "全部")
        let chinese = XCTAttachment(screenshot: app.screenshot())
        chinese.name = "review-language-chinese-relaunched"; chinese.lifetime = .keepAlways; add(chinese)
    }

    @MainActor
    private func tryEnglishRecordFlow(_ app: XCUIApplication) {
        app.trackerTab("house.fill").tap()
        app.buttons["tracker.add"].tap()
        let company = app.textFields["tracker.form.company"]
        XCTAssertTrue(company.waitForExistence(timeout: 5))
        XCTAssertEqual(company.placeholderValue, "Enter company name")
        let position = app.textFields["tracker.form.position"]
        XCTAssertEqual(position.placeholderValue, "Enter position title")
        let progress = app.staticTexts["Application progress"]
        for _ in 0..<5 where !progress.isHittable { app.swipeUp() }
        XCTAssertTrue(progress.isHittable)
        recordScreenshot(app, name: "job-form-english-progress")
        for _ in 0..<5 where !company.isHittable { app.swipeDown() }
        let name = "JoJoQA-English-" + String(UUID().uuidString.prefix(8))
        company.tap()
        company.typeText(name)
        position.tap()
        position.typeText("Product Designer")
        app.buttons["tracker.form.save"].tap()

        let search = app.textFields["tracker.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText(name + "\n")
        app.staticTexts[name].firstMatch.tap()
        let addInterview = app.buttons["tracker.detail.addInterview"]
        for _ in 0..<8 where !addInterview.isHittable { app.swipeUp() }
        XCTAssertTrue(addInterview.isHittable)
        addInterview.tap()
        let saveInterview = app.buttons["tracker.interview.save"]
        XCTAssertTrue(saveInterview.waitForExistence(timeout: 5))
        XCTAssertTrue(saveInterview.isEnabled)
        saveInterview.tap()
        XCTAssertTrue(saveInterview.waitForNonExistence(timeout: 5))
        let interview = app.buttons["tracker.detail.interview.row"].firstMatch
        let origin = app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.55))
        let below = app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.70))
        for _ in 0..<6 where !interview.isHittable {
            origin.press(forDuration: 0.05, thenDragTo: below)
        }
        XCTAssertTrue(interview.isHittable)
        interview.tap()
        XCTAssertTrue(app.navigationBars["Interview Details"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Video Interview"].exists)
        let result = app.buttons["tracker.interview.result"]
        for _ in 0..<8 where !result.isHittable { app.swipeUp() }
        XCTAssertTrue(result.isHittable)
        result.tap()
        XCTAssertTrue(app.buttons["tracker.interview.result.choice.failure"].waitForExistence(timeout: 5))
        let explanation = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "Withdrawn applications stay withdrawn.")
        ).firstMatch
        for _ in 0..<5 where !explanation.isHittable { app.swipeUp() }
        XCTAssertTrue(explanation.isHittable)
        XCTAssertTrue(explanation.label.contains("the application rejected"))
        recordScreenshot(app, name: "interview-result-english-explanation")
        app.buttons["tracker.interview.result.cancel"].tap()
        XCTAssertTrue(app.staticTexts["tracker.interview.result.value"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["tracker.interview.result.value"].label, "No result")
        app.terminate()
        app.launch()
        app.trackerTab("house.fill").tap()
        let reloadedSearch = app.textFields["tracker.search"]
        XCTAssertTrue(reloadedSearch.waitForExistence(timeout: 5))
        reloadedSearch.tap()
        reloadedSearch.typeText(name + "\n")
        app.buttons["More actions, " + name].tap()
        app.buttons["Delete"].tap()
        let confirmations = app.alerts.buttons.matching(identifier: "tracker.record.confirm")
        XCTAssertTrue(confirmations.firstMatch.waitForExistence(timeout: 5))
        confirmations.element(boundBy: confirmations.count - 1).tap()
        XCTAssertTrue(app.staticTexts[name].firstMatch.waitForNonExistence(timeout: 5))
    }

    @MainActor
    private func recordScreenshot(_ app: XCUIApplication, name: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }
}
