import XCTest

final class AIChatAgentFlowUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func attachScreenshot(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        persistScreenshotIfNeeded(screenshot, named: name)
    }

    private func persistScreenshotIfNeeded(_ screenshot: XCUIScreenshot, named name: String) {
        guard let directory = ProcessInfo.processInfo.environment["JOBPAL_SHARED_ARTIFACTS_DIR"], !directory.isEmpty else {
            return
        }

        let dirURL = URL(fileURLWithPath: directory, isDirectory: true)
        try? FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
        let fileName = name.replacingOccurrences(of: " ", with: "_") + ".png"
        let targetURL = dirURL.appendingPathComponent(fileName)
        try? screenshot.pngRepresentation.write(to: targetURL)
    }

    private func tapAITab(in app: XCUIApplication) {
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 8), "应展示底部 TabBar")

        let aiCandidates = ["AI", "求职助手", "Assistant"]
        for name in aiCandidates {
            let button = tabBar.buttons[name]
            if button.exists {
                button.tap()
                return
            }
        }

        XCTAssertGreaterThan(tabBar.buttons.count, 0, "TabBar 至少应包含一个按钮")
        let fallbackIndex = min(2, tabBar.buttons.count - 1)
        tabBar.buttons.element(boundBy: fallbackIndex).tap()
    }

    @MainActor
    func testAIStageSuggestionAndResumeActionSnapshots() throws {
        let app = XCUIApplication()
        app.launchArguments += [
            "-jobpal-ui-test-mode",
            "-jobpal-ui-test-resume-flow",
            "-jobpal-ui-test-fake-result"
        ]
        app.launchEnvironment["JOBPAL_UI_TEST_MODE"] = "1"
        app.launchEnvironment["JOBPAL_UI_TEST_RESUME_FLOW"] = "1"
        app.launchEnvironment["JOBPAL_UI_TEST_FAKE_RESULT"] = "1"
        app.launchEnvironment["JOBPAL_UI_TEST_START_TAB"] = "ai"
        app.launch()

        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        attachScreenshot("01_ai_launch")

        tapAITab(in: app)

        let suggestionAppeared =
            app.staticTexts["建议你先做这两步"].waitForExistence(timeout: 8) ||
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "起步阶段")).firstMatch.waitForExistence(timeout: 8)
        XCTAssertTrue(suggestionAppeared, "AI 页应展示欢迎语后的阶段建议卡")
        attachScreenshot("02_ai_stage_suggestion")

        let optimizeButton = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "优化当前简历")).firstMatch
        XCTAssertTrue(optimizeButton.waitForExistence(timeout: 5), "阶段建议卡应提供简历动作入口")
        optimizeButton.tap()

        let confirmation = app.alerts["确认执行"]
        if confirmation.waitForExistence(timeout: 5) {
            confirmation.buttons["确认"].tap()
        }

        let enteredBuilder =
            app.navigationBars["AI 简历助手"].waitForExistence(timeout: 8) ||
            app.staticTexts["AI 生成结果区"].waitForExistence(timeout: 8) ||
            app.buttons["导出 PDF"].waitForExistence(timeout: 8)
        XCTAssertTrue(enteredBuilder, "点击建议卡后应进入 AI 简历生成/优化页")
        attachScreenshot("03_ai_resume_builder_entry")
    }
}
