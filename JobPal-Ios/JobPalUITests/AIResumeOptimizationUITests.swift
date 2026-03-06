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
            let maybeResumeElement = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '简历' AND hittable == true"))
            if maybeResumeElement.count > 0 {
                maybeResumeElement.element(boundBy: 0).tap()
                didEnterResumeManagement = true
            }
        }

        sleep(1)
        attachScreenshot("03_resume_management_or_profile")

        // FR-02 断言：若已进入简历管理页，应仅保留单入口按钮
        if didEnterResumeManagement {
            let hasOptimizeEntry = app.buttons["AI 优化已有简历"].exists || app.staticTexts["AI 优化已有简历"].exists
            let hasCreateEntry = app.buttons["AI 新建简历（从职业档案）"].exists || app.staticTexts["AI 新建简历（从职业档案）"].exists
            XCTAssertTrue(hasOptimizeEntry, "应展示 AI 优化已有简历入口")
            XCTAssertFalse(hasCreateEntry, "简历管理页不应再展示 AI 新建简历入口")
        }

        // 进入 AI 简历优化页（优先点击单按钮）
        var enteredAIPage = false
        let optimizeButton = app.buttons["AI 优化已有简历"]
        if optimizeButton.waitForExistence(timeout: 3) {
            optimizeButton.tap()
        } else if app.staticTexts["AI 优化已有简历"].exists {
            app.staticTexts["AI 优化已有简历"].tap()
        }

        sleep(1)
        enteredAIPage =
            app.navigationBars["AI 简历助手"].exists ||
            app.staticTexts["输入准备区"].exists ||
            app.staticTexts["生成策略区"].exists

        if !enteredAIPage {
            // 兜底：再尝试点击一次主按钮
            if optimizeButton.exists {
                optimizeButton.tap()
                sleep(1)
                enteredAIPage =
                    app.navigationBars["AI 简历助手"].exists ||
                    app.staticTexts["输入准备区"].exists ||
                    app.staticTexts["生成策略区"].exists
            }
        }

        XCTAssertTrue(enteredAIPage, "应能从简历管理进入 AI 简历助手页")

        if enteredAIPage {
            // FR-03 断言：AI 页内应支持模式切换
            let hasModeSwitch = app.buttons["优化已有简历"].exists || app.staticTexts["优化已有简历"].exists
            let hasCreateMode = app.buttons["从职业档案新建"].exists || app.staticTexts["从职业档案新建"].exists
            XCTAssertTrue(hasModeSwitch, "AI 页应展示“优化已有简历”模式")
            XCTAssertTrue(hasCreateMode, "AI 页应展示“从职业档案新建”模式")

            // P0 可用性断言：至少有一个“去完善”动作可见
            let hasImproveAction =
                app.staticTexts["去完善职业档案"].exists ||
                app.staticTexts["去完善求职意向"].exists ||
                app.staticTexts["去上传简历"].exists ||
                app.buttons["去完善职业档案"].exists ||
                app.buttons["去完善求职意向"].exists ||
                app.buttons["去上传简历"].exists
            XCTAssertTrue(hasImproveAction, "AI简历页应提供至少一个“去完善”快捷入口")

            // P0 可解释性断言：空态时应显示生成前提示
            let hasBlockingHint = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '生成前请先完善'")).firstMatch.exists
            XCTAssertTrue(hasBlockingHint, "AI简历页应展示生成前缺失项提示")
        }

        attachScreenshot("04_ai_resume_builder_or_current")
    }
}
