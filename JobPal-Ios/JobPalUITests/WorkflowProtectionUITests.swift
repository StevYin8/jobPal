import XCTest

final class WorkflowProtectionUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        guard ProcessInfo.processInfo.environment["LOCAL_FIXTURE_CONFIRMED"] == "OWNED_DEVICE" else {
            throw NSError(domain: "LocalFixture", code: 1)
        }
    }

    @MainActor
    func testUnreadableWorkflowRetriesExportsRawAndRecoversThroughActualBackup() throws {
        let rawName = try XCTUnwrap(ProcessInfo.processInfo.environment["WORKFLOW_RAW_FILENAME"])
        XCTAssertTrue(rawName.hasPrefix("Workflow-QA-Raw-"))
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        openWorkflow(app)
        closeWorkflowError(app)
        let retry = app.buttons["tracker.workflow.retry"]
        let add = app.buttons["tracker.workflow.add"]
        XCTAssertTrue(retry.waitForExistence(timeout: 5)); XCTAssertFalse(add.isEnabled)
        capture(app, "workflow-protection-unreadable-disabled-add")
        retry.tap(); closeWorkflowError(app)
        XCTAssertTrue(retry.exists); XCTAssertFalse(add.isEnabled)
        let backup = app.buttons["数据备份与恢复"]
        XCTAssertTrue(backup.waitForExistence(timeout: 5)); backup.tap()
        let export = app.buttons["tracker.backup.export"]
        XCTAssertTrue(export.waitForExistence(timeout: 5)); export.tap()
        let blocked = app.alerts.staticTexts["部分本机数据无法读取。请保存原始数据副本，再用有效备份替换恢复。"]
        XCTAssertTrue(blocked.waitForExistence(timeout: 8))
        XCTAssertFalse(app.textFields["DOCPicker.filenameTextField"].exists)
        capture(app, "workflow-protection-normal-export-honestly-rejected")
        closeBackupAlert(app)
        app.buttons["tracker.backup.raw"].tap()
        let filename = app.textFields["DOCPicker.filenameTextField"]
        XCTAssertTrue(filename.waitForExistence(timeout: 10)); filename.tap()
        let previous = filename.value as? String ?? ""
        filename.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: previous.count) + rawName)
        XCTAssertTrue((filename.value as? String ?? "").contains(rawName))
        capture(app, "workflow-protection-raw-before-actual-save")
        let save = app.buttons.matching(NSPredicate(format: "label IN %@", ["保存", "Save"])).firstMatch
        XCTAssertTrue(save.isEnabled); save.tap()
        XCTAssertTrue(app.staticTexts["备份已保存到你选择的位置。"].waitForExistence(timeout: 10))
        closeBackupAlert(app)
        app.buttons["tracker.backup.import"].tap()
        selectRecoveryFile(app)
        let restore = app.buttons["tracker.backup.restore"]
        XCTAssertTrue(restore.waitForExistence(timeout: 10))
        capture(app, "workflow-protection-valid-backup-before-real-restore")
        restore.tap()
        XCTAssertTrue(app.alerts.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "恢复完成：")).firstMatch.waitForExistence(timeout: 12))
        closeBackupAlert(app)
        capture(app, "workflow-protection-after-recovery-visible-page")
        let backupBar = app.navigationBars["数据备份与恢复"]
        if backupBar.exists {
            let back = backupBar.buttons["BackButton"].firstMatch
            if back.exists && back.isHittable { back.tap() }
        }
        if !add.exists { openWorkflow(app) }
        XCTAssertTrue(add.waitForExistence(timeout: 5)); XCTAssertTrue(add.isEnabled)
        XCTAssertFalse(retry.exists)
        capture(app, "workflow-protection-restored-readable")
        app.terminate(); app.launch(); openWorkflow(app)
        XCTAssertTrue(add.waitForExistence(timeout: 5)); XCTAssertTrue(add.isEnabled)
        XCTAssertFalse(retry.exists); XCTAssertFalse(app.alerts.firstMatch.exists)
        capture(app, "workflow-protection-readable-after-relaunch")
    }

    @MainActor
    private func openWorkflow(_ app: XCUIApplication) {
        if app.navigationBars["自定义求职流程"].exists && app.buttons["tracker.workflow.add"].exists { return }
        let profile = app.trackerTab("person.fill")
        XCTAssertTrue(profile.waitForExistence(timeout: 8)); profile.tap()
        let workflow = app.buttons["自定义求职流程"]
        for _ in 0..<8 where !workflow.isHittable { app.swipeUp() }
        XCTAssertTrue(workflow.isHittable); workflow.tap()
        XCTAssertTrue(app.navigationBars["自定义求职流程"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func closeWorkflowError(_ app: XCUIApplication) {
        let error = app.alerts.staticTexts["本机流程配置暂时无法读取。原数据已保留，请重试读取，或到备份与恢复导出原始数据后恢复。"]
        XCTAssertTrue(error.waitForExistence(timeout: 5))
        app.alerts.buttons["确定"].firstMatch.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 5))
    }

    @MainActor
    private func closeBackupAlert(_ app: XCUIApplication) {
        let buttons = app.buttons.matching(identifier: "tracker.backup.alert.close")
        XCTAssertTrue(buttons.firstMatch.waitForExistence(timeout: 5))
        buttons.element(boundBy: buttons.count - 1).tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 5))
    }

    @MainActor
    private func selectRecoveryFile(_ app: XCUIApplication) {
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
        let cell = app.cells.matching(NSPredicate(format: "label BEGINSWITH %@", "Workflow-QA-Recovery")).firstMatch
        for _ in 0..<10 where !cell.isHittable { app.swipeUp() }
        XCTAssertTrue(cell.waitForExistence(timeout: 8)); XCTAssertTrue(cell.isEnabled); XCTAssertTrue(cell.isHittable)
        cell.images.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    @MainActor
    private func capture(_ app: XCUIApplication, _ name: String) {
        let image = XCTAttachment(screenshot: app.screenshot()); image.name = name; image.lifetime = .keepAlways; add(image)
        let tree = XCTAttachment(string: app.debugDescription); tree.name = name + "-hierarchy"; tree.lifetime = .keepAlways; add(tree)
    }
}
