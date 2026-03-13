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
            app.buttons["resume_management_ai_workspace_button"].waitForExistence(timeout: 8) ||
            app.buttons["AI 简历助手"].waitForExistence(timeout: 8) ||
            app.staticTexts["AI 简历助手"].waitForExistence(timeout: 8),
            "简历管理页应展示 AI 简历助手入口"
        )

        if app.buttons["resume_management_ai_workspace_button"].exists {
            app.buttons["resume_management_ai_workspace_button"].tap()
        } else if app.buttons["AI 简历助手"].exists {
            app.buttons["AI 简历助手"].tap()
        } else {
            app.staticTexts["AI 简历助手"].tap()
        }

        let enteredAIPage =
            app.navigationBars["AI 简历工作台"].waitForExistence(timeout: 8) ||
            app.staticTexts["选择简历模板"].waitForExistence(timeout: 8) ||
            app.otherElements["resume_workspace_template_selection"].waitForExistence(timeout: 8)
        XCTAssertTrue(enteredAIPage, "应进入 AI 简历工作台页")
        attachScreenshot("04_resume_workspace_entry")

        XCTAssertTrue(app.staticTexts["选择简历模板"].exists)
        XCTAssertTrue(app.staticTexts["职业档案（自动读取）"].exists)
        XCTAssertTrue(app.staticTexts["求职意向（自动读取）"].exists)

        let generateButton = app.buttons["resume_workspace_generate_button"]
        XCTAssertTrue(generateButton.waitForExistence(timeout: 5), "应展示生成按钮")
        generateButton.tap()

        let workspaceEditor =
            app.otherElements["resume_workspace_editor"].waitForExistence(timeout: 8) ||
            app.staticTexts["结构化编辑区"].waitForExistence(timeout: 8)
        XCTAssertTrue(workspaceEditor, "应展示结构化工作台结果")
        attachScreenshot("05_structured_workspace")

        let suggestionButton = app.buttons["resume_workspace_suggestion_button"]
        XCTAssertTrue(
            suggestionButton.waitForExistence(timeout: 5) ||
            app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "查看")).firstMatch.exists,
            "应展示建议补充项入口"
        )

        let sectionTuneButton = app.buttons["resume_workspace_summary_tune_button"]
        XCTAssertTrue(sectionTuneButton.waitForExistence(timeout: 5), "应展示编辑器内 AI 微调入口")

        let exportPDFButton = app.buttons["resume_workspace_export_pdf_button"]
        XCTAssertTrue(exportPDFButton.waitForExistence(timeout: 5), "应展示导出 PDF 按钮")
        XCTAssertTrue(exportPDFButton.isEnabled, "在测试夹具结果下导出 PDF 按钮应可用")
        exportPDFButton.tap()

        let exportAlert = app.alerts["继续导出？"]
        if exportAlert.waitForExistence(timeout: 5) {
            exportAlert.buttons["导出 PDF"].tap()
        }

        let generatedResumeRow = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "AI结构化简历 - ")).firstMatch
        XCTAssertTrue(generatedResumeRow.waitForExistence(timeout: 8), "导出 PDF 后应回到简历管理页并出现新生成的简历")
        attachScreenshot("06_pdf_export_success")
    }
}
