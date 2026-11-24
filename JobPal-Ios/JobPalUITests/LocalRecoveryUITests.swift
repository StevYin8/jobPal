import XCTest

final class LocalRecoveryUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        guard ProcessInfo.processInfo.environment["LOCAL_FIXTURE_CONFIRMED"] == "OWNED_DEVICE" else {
            throw NSError(domain: "LocalFixture", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Use a dedicated owned QA device and prepare the documented input files before running this plan."])
        }
    }

    @MainActor
    func testCorruptStoreExportsOriginalAndReplacementCanCancelThenRecover() throws {
        let env = ProcessInfo.processInfo.environment
        let expected = try XCTUnwrap(env["RECOVERY_EXPECTED_COMPANY"])
        XCTAssertTrue(expected.hasPrefix("备份往返-"))
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        if app.buttons["onboarding.skip"].waitForExistence(timeout: 3) { app.buttons["onboarding.skip"].tap() }
        assertProtected(app)
        capture(app, "recovery-original-corruption-protected")
        app.buttons["tracker.backup.raw"].tap()
        XCTAssertTrue(app.textFields["DOCPicker.filenameTextField"].waitForExistence(timeout: 10))
        capture(app, "recovery-raw-export-before-cancel")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.09))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)))
        assertProtected(app)
        XCTAssertFalse(app.alerts.firstMatch.exists, "Cancelling raw export must not report a saved file")

        importFile(app, name: "Recovery-QA-Invalid")
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 10), "The actual malformed JSON must be rejected")
        capture(app, "recovery-invalid-file-feedback")
        closeAlert(app)
        assertProtected(app)
        importFile(app, name: "Recovery-QA-Valid")
        let restore = app.buttons["tracker.backup.restore"]
        XCTAssertTrue(restore.waitForExistence(timeout: 10))
        capture(app, "recovery-valid-replacement-preview")
        restore.tap()
        let replace = app.buttons["确认替换并恢复"]
        XCTAssertTrue(replace.waitForExistence(timeout: 5))
        capture(app, "recovery-replacement-before-cancel")
        let cancel = app.buttons.matching(identifier: "取消").allElementsBoundByIndex.last(where: { $0.isHittable })
        if let cancel { cancel.tap() }
        else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.85)).tap() }
        XCTAssertTrue(replace.waitForNonExistence(timeout: 5))
        XCTAssertTrue(restore.exists)
        app.navigationBars.buttons["取消"].firstMatch.tap()
        XCTAssertTrue(restore.waitForNonExistence(timeout: 5))
        assertProtected(app)

        // Export after cancelling replacement: host-side verification checks
        // the actual saved file still contains the original malformed bytes.
        app.buttons["tracker.backup.raw"].tap()
        let filename = app.textFields["DOCPicker.filenameTextField"]
        XCTAssertTrue(filename.waitForExistence(timeout: 10))
        capture(app, "recovery-raw-native-default-filename")
        let save = app.buttons.matching(NSPredicate(format: "label IN %@", ["保存", "Save"])).firstMatch
        XCTAssertTrue(save.isEnabled); capture(app, "recovery-raw-original-before-real-save"); save.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "备份已保存到你选择的位置。")).firstMatch.waitForExistence(timeout: 10))
        closeAlert(app)
        assertProtected(app)

        importFile(app, name: "Recovery-QA-Valid")
        XCTAssertTrue(restore.waitForExistence(timeout: 10)); restore.tap()
        XCTAssertTrue(replace.waitForExistence(timeout: 5))
        capture(app, "recovery-replacement-before-real-confirmation")
        replace.tap()
        XCTAssertTrue(app.buttons["tracker.backup.raw"].waitForNonExistence(timeout: 15), "Recovery cover must dismiss only after actual restore")
        if app.buttons["tracker.backup.alert.close"].exists { closeAlert(app) }
        let home = app.trackerTab("house.fill")
        XCTAssertTrue(home.waitForExistence(timeout: 8)); home.tap()
        XCTAssertTrue(app.staticTexts[expected].firstMatch.waitForExistence(timeout: 8))
        capture(app, "recovery-restored-record-visible")
        app.terminate(); app.launch()
        XCTAssertTrue(home.waitForExistence(timeout: 8)); home.tap()
        XCTAssertTrue(app.staticTexts[expected].firstMatch.waitForExistence(timeout: 8))
        XCTAssertFalse(app.staticTexts["部分本地记录无法读取"].exists)
        capture(app, "recovery-restored-after-relaunch")
    }

    @MainActor
    func testReadableReplacementCancelKeepsExtraThenConfirmedRestoreReplacesIt() throws {
        let expected = try XCTUnwrap(ProcessInfo.processInfo.environment["RECOVERY_EXPECTED_COMPANY"])
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        let home = app.trackerTab("house.fill")
        XCTAssertTrue(home.waitForExistence(timeout: 8)); home.tap()
        XCTAssertTrue(app.staticTexts[expected].firstMatch.waitForExistence(timeout: 5))
        let extra = "JoJoQA-RecoveryKeep-" + String(UUID().uuidString.prefix(8))
        app.buttons["tracker.add"].tap()
        let company = app.textFields["tracker.form.company"]
        XCTAssertTrue(company.waitForExistence(timeout: 5)); company.tap(); company.typeText(extra)
        app.textFields["tracker.form.position"].tap(); app.textFields["tracker.form.position"].typeText("替换取消验证")
        app.buttons["tracker.form.save"].tap()
        XCTAssertTrue(app.buttons["tracker.form.save"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts[extra].firstMatch.exists)
        openReadableBackup(app)
        importFile(app, name: "Recovery-QA-Valid")
        selectReplacement(app)
        let restore = app.buttons["tracker.backup.restore"]
        restore.tap()
        let replace = app.buttons["确认替换并恢复"]
        XCTAssertTrue(replace.waitForExistence(timeout: 5))
        capture(app, "recovery-readable-replacement-before-cancel")
        let cancel = app.buttons.matching(identifier: "取消").allElementsBoundByIndex.last(where: { $0.isHittable })
        if let cancel { cancel.tap() }
        else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.85)).tap() }
        XCTAssertTrue(replace.waitForNonExistence(timeout: 5))
        app.navigationBars.buttons["取消"].firstMatch.tap()
        XCTAssertTrue(restore.waitForNonExistence(timeout: 5))
        home.tap()
        XCTAssertTrue(app.staticTexts[extra].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts[expected].firstMatch.exists)
        capture(app, "recovery-readable-cancel-retains-both-records")
        app.terminate(); app.launch()
        XCTAssertTrue(home.waitForExistence(timeout: 8)); home.tap()
        XCTAssertTrue(app.staticTexts[extra].firstMatch.waitForExistence(timeout: 5))
        openReadableBackup(app)
        importFile(app, name: "Recovery-QA-Valid")
        selectReplacement(app)
        restore.tap()
        XCTAssertTrue(replace.waitForExistence(timeout: 5))
        capture(app, "recovery-readable-before-real-replacement")
        replace.tap()
        let success = app.alerts.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "恢复完成：")).firstMatch
        XCTAssertTrue(success.waitForExistence(timeout: 12), "A readable-store replacement must provide actual completion feedback")
        closeAlert(app)
        home.tap()
        XCTAssertTrue(app.staticTexts[expected].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts[extra].firstMatch.exists)
        capture(app, "recovery-readable-confirmation-replaces-extra-record")
        app.terminate(); app.launch()
        XCTAssertTrue(home.waitForExistence(timeout: 8)); home.tap()
        XCTAssertTrue(app.staticTexts[expected].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts[extra].firstMatch.exists)
    }

    @MainActor
    private func openReadableBackup(_ app: XCUIApplication) {
        let profile = app.trackerTab("person.fill")
        XCTAssertTrue(profile.waitForExistence(timeout: 5)); profile.tap()
        let backup = app.buttons["tracker.profile.backup"]
        for _ in 0..<6 where !backup.isHittable { app.swipeUp() }
        XCTAssertTrue(backup.isHittable); backup.tap()
        XCTAssertTrue(app.buttons["tracker.backup.export"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["tracker.backup.export"].isEnabled)
    }

    @MainActor
    private func selectReplacement(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["tracker.backup.restore"].waitForExistence(timeout: 10))
        let mode = app.descendants(matching: .any).matching(identifier: "tracker.backup.mode").firstMatch
        XCTAssertTrue(mode.exists); XCTAssertTrue(mode.isEnabled); mode.tap()
        let replace = app.buttons["替换本机记录"]
        XCTAssertTrue(replace.waitForExistence(timeout: 5)); replace.tap()
        capture(app, "recovery-readable-replacement-mode")
    }

    @MainActor
    func testHistoricalTwoResumeLibrarySwitchesDefaultAndExportCanCancel() throws {
        let env = ProcessInfo.processInfo.environment
        let a = try XCTUnwrap(env["RECOVERY_RESUME_A"])
        let b = try XCTUnwrap(env["RECOVERY_RESUME_B"])
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        openReadableBackup(app)
        importFile(app, name: "Recovery-QA-LegacyResumes")
        let restore = app.buttons["tracker.backup.restore"]
        XCTAssertTrue(restore.waitForExistence(timeout: 10)); restore.tap()
        XCTAssertTrue(app.alerts.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "恢复完成：")).firstMatch.waitForExistence(timeout: 12))
        closeAlert(app)
        openLibrary(app)
        let first = app.buttons["tracker.resumes.preview." + a]
        let second = app.buttons["tracker.resumes.preview." + b]
        XCTAssertTrue(first.waitForExistence(timeout: 5)); XCTAssertTrue(second.exists)
        XCTAssertTrue(first.label.contains("默认") || first.staticTexts["默认"].exists)
        app.buttons["tracker.resumes.menu." + b].tap()
        let makeDefault = app.buttons["设为默认"]
        XCTAssertTrue(makeDefault.waitForExistence(timeout: 5)); makeDefault.tap()
        XCTAssertTrue(second.label.contains("默认") || second.staticTexts["默认"].exists)
        XCTAssertFalse(first.label.contains("默认") || first.staticTexts["默认"].exists)
        capture(app, "recovery-history-resume-default-switched")
        second.tap()
        let text = app.staticTexts["tracker.resumes.preview.text"]
        XCTAssertTrue(text.waitForExistence(timeout: 8)); XCTAssertTrue(text.label.contains("Resume B native content"))
        capture(app, "recovery-history-real-text-preview")
        app.buttons["tracker.resumes.preview.export"].tap()
        XCTAssertTrue(app.textFields["DOCPicker.filenameTextField"].waitForExistence(timeout: 10))
        capture(app, "recovery-history-export-before-cancel")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.09))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)))
        XCTAssertTrue(app.buttons["tracker.resumes.preview.done"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.alerts.firstMatch.exists)
        app.buttons["tracker.resumes.preview.done"].tap()
        app.terminate(); app.launch()
        openLibrary(app)
        XCTAssertTrue(second.waitForExistence(timeout: 5)); XCTAssertTrue(first.exists)
        XCTAssertTrue(second.label.contains("默认") || second.staticTexts["默认"].exists)
        XCTAssertFalse(first.label.contains("默认") || first.staticTexts["默认"].exists)
        capture(app, "recovery-history-default-after-relaunch")
    }

    @MainActor
    func testMissingResumeRejectsCorruptFileDiscardsDraftAndRestoresAttachment() throws {
        let b = try XCTUnwrap(ProcessInfo.processInfo.environment["RECOVERY_RESUME_B"])
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        openLibrary(app)
        let row = app.buttons["tracker.resumes.preview." + b]
        XCTAssertTrue(row.waitForExistence(timeout: 5)); row.tap()
        let replace = app.buttons["tracker.resumes.preview.replace"]
        XCTAssertTrue(replace.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["tracker.resumes.preview.export"].exists)
        XCTAssertTrue(app.staticTexts["简历文件不存在"].exists,
                      "Actual missing attachment feedback must appear")
        capture(app, "recovery-missing-resume-preview")
        replace.tap()
        let file = app.buttons["tracker.resumes.form.file"]
        XCTAssertTrue(file.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["tracker.resumes.form.save"].isEnabled)
        file.tap(); chooseFile(app, name: "Recovery-QA-Resume-Corrupt")
        let error = app.alerts.firstMatch
        XCTAssertTrue(error.waitForExistence(timeout: 8))
        XCTAssertTrue(error.staticTexts["文件内容无法读取。请选择可打开、未加密的 PDF，或 UTF-8 / UTF-16 文本文件。"].exists)
        capture(app, "recovery-corrupt-pdf-rejected")
        error.buttons.firstMatch.tap()
        XCTAssertFalse(app.buttons["tracker.resumes.form.save"].isEnabled)
        file.tap(); chooseFile(app, name: "Recovery-QA-Resume-Replacement")
        XCTAssertTrue(app.buttons["tracker.resumes.form.save"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["tracker.resumes.form.save"].isEnabled)
        capture(app, "recovery-missing-replacement-draft-before-cancel")
        app.buttons["tracker.resumes.form.cancel"].tap()
        let discard = app.buttons.matching(identifier: "tracker.resumes.form.discard")
        XCTAssertTrue(discard.firstMatch.waitForExistence(timeout: 5))
        discard.element(boundBy: discard.count - 1).tap()
        XCTAssertTrue(file.waitForNonExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(replace.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["tracker.resumes.preview.export"].exists)
        capture(app, "recovery-cancel-keeps-attachment-missing")
        replace.tap(); XCTAssertTrue(file.waitForExistence(timeout: 5))
        file.tap(); chooseFile(app, name: "Recovery-QA-Resume-Replacement")
        let save = app.buttons["tracker.resumes.form.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5)); XCTAssertTrue(save.isEnabled); save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 8))
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        openLibrary(app)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("默认") || row.staticTexts["默认"].exists)
        row.tap()
        let text = app.staticTexts["tracker.resumes.preview.text"]
        XCTAssertTrue(text.waitForExistence(timeout: 8))
        XCTAssertTrue(text.label.contains("Replacement resume native content"))
        XCTAssertTrue(app.buttons["tracker.resumes.preview.export"].exists)
        capture(app, "recovery-restored-resume-maximum-text-preview")
    }

    @MainActor
    func testRestoredResumeDarkMaximumTextPreview() throws {
        let b = try XCTUnwrap(ProcessInfo.processInfo.environment["RECOVERY_RESUME_B"])
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let profile = app.trackerTab("person.fill")
        XCTAssertTrue(profile.waitForExistence(timeout: 8)); profile.tap()
        let appearance = app.buttons["tracker.profile.appearance"]
        for _ in 0..<8 where !appearance.isHittable { app.swipeUp() }
        XCTAssertTrue(appearance.isHittable); appearance.tap()
        let dark = app.buttons["tracker.appearance.dark"]
        XCTAssertTrue(dark.waitForExistence(timeout: 5)); dark.tap()
        XCTAssertTrue(dark.isSelected)
        app.navigationBars.buttons["BackButton"].tap()
        openLibrary(app)
        let row = app.buttons["tracker.resumes.preview." + b]
        XCTAssertTrue(row.waitForExistence(timeout: 5)); row.tap()
        let text = app.staticTexts["tracker.resumes.preview.text"]
        XCTAssertTrue(text.waitForExistence(timeout: 8))
        XCTAssertTrue(text.label.contains("Replacement resume native content"))
        capture(app, "recovery-restored-resume-dark-maximum-text-preview")
        let done = app.buttons["tracker.resumes.preview.done"]
        XCTAssertTrue(done.isHittable); done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        XCTAssertTrue(row.exists)
    }

    @MainActor
    private func openLibrary(_ app: XCUIApplication) {
        let profile = app.trackerTab("person.fill")
        XCTAssertTrue(profile.waitForExistence(timeout: 8)); profile.tap()
        let library = app.buttons["tracker.profile.resumes"]
        for _ in 0..<4 where !library.exists {
            let back = app.navigationBars.buttons["BackButton"].firstMatch
            if back.exists && back.isHittable { back.tap() } else { break }
        }
        for _ in 0..<6 where !library.isHittable { app.swipeUp() }
        XCTAssertTrue(library.isHittable); library.tap()
        XCTAssertTrue(app.navigationBars["简历管理"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func assertProtected(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["tracker.backup.raw"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["部分本地记录无法读取"].exists)
        XCTAssertFalse(app.buttons["tracker.backup.export"].isEnabled)
        XCTAssertTrue(app.buttons["tracker.backup.raw"].isEnabled)
        XCTAssertTrue(app.buttons["tracker.backup.import"].isEnabled)
    }

    @MainActor
    private func importFile(_ app: XCUIApplication, name: String) {
        app.buttons["tracker.backup.import"].tap()
        chooseFile(app, name: name)
    }

    @MainActor
    private func chooseFile(_ app: XCUIApplication, name: String) {
        let tabs = app.tabBars["DOC.browsingModeTabBar"]
        if tabs.waitForExistence(timeout: 3) {
            let browse = tabs.buttons.matching(NSPredicate(format: "label IN %@", ["浏览", "Browse"])).firstMatch
            if browse.exists && !browse.isSelected { browse.tap() }
        }
        let local = app.cells.matching(NSPredicate(format: "identifier IN %@", ["DOC.sidebar.item.我的iPhone", "DOC.sidebar.item.On My iPhone"])).firstMatch
        if local.waitForExistence(timeout: 3) { local.tap() }
        let file = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        if !file.waitForExistence(timeout: 3) {
            let folder = app.cells.matching(NSPredicate(format: "label BEGINSWITH %@", "JobPal")).firstMatch
            if folder.exists { folder.tap() }
        }
        if !file.waitForExistence(timeout: 8) { capture(app, "recovery-native-file-picker-unresolved") }
        XCTAssertTrue(file.exists); XCTAssertTrue(file.isEnabled)
        file.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.22)).tap()
    }

    @MainActor
    private func closeAlert(_ app: XCUIApplication) {
        let choices = app.buttons.matching(identifier: "tracker.backup.alert.close")
        XCTAssertTrue(choices.firstMatch.waitForExistence(timeout: 5))
        choices.element(boundBy: choices.count - 1).tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 5))
    }

    @MainActor
    private func capture(_ app: XCUIApplication, _ name: String) {
        let image = XCTAttachment(screenshot: app.screenshot()); image.name = name; image.lifetime = .keepAlways; add(image)
        let tree = XCTAttachment(string: app.debugDescription); tree.name = name + "-hierarchy"; tree.lifetime = .keepAlways; add(tree)
    }
}
