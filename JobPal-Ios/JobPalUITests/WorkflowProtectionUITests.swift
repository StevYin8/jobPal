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
        let recoveryStem = ProcessInfo.processInfo.environment["WORKFLOW_RECOVERY_STEM"] ?? "Workflow-QA-Recovery"
        XCTAssertTrue(recoveryStem.hasPrefix("Workflow-QA-"))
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
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "备份已保存到你选择的位置。")).firstMatch.waitForExistence(timeout: 10))
        closeBackupAlert(app)
        app.buttons["tracker.backup.import"].tap()
        selectRecoveryFile(app, stem: recoveryStem)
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
    func testHistoricalWorkflowEditorExposesNativeOrderingAndCancels() throws {
        let a = try XCTUnwrap(ProcessInfo.processInfo.environment["LEGACY_WORKFLOW_A"])
        let b = try XCTUnwrap(ProcessInfo.processInfo.environment["LEGACY_WORKFLOW_B"])
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        openProfileBackup(app)
        app.buttons["tracker.backup.import"].tap()
        selectRecoveryFile(app, stem: "Workflow-QA-Legacy-Library")
        let restore = app.buttons["tracker.backup.restore"]
        XCTAssertTrue(restore.waitForExistence(timeout: 10)); restore.tap()
        XCTAssertTrue(app.alerts.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "恢复完成：")).firstMatch.waitForExistence(timeout: 12))
        closeBackupAlert(app)
        let back = app.navigationBars["数据备份与恢复"].buttons["BackButton"].firstMatch
        if back.exists && back.isHittable { back.tap() }
        openWorkflow(app)
        let first = app.buttons["tracker.workflow.row." + a]
        let second = app.buttons["tracker.workflow.row." + b]
        XCTAssertTrue(first.waitForExistence(timeout: 5)); XCTAssertTrue(second.exists)
        XCTAssertTrue(first.isEnabled); first.tap()
        let name = app.textFields["tracker.workflow.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        capture(app, "workflow-legacy-existing-editor-data-contract")
        let storedName = try XCTUnwrap(ProcessInfo.processInfo.environment["LEGACY_WORKFLOW_A_NAME"])
        XCTAssertTrue(storedName.hasPrefix("Legacy QA"))
        XCTAssertEqual(name.value as? String, storedName, "Editing an existing flow must receive its actual stored name")
        let stages = app.textFields.matching(NSPredicate(format: "identifier BEGINSWITH %@", "tracker.workflow.stage.name."))
        XCTAssertEqual(stages.count, 3)
        XCTAssertEqual(stages.allElementsBoundByIndex.map(\.identifier), try XCTUnwrap(ProcessInfo.processInfo.environment["LEGACY_WORKFLOW_A_STAGE_IDS"]).split(separator: ",").map { "tracker.workflow.stage.name." + String($0) })
        let edit = app.buttons.matching(NSPredicate(format: "label IN %@", ["编辑", "Edit"])).firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 5)); edit.tap()
        capture(app, "workflow-legacy-native-edit-mode-controls")
        app.buttons["tracker.workflow.cancel"].tap()
        XCTAssertTrue(name.waitForNonExistence(timeout: 5))
        XCTAssertTrue(first.exists); XCTAssertTrue(second.exists)
        capture(app, "workflow-legacy-editor-cancel-preserves-library")
    }

    @MainActor
    func testLegacyWorkflowCancelAndSaveRetainSelectedIdentity() throws {
        let a = try XCTUnwrap(ProcessInfo.processInfo.environment["LEGACY_WORKFLOW_A"])
        let b = try XCTUnwrap(ProcessInfo.processInfo.environment["LEGACY_WORKFLOW_B"])
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch(); openWorkflow(app)
        let first = app.buttons["tracker.workflow.row." + a]
        let second = app.buttons["tracker.workflow.row." + b]
        XCTAssertTrue(first.waitForExistence(timeout: 5)); XCTAssertTrue(second.exists)
        XCTAssertTrue(first.label.hasPrefix("Legacy QA")); first.tap()
        let name = app.textFields["tracker.workflow.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        let original = try XCTUnwrap(name.value as? String)
        XCTAssertTrue(original.hasPrefix("Legacy QA"))
        name.tap(); name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: original.count) + "Legacy QA discarded draft")
        app.buttons["tracker.workflow.cancel"].tap()
        let discard = app.buttons["放弃修改"]
        XCTAssertTrue(discard.waitForExistence(timeout: 5))
        capture(app, "workflow-legacy-modified-draft-before-discard")
        discard.tap()
        XCTAssertTrue(name.waitForNonExistence(timeout: 5))
        XCTAssertTrue(first.label.contains(original)); XCTAssertTrue(second.exists)
        first.tap(); XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertEqual(name.value as? String, original)
        let savedName = "Legacy QA saved-" + String(UUID().uuidString.prefix(6))
        name.tap(); name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: original.count) + savedName)
        let save = app.buttons["tracker.workflow.save"]
        XCTAssertTrue(save.isEnabled); save.tap()
        XCTAssertTrue(name.waitForNonExistence(timeout: 5))
        app.terminate(); app.launch(); openWorkflow(app)
        XCTAssertTrue(first.waitForExistence(timeout: 5)); XCTAssertTrue(first.label.contains(savedName))
        XCTAssertTrue(second.exists); first.tap()
        XCTAssertTrue(name.waitForExistence(timeout: 5)); XCTAssertEqual(name.value as? String, savedName)
        let expected = try XCTUnwrap(ProcessInfo.processInfo.environment["LEGACY_WORKFLOW_A_STAGE_IDS"]).split(separator: ",").map { "tracker.workflow.stage.name." + String($0) }
        let stages = app.textFields.matching(NSPredicate(format: "identifier BEGINSWITH %@", "tracker.workflow.stage.name."))
        XCTAssertEqual(stages.allElementsBoundByIndex.map(\.identifier), expected)
        capture(app, "workflow-legacy-saved-same-identity-after-relaunch")
        app.buttons["tracker.workflow.cancel"].tap()
        XCTAssertTrue(name.waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testLegacyWorkflowReordersSavedStagesAndDeletesOnlyOwnedFlow() throws {
        let a = try XCTUnwrap(ProcessInfo.processInfo.environment["LEGACY_WORKFLOW_A"])
        let b = try XCTUnwrap(ProcessInfo.processInfo.environment["LEGACY_WORKFLOW_B"])
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch(); openWorkflow(app)
        let first = app.buttons["tracker.workflow.row." + a]
        let second = app.buttons["tracker.workflow.row." + b]
        XCTAssertTrue(first.waitForExistence(timeout: 5)); XCTAssertTrue(second.exists)
        XCTAssertTrue(first.label.hasPrefix("Legacy QA")); XCTAssertTrue(second.label.hasPrefix("Legacy QA"))
        first.tap()
        let name = app.textFields["tracker.workflow.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        let savedName = try XCTUnwrap(name.value as? String)
        let stages = app.textFields.matching(NSPredicate(format: "identifier BEGINSWITH %@", "tracker.workflow.stage.name."))
        let original = stages.allElementsBoundByIndex.map(\.identifier)
        XCTAssertEqual(original.count, 3)
        let expected = [original[2], original[0], original[1]]
        let edit = app.buttons.matching(NSPredicate(format: "label IN %@", ["编辑", "Edit"])).firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 5)); edit.tap()
        let handles = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ OR label BEGINSWITH %@", "重新排序", "Reorder"))
        XCTAssertTrue(handles.firstMatch.waitForExistence(timeout: 5)); XCTAssertEqual(handles.count, 3)
        XCTAssertTrue(handles.element(boundBy: 2).isHittable); XCTAssertTrue(handles.firstMatch.isHittable)
        handles.element(boundBy: 2).press(forDuration: 0.6, thenDragTo: handles.firstMatch)
        XCTAssertEqual(stages.allElementsBoundByIndex.map(\.identifier), expected)
        capture(app, "workflow-legacy-native-reorder-draft")
        app.buttons["tracker.workflow.save"].tap()
        XCTAssertTrue(name.waitForNonExistence(timeout: 5))
        app.terminate(); app.launch(); openWorkflow(app); first.tap()
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertEqual(name.value as? String, savedName)
        XCTAssertEqual(stages.allElementsBoundByIndex.map(\.identifier), expected)
        capture(app, "workflow-legacy-reordered-stages-after-relaunch")
        app.buttons["tracker.workflow.cancel"].tap()
        XCTAssertTrue(name.waitForNonExistence(timeout: 5))
        let warning = app.staticTexts["删除这个流程？"]
        first.swipeLeft()
        let delete = app.buttons["删除"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 5)); delete.tap()
        XCTAssertTrue(warning.waitForExistence(timeout: 5))
        capture(app, "workflow-legacy-delete-before-cancel")
        let cancels = app.buttons.matching(identifier: "取消").allElementsBoundByIndex
        if let cancel = cancels.last(where: { $0.isHittable }) { cancel.tap() }
        else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.85)).tap() }
        XCTAssertTrue(warning.waitForNonExistence(timeout: 5))
        XCTAssertTrue(first.exists); XCTAssertTrue(second.exists)
        first.swipeLeft()
        XCTAssertTrue(delete.waitForExistence(timeout: 5)); delete.tap()
        XCTAssertTrue(warning.waitForExistence(timeout: 5))
        let confirmations = app.buttons.matching(identifier: "删除").allElementsBoundByIndex
        let confirm = try XCTUnwrap(confirmations.last(where: { $0.isHittable }))
        confirm.tap()
        XCTAssertTrue(first.waitForNonExistence(timeout: 5)); XCTAssertTrue(second.exists)
        app.terminate(); app.launch(); openWorkflow(app)
        XCTAssertFalse(first.exists); XCTAssertTrue(second.waitForExistence(timeout: 5))
        capture(app, "workflow-legacy-delete-keeps-other-workflow-after-relaunch")
    }

    @MainActor
    private func openProfileBackup(_ app: XCUIApplication) {
        let profile = app.trackerTab("person.fill")
        XCTAssertTrue(profile.waitForExistence(timeout: 8)); profile.tap()
        let backup = app.buttons["tracker.profile.backup"]
        for _ in 0..<5 where !backup.exists {
            let bar = app.navigationBars.allElementsBoundByIndex.last(where: { $0.isHittable })
            let back = bar?.buttons["BackButton"].firstMatch
            if let back, back.exists && back.isHittable { back.tap() } else { break }
        }
        for _ in 0..<8 where !backup.isHittable { app.swipeUp() }
        XCTAssertTrue(backup.isHittable); backup.tap()
        XCTAssertTrue(app.buttons["tracker.backup.import"].waitForExistence(timeout: 5))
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
    private func selectRecoveryFile(_ app: XCUIApplication, stem: String = "Workflow-QA-Recovery") {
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
        let cell = app.cells.matching(NSPredicate(format: "label BEGINSWITH %@", stem)).firstMatch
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
