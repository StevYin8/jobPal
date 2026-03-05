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
            // 兜底：尝试点击包含“简历”字样元素
            let maybeResumeElement = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '简历'"))
            if maybeResumeElement.count > 0 {
                maybeResumeElement.element(boundBy: 0).tap()
                didEnterResumeManagement = true
            }
        }

        sleep(1)
        attachScreenshot("03_resume_management_or_profile")

        // 尝试进入 AI 简历优化页
        let aiEntryCandidates = [
            app.buttons["AI 制作/优化简历"],
            app.staticTexts["AI 制作/优化简历"],
            app.buttons["AI 简历助手"],
            app.staticTexts["AI 简历助手"],
            app.buttons["生成优化简历"],
            app.staticTexts["生成优化简历"]
        ]

        for entry in aiEntryCandidates where entry.exists {
            entry.tap()
            break
        }

        sleep(1)
        attachScreenshot("04_ai_resume_builder_or_current")
    }
}
