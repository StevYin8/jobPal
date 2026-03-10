import XCTest

final class AIResumeOptimizationUITests: XCTestCase {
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

    private func tapProfileTab(in app: XCUIApplication) {
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 8), "应展示底部 TabBar")

        let profileCandidates = ["我的", "Profile", "个人中心"]
        for name in profileCandidates {
            let button = tabBar.buttons[name]
            if button.exists {
                button.tap()
                return
            }
        }

        XCTAssertGreaterThan(tabBar.buttons.count, 0, "TabBar 至少应包含一个按钮")
        let fallbackIndex = min(4, tabBar.buttons.count - 1)
        tabBar.buttons.element(boundBy: fallbackIndex).tap()
    }

    private func tapFirstExisting(_ elements: [XCUIElement], failureMessage: String) {
        for element in elements where element.waitForExistence(timeout: 3) {
            element.tap()
            return
        }
        XCTFail(failureMessage)
    }

    @MainActor
    func testAIResumeOptimizationFlowSnapshots() throws {
        let app = XCUIApplication()
        app.launchArguments += [
            "-jobpal-ui-test-mode",
            "-jobpal-ui-test-resume-flow",
            "-jobpal-ui-test-fake-result"
        ]
        app.launchEnvironment["JOBPAL_UI_TEST_MODE"] = "1"
        app.launchEnvironment["JOBPAL_UI_TEST_RESUME_FLOW"] = "1"
        app.launchEnvironment["JOBPAL_UI_TEST_FAKE_RESULT"] = "1"
        app.launchEnvironment["JOBPAL_UI_TEST_START_TAB"] = "profile"
        app.launch()

        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        attachScreenshot("01_app_launch")

        tapProfileTab(in: app)
        sleep(1)
        attachScreenshot("02_profile_tab")

        tapFirstExisting(
            [
                app.staticTexts["简历管理"],
                app.staticTexts["Resume Management"],
                app.buttons["简历管理"],
                app.buttons["Resume Management"]
            ],
            failureMessage: "应可进入简历管理页"
        )
        sleep(1)
        attachScreenshot("03_resume_management")

        XCTAssertTrue(
            app.buttons["AI 简历助手"].waitForExistence(timeout: 8) ||
            app.staticTexts["AI 简历助手"].waitForExistence(timeout: 8),
            "简历管理页应展示 AI 简历助手入口"
        )

        if app.buttons["AI 简历助手"].exists {
            app.buttons["AI 简历助手"].tap()
        } else {
            app.staticTexts["AI 简历助手"].tap()
        }

        let enteredAIPage =
            app.navigationBars["AI 简历助手"].waitForExistence(timeout: 8) ||
            app.staticTexts["输入准备区"].waitForExistence(timeout: 8) ||
            app.staticTexts["需求备注区（可选）"].waitForExistence(timeout: 8) ||
            app.staticTexts["AI 生成结果区"].waitForExistence(timeout: 8)
        XCTAssertTrue(enteredAIPage, "应进入 AI 简历助手页")
        attachScreenshot("04_ai_resume_builder")

        XCTAssertFalse(
            app.buttons["优化已有简历"].exists || app.staticTexts["优化已有简历"].exists,
            "不应再展示旧版显式模式切换"
        )
        XCTAssertTrue(app.staticTexts["不使用现有简历（新建）"].exists || app.buttons["不使用现有简历（新建）"].exists)
        XCTAssertTrue(app.staticTexts["上传简历并解析职业档案"].exists || app.buttons["上传简历并解析职业档案"].exists)
        XCTAssertTrue(app.staticTexts["需求备注区（可选）"].exists)
        XCTAssertTrue(app.staticTexts["AI 生成结果区"].exists)

        let noResumeButton = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "不使用现有简历（新建）")).firstMatch
        if noResumeButton.exists {
            noResumeButton.tap()
        } else if app.staticTexts["不使用现有简历（新建）"].exists {
            app.staticTexts["不使用现有简历（新建）"].tap()
        }

        let createModeLabel = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "当前模式：新建")).firstMatch
        XCTAssertTrue(createModeLabel.waitForExistence(timeout: 5), "选择“无”后应进入新建模式")

        let seededResumeButton = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "UI Test Resume")).firstMatch
        if seededResumeButton.waitForExistence(timeout: 5) {
            seededResumeButton.tap()
        } else {
            let seededResumeText = app.staticTexts["UI Test Resume"]
            XCTAssertTrue(seededResumeText.waitForExistence(timeout: 5), "应展示 UI Test Resume 供优化模式选择")
            seededResumeText.tap()
        }

        let optimizeModeLabel = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "当前模式：优化")).firstMatch
        XCTAssertTrue(optimizeModeLabel.waitForExistence(timeout: 5), "选择已有简历后应切换为优化模式")
        attachScreenshot("05_optimize_mode")

        let exportPDFButton = app.buttons["导出 PDF"]
        XCTAssertTrue(exportPDFButton.waitForExistence(timeout: 5), "应展示导出 PDF 按钮")
        XCTAssertTrue(exportPDFButton.isEnabled, "在测试夹具结果下导出 PDF 按钮应可用")
        exportPDFButton.tap()

        let generatedResumeRow = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "AI优化简历 - ")).firstMatch
        XCTAssertTrue(generatedResumeRow.waitForExistence(timeout: 8), "导出 PDF 后应回到简历管理页并出现新生成的简历")
        attachScreenshot("06_pdf_export_success")
    }
}
