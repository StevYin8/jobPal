import XCTest

final class AIResumeOptimizationUITests: XCTestCase {
    @MainActor
    func testAIResumeOptimizationFlowSnapshots() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        let skip = app.buttons["onboarding.skip"]
        if skip.waitForExistence(timeout: 3) { skip.tap() }
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 8))
        let profile = app.tabBars.buttons["person.fill"]
        XCTAssertTrue(profile.waitForExistence(timeout: 5)); profile.tap()
        if !profile.isSelected {
            profile.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        XCTAssertTrue(profile.isSelected, "简历入口检查必须先进入我的页面")
        let library = app.buttons["tracker.profile.resumes"]
        for _ in 0..<8 where !library.isHittable { app.swipeUp() }
        XCTAssertTrue(library.isHittable); library.tap()
        XCTAssertTrue(app.navigationBars["简历管理"].waitForExistence(timeout: 5))
        // This release keeps local attachments and deliberately has no AI workspace.
        // Real TXT/PDF import/export/linking is exercised by LocalTrackerFlowUITests.
        XCTAssertFalse(app.buttons["resume_management_ai_workspace_button"].exists)
        XCTAssertFalse(app.buttons["AI 简历助手"].exists)
        XCTAssertFalse(app.buttons["resume_workspace_generate_button"].exists)
        let localImport = app.buttons["tracker.resumes.add.toolbar"].exists ? app.buttons["tracker.resumes.add.toolbar"] : app.buttons["添加新简历"]
        XCTAssertTrue(localImport.waitForExistence(timeout: 5))
        localImport.tap()
        XCTAssertTrue(app.buttons["tracker.resumes.form.file"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["tracker.resumes.form.save"].isEnabled)
        app.buttons["tracker.resumes.form.cancel"].tap()
        XCTAssertTrue(app.navigationBars["简历管理"].exists)
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = "shipping-local-resume-no-ai"; image.lifetime = .keepAlways; add(image)
    }
}
