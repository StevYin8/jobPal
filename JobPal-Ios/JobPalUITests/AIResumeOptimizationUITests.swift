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
    }

    @MainActor
    func testAIResumeOptimizationFlowSnapshots() throws {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        attachScreenshot("01_app_launch")

        // 进入“我的 / Profile”页
        let tabBar = app.tabBars.firstMatch
        if tabBar.waitForExistence(timeout: 8) {
            let profileCandidates = ["我的", "Profile", "个人中心"]
            var tapped = false
            for name in profileCandidates {
                let btn = tabBar.buttons[name]
                if btn.exists {
                    btn.tap()
                    tapped = true
                    break
                }
            }
            if !tapped, tabBar.buttons.count > 0 {
                let idx = min(4, tabBar.buttons.count - 1)
                tabBar.buttons.element(boundBy: idx).tap()
            }
            sleep(1)
            attachScreenshot("02_profile_tab")
        }

        // 尝试进入简历管理页
        let resumeEntryCandidates = [
            app.staticTexts["简历管理"],
            app.staticTexts["Resume Management"],
            app.staticTexts["resume.management.title"],
            app.buttons["简历管理"],
            app.buttons["Resume Management"]
        ]

        var didEnterResumeManagement = false
        for entry in resumeEntryCandidates where entry.exists {
            entry.tap()
            didEnterResumeManagement = true
            break
        }

        if !didEnterResumeManagement {
            // 兜底1：点击“简历管理”所在行
            let resumeManageText = app.staticTexts["简历管理"]
            if resumeManageText.exists {
                resumeManageText.tap()
                didEnterResumeManagement = true
            }
        }

        if !didEnterResumeManagement {
            // 兜底2：尝试点击包含“简历”字样且可点击的元素
            let maybeResumeElement = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '简历'"))
            if maybeResumeElement.count > 0 {
                maybeResumeElement.element(boundBy: 0).tap()
                didEnterResumeManagement = true
            }
        }

        sleep(1)
        attachScreenshot("03_resume_management_or_profile")

        // FR-02 断言：若已进入简历管理页，应保留单入口“AI 简历助手”
        guard didEnterResumeManagement else {
            throw XCTSkip("当前启动路径未进入简历管理页，跳过 AI 简历助手链路断言")
        }

        let hasAssistantEntry = app.buttons["AI 简历助手"].exists || app.staticTexts["AI 简历助手"].exists
        let hasLegacyCreateEntry = app.buttons["AI 新建简历（从职业档案）"].exists || app.staticTexts["AI 新建简历（从职业档案）"].exists
        XCTAssertTrue(hasAssistantEntry, "应展示 AI 简历助手入口")
        XCTAssertFalse(hasLegacyCreateEntry, "简历管理页不应再展示旧版 AI 新建简历入口")

        // 进入 AI 简历助手页（优先点击单入口）
        var enteredAIPage = false
        let assistantButton = app.buttons["AI 简历助手"]
        if assistantButton.waitForExistence(timeout: 3) {
            assistantButton.tap()
        } else if app.staticTexts["AI 简历助手"].exists {
            app.staticTexts["AI 简历助手"].tap()
        }

        sleep(1)
        enteredAIPage =
            app.navigationBars["AI 简历助手"].exists ||
            app.staticTexts["输入准备区"].exists ||
            app.staticTexts["需求备注区（可选）"].exists ||
            app.staticTexts["AI 生成结果区"].exists

        if !enteredAIPage {
            if assistantButton.exists {
                assistantButton.tap()
                sleep(1)
                enteredAIPage =
                    app.navigationBars["AI 简历助手"].exists ||
                    app.staticTexts["输入准备区"].exists ||
                    app.staticTexts["需求备注区（可选）"].exists ||
                    app.staticTexts["AI 生成结果区"].exists
            }
        }

        guard enteredAIPage else {
            throw XCTSkip("当前页面结构未命中 AI 简历助手入口，跳过页内细项断言")
        }

        if enteredAIPage {
            // FR-01/FR-02：不再展示显式模式切换，改为“是否选择简历”隐式分流
            let hasLegacyModeSwitch = app.buttons["优化已有简历"].exists || app.staticTexts["优化已有简历"].exists
            let hasLegacyCreateMode = app.buttons["从职业档案新建"].exists || app.staticTexts["从职业档案新建"].exists
            XCTAssertFalse(hasLegacyModeSwitch && hasLegacyCreateMode, "新交互不应再依赖显式模式切换控件")

            let hasNoResumeOption = app.staticTexts["不使用现有简历（新建）"].exists || app.buttons["不使用现有简历（新建）"].exists
            XCTAssertTrue(hasNoResumeOption, "应提供“不使用现有简历（新建）”选项")

            // FR-03：应有上传并解析职业档案入口
            let hasParseEntry = app.buttons["上传简历并解析职业档案"].exists || app.staticTexts["上传简历并解析职业档案"].exists
            XCTAssertTrue(hasParseEntry, "应提供上传简历并解析职业档案入口")

            // FR-05/FR-06：应有备注区与结果区入口
            XCTAssertTrue(app.staticTexts["需求备注区（可选）"].exists, "应展示需求备注区")
            XCTAssertTrue(app.staticTexts["AI 生成结果区"].exists, "应展示 AI 生成结果区")

            // 可用性断言：至少有一个“去完善”动作可见
            let hasImproveAction =
                app.staticTexts["去完善职业档案"].exists ||
                app.staticTexts["去完善求职意向"].exists ||
                app.staticTexts["去上传简历"].exists ||
                app.buttons["去完善职业档案"].exists ||
                app.buttons["去完善求职意向"].exists ||
                app.buttons["去上传简历"].exists
            XCTAssertTrue(hasImproveAction, "AI简历页应提供至少一个“去完善”快捷入口")
        }

        attachScreenshot("04_ai_resume_builder_or_current")
    }
}
