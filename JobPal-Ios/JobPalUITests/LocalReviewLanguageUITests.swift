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
}
