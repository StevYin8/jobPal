import XCTest

/// 通过真实表单保存并重启 App，验证本地记录不依赖登录与测试数据注入。
final class LocalTrackerFlowUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testOfflineProfileOpensBuyoutAndRestore() {
        let app = launchLocalApp()
        app.buttons["tracker.tab.person"].tap()
        let pro = app.buttons["tracker.profile.pro"]
        XCTAssertTrue(pro.waitForExistence(timeout: 5))
        pro.tap()
        XCTAssertTrue(app.navigationBars["JobPal Pro"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["tracker.pro.restore"].exists)
        XCTAssertTrue(app.staticTexts["不限活跃职位"].exists)
    }

    @MainActor
    func testFirstUseOpensRealAddJobForm() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-hasCompletedOnboarding", "NO"]
        app.launch()
        let add = app.buttons["tracker.onboarding.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 8))
        capture(app, name: "matched-first-use")
        add.tap()
        XCTAssertTrue(app.textFields["tracker.form.company"].waitForExistence(timeout: 5))
        app.buttons["tracker.form.cancel"].tap()
        XCTAssertTrue(app.buttons["tracker.tab.house"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testCreateRecordWithoutAccountPersistsAfterRelaunch() {
        let app = launchLocalApp()
        app.buttons["tracker.tab.house"].tap()

        let emptyAdd = app.buttons["tracker.empty.add"]
        let add = emptyAdd.waitForExistence(timeout: 2) ? emptyAdd : app.buttons["tracker.add"]
        if emptyAdd.exists { capture(app, name: "home-window-empty") }
        if !add.exists {
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.lifetime = .keepAlways
            self.add(screenshot)
            print(app.debugDescription)
        }
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()

        let company = app.textFields["tracker.form.company"]
        let position = app.textFields["tracker.form.position"]
        let save = app.buttons["tracker.form.save"]
        XCTAssertTrue(company.waitForExistence(timeout: 5))
        XCTAssertFalse(save.isEnabled)
        company.tap()
        company.typeText("   ")
        app.buttons["tracker.form.keyboard.done"].tap()
        position.tap()
        position.typeText("产品设计实习生")
        XCTAssertFalse(save.isEnabled, "必填项不能只包含空格")

        let name = "本地闭环验证-\(UUID().uuidString.prefix(6))"
        app.buttons["tracker.form.keyboard.done"].tap()
        company.tap()
        company.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + name)
        XCTAssertTrue(save.isEnabled)
        save.tap()

        searchForRecord(app, name: name)
        let record = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 5))
        capture(app, name: "home-created-record")
        app.terminate()
        app.launch()
        XCTAssertTrue(record.waitForExistence(timeout: 5), "重启后记录应仍然存在")
    }

    @MainActor
    func testLocalProfileCanBeSavedWithoutAccount() {
        let app = launchLocalApp()
        app.buttons["tracker.tab.person"].tap()
        app.buttons["tracker.profile.edit"].tap()
        let field = app.textFields["tracker.profile.name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let name = "本机同学-\(UUID().uuidString.prefix(4))"
        field.tap()
        let existing = field.value as? String ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: existing.count) + name)
        app.buttons["tracker.profile.save"].tap()
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5))
        capture(app, name: "profile-saved-locally")
        app.terminate()
        app.launch()
        app.buttons["tracker.tab.person"].tap()
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5))
    }

    @MainActor
    func testProgressNextActionAndInterviewPersistTogether() {
        let app = launchLocalApp()
        app.buttons["tracker.tab.house"].tap()
        app.buttons["tracker.add"].tap()
        let name = "面试流程-\(UUID().uuidString.prefix(6))"
        let company = app.textFields["tracker.form.company"]
        XCTAssertTrue(company.waitForExistence(timeout: 5))
        company.tap()
        company.typeText(name)
        app.textFields["tracker.form.position"].tap()
        app.textFields["tracker.form.position"].typeText("产品经理")
        app.buttons["tracker.form.save"].tap()
        searchForRecord(app, name: name)
        let record = app.staticTexts[name].firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 5))
        record.tap()

        let stage = app.buttons["tracker.detail.stage"]
        XCTAssertTrue(stage.waitForExistence(timeout: 5))
        stage.tap()
        scrollTo(app, element: app.buttons["已投递"])
        app.buttons["已投递"].tap()
        app.buttons["tracker.stage.save"].tap()
        XCTAssertTrue(app.staticTexts["已投递"].firstMatch.waitForExistence(timeout: 5))

        app.buttons["tracker.detail.nextAction"].tap()
        let next = app.textFields["tracker.next.title"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        next.tap()
        next.typeText("准备项目介绍")
        app.buttons["tracker.next.save"].tap()
        XCTAssertTrue(app.staticTexts["准备项目介绍"].waitForExistence(timeout: 5))

        let addInterview = app.buttons["tracker.detail.addInterview"]
        for _ in 0..<8 where !addInterview.isHittable { app.swipeUp() }
        XCTAssertTrue(addInterview.isHittable)
        addInterview.tap()
        let saveInterview = app.buttons["tracker.interview.save"]
        XCTAssertTrue(saveInterview.waitForExistence(timeout: 5))
        XCTAssertTrue(saveInterview.isEnabled)
        capture(app, name: "interview-native-form")
        saveInterview.tap()
        XCTAssertTrue(app.staticTexts["视频面试"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts.matching(identifier: "视频面试").count, 1)
        capture(app, name: "detail-interview-saved")
        app.staticTexts["视频面试"].firstMatch.tap()
        let editInterview = app.buttons["tracker.interview.edit"]
        XCTAssertTrue(editInterview.waitForExistence(timeout: 5))
        editInterview.tap()
        let preparation = app.textViews["tracker.interview.notes"]
        for _ in 0..<6 where !preparation.isHittable { app.swipeUp() }
        preparation.tap()
        preparation.typeText("准备两个项目案例")
        app.buttons["tracker.interview.save"].tap()
        let savedPreparation = app.staticTexts["准备两个项目案例"]
        for _ in 0..<6 where !savedPreparation.isHittable { app.swipeUp() }
        XCTAssertTrue(savedPreparation.exists)

        let recordResult = app.buttons["tracker.interview.result"]
        for _ in 0..<6 where !recordResult.isHittable { app.swipeUp() }
        recordResult.tap()
        XCTAssertTrue(app.buttons["成功"].waitForExistence(timeout: 5))
        tapInnermostButton(app, identifier: "成功")
        XCTAssertTrue(app.staticTexts["tracker.interview.result.value"].wait(for: \.label, toEqual: "成功", timeout: 5))
        let feedback = app.buttons["tracker.interview.feedback"]
        for _ in 0..<6 where !feedback.isHittable { app.swipeDown() }
        feedback.tap()
        let feedbackInput = app.textViews["tracker.interview.feedback.text"]
        XCTAssertTrue(feedbackInput.waitForExistence(timeout: 5))
        feedbackInput.tap()
        feedbackInput.typeText("下次补充方案取舍")
        app.buttons["tracker.interview.feedback.save"].tap()
        XCTAssertTrue(app.staticTexts["下次补充方案取舍"].waitForExistence(timeout: 5))
        capture(app, name: "interview-result-and-feedback")

        app.terminate()
        app.launch()
        searchForRecord(app, name: name)
        let reloaded = app.staticTexts[name].firstMatch
        for _ in 0..<6 where !reloaded.isHittable { app.swipeUp() }
        XCTAssertTrue(reloaded.isHittable)
        reloaded.tap()
        XCTAssertTrue(app.staticTexts["准备项目介绍"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["面试中"].firstMatch.exists)

        app.buttons["tracker.detail.nextAction"].tap()
        app.textFields["tracker.next.title"].tap()
        app.textFields["tracker.next.title"].typeText("未保存内容")
        app.buttons["tracker.next.cancel"].tap()
        tapInnermostButton(app, identifier: "tracker.next.confirm")
        XCTAssertTrue(app.staticTexts["准备项目介绍"].exists)
        app.buttons["tracker.detail.nextAction"].tap()
        let completed = app.switches["tracker.next.completed"]
        capture(app, name: "next-action-complete-editor")
        completed.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        XCTAssertEqual(completed.value as? String, "1", "点击开关后应立即标为完成")
        app.buttons["tracker.next.save"].tap()
        app.buttons["tracker.detail.nextAction"].tap()
        XCTAssertEqual(app.switches["tracker.next.completed"].value as? String, "1")
        app.buttons["tracker.next.delete"].tap()
        let confirm = app.buttons.matching(identifier: "tracker.next.confirm")
        XCTAssertTrue(confirm.firstMatch.waitForExistence(timeout: 5))
        confirm.element(boundBy: confirm.count - 1).tap()
        XCTAssertTrue(app.staticTexts["给自己留一个具体的小目标"].waitForExistence(timeout: 5))
        capture(app, name: "next-action-completed-and-deleted")
        app.terminate()
        app.launch()
        searchForRecord(app, name: name)
        app.staticTexts[name].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["给自己留一个具体的小目标"].waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        searchForRecord(app, name: name)
        recordRow(app, name: name).press(forDuration: 0.8)
        app.buttons["删除"].tap()
        tapAlertButton(app, identifier: "tracker.record.confirm")
    }

    @MainActor
    func testInterviewStatusArchiveRestoreAndDelete() {
        let app = launchLocalApp()
        app.buttons["tracker.tab.house"].tap()
        app.buttons["tracker.add"].tap()
        let name = "归档闭环-\(UUID().uuidString.prefix(6))"
        let company = app.textFields["tracker.form.company"]
        XCTAssertTrue(company.waitForExistence(timeout: 5))
        company.tap()
        company.typeText(name)
        app.textFields["tracker.form.position"].tap()
        app.textFields["tracker.form.position"].typeText("交互设计师")
        app.buttons["tracker.form.save"].tap()
        let search = app.textFields["tracker.search"]
        search.tap()
        search.typeText(name + "\n")
        XCTAssertTrue(app.staticTexts[name].firstMatch.waitForExistence(timeout: 5))
        app.staticTexts[name].firstMatch.tap()
        let addInterview = app.buttons["tracker.detail.addInterview"]
        for _ in 0..<8 where !addInterview.isHittable { app.swipeUp() }
        addInterview.tap()
        app.buttons["tracker.interview.save"].tap()
        app.staticTexts["视频面试"].firstMatch.tap()

        let status = app.buttons["tracker.interview.status"]
        for _ in 0..<8 where !status.isHittable { app.swipeUp() }
        status.tap()
        app.buttons["已取消"].tap()
        let statusValue = app.staticTexts["tracker.interview.status.value"]
        for _ in 0..<6 where !statusValue.isHittable { app.swipeDown() }
        XCTAssertTrue(statusValue.label.hasSuffix("已取消"), statusValue.label)
        for _ in 0..<6 where !status.isHittable { app.swipeUp() }
        status.tap()
        app.buttons["已改期"].tap()
        let location = app.textFields["tracker.interview.location"]
        XCTAssertTrue(location.waitForExistence(timeout: 5))
        for _ in 0..<5 where !location.isHittable { app.swipeUp() }
        location.tap()
        location.typeText("改期后的会议地点")
        app.buttons["tracker.interview.save"].tap()
        for _ in 0..<6 where !statusValue.isHittable { app.swipeDown() }
        XCTAssertTrue(statusValue.label.hasSuffix("已改期"), statusValue.label)
        XCTAssertTrue(app.staticTexts["改期后的会议地点"].exists)
        capture(app, name: "interview-rescheduled")
        app.terminate()
        app.launch()
        let home = app.buttons["tracker.tab.house"]
        home.tap()
        let searchReloaded = app.textFields["tracker.search"]
        searchReloaded.tap()
        searchReloaded.typeText(name + "\n")
        let more = recordRow(app, name: name)
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        more.press(forDuration: 0.8)
        app.buttons["置顶"].tap()
        more.press(forDuration: 0.8)
        XCTAssertTrue(app.buttons["取消置顶"].exists)
        app.buttons["归档"].tap()
        tapAlertButton(app, identifier: "取消")
        XCTAssertTrue(app.staticTexts[name].firstMatch.exists, "取消归档应保留首页记录")
        more.press(forDuration: 0.8)
        app.buttons["归档"].tap()
        tapAlertButton(app, identifier: "tracker.record.confirm")
        capture(app, name: "after-archive-confirm")
        let removed = NSPredicate(format: "exists == false")
        let removedExpectation = expectation(for: removed, evaluatedWith: more)
        _ = XCTWaiter.wait(for: [removedExpectation], timeout: 5)
        if more.exists { capture(app, name: "archive-confirm-failed"); print(app.debugDescription) }
        XCTAssertFalse(more.exists)
        app.buttons["tracker.tab.person"].tap()
        app.buttons["tracker.profile.archive"].tap()
        let archivedMore = app.buttons["更多操作，" + name]
        XCTAssertTrue(archivedMore.waitForExistence(timeout: 5))
        capture(app, name: "archive-native-list")
        archivedMore.tap()
        app.buttons["恢复"].tap()
        tapAlertButton(app, identifier: "tracker.record.confirm")
        XCTAssertFalse(archivedMore.exists)
        app.buttons["BackButton"].tap()
        home.tap()
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        app.staticTexts[name].firstMatch.tap()
        let interview = app.staticTexts["视频面试"].firstMatch
        for _ in 0..<8 where !interview.isHittable { app.swipeUp() }
        interview.tap()
        XCTAssertTrue(app.staticTexts["改期后的会议地点"].waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        home.tap()
        app.textFields["tracker.search"].tap()
        app.textFields["tracker.search"].typeText(name + "\n")
        more.press(forDuration: 0.8)
        app.buttons["删除"].tap()
        tapAlertButton(app, identifier: "取消")
        XCTAssertTrue(more.exists, "取消删除应保留记录")
        more.press(forDuration: 0.8)
        app.buttons["删除"].tap()
        tapAlertButton(app, identifier: "tracker.record.confirm")
        XCTAssertFalse(more.exists)
        app.terminate()
        app.launch()
        app.textFields["tracker.search"].tap()
        app.textFields["tracker.search"].typeText(name + "\n")
        XCTAssertFalse(app.staticTexts[name].firstMatch.exists, "删除后重启不应恢复记录")
    }

    @MainActor
    func testIntentionSavesLocallyAndDiscardKeepsSavedVersion() {
        assertIntentionSaveAndDiscard(contentSize: nil)
    }

    @MainActor
    func testIntentionAtMaximumTextSizeSavesSalaryAndDiscardsDraft() {
        assertIntentionSaveAndDiscard(contentSize: "UICTContentSizeCategoryAccessibilityXXXL")
    }

    @MainActor
    private func assertIntentionSaveAndDiscard(contentSize: String?) {
        let app = launchLocalApp(contentSize: contentSize)
        let profileTab = app.buttons["tracker.tab.person"]
        profileTab.tap()
        app.buttons["tracker.profile.intention"].tap()
        let position = app.textFields["tracker.intention.position"]
        XCTAssertTrue(position.waitForExistence(timeout: 5))
        let desired = "体验设计-\(UUID().uuidString.prefix(4))"
        scrollTo(app, element: position)
        let previousPosition = position.value as? String ?? ""
        position.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.95)).tap()
        position.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: previousPosition.count) + "   ")
        XCTAssertEqual(position.value as? String, "   ")
        XCTAssertFalse(app.buttons["tracker.intention.save"].isEnabled)
        position.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + desired)
        scrollTo(app, element: app.buttons["tracker.intention.cities"])
        app.buttons["tracker.intention.cities"].tap()
        scrollTo(app, element: app.buttons["杭州"])
        if !app.buttons["杭州"].isSelected { app.buttons["杭州"].tap() }
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts["杭州"].exists)
        let advanced = app.buttons["tracker.intention.advanced"]
        scrollTo(app, element: advanced); advanced.tap()
        let industry = app.buttons["tracker.intention.industries"]
        scrollTo(app, element: industry)
        let previousIndustries = industry.staticTexts.allElementsBoundByIndex.map(\.label)
            .filter { $0 != "期望行业" && $0 != "可选" }.flatMap { $0.components(separatedBy: "、") }
        industry.tap()
        for value in previousIndustries {
            let option = app.buttons[value]
            scrollTo(app, element: option)
            if option.isSelected { option.tap() }
        }
        let custom = app.textFields["tracker.intention.custom"]
        scrollTo(app, element: custom)
        // Repeated QA runs reuse the real saved profile and its two-industry limit.
        let previousQAOptions = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "本地验证行业-")).allElementsBoundByIndex
        for option in previousQAOptions where option.isSelected { scrollTo(app, element: option); option.tap() }
        scrollTo(app, element: custom); custom.tap()
        let customIndustry = "本地验证行业-" + String(UUID().uuidString.prefix(4))
        custom.typeText(customIndustry)
        app.buttons["tracker.intention.custom.add"].tap()
        app.navigationBars.buttons["BackButton"].tap()
        let salary = app.buttons["tracker.intention.salary.editor"]
        scrollTo(app, element: salary); salary.tap()
        let minimum = app.textFields["tracker.intention.salary.min"]
        let maximum = app.textFields["tracker.intention.salary.max"]
        scrollTo(app, element: minimum); replaceNumericInput(app, field: minimum, with: "20")
        scrollTo(app, element: maximum); replaceNumericInput(app, field: maximum, with: "10")
        XCTAssertFalse(app.buttons["tracker.intention.save"].isEnabled, "最高薪资低于最低薪资不能保存")
        replaceNumericInput(app, field: maximum, with: "30")
        capture(app, name: "intention-salary-range-valid-after-error")
        XCTAssertEqual(minimum.value as? String, "20")
        XCTAssertEqual(maximum.value as? String, "30")
        XCTAssertTrue(app.buttons["tracker.intention.save"].isEnabled, "岗位=\(position.value ?? "nil")；最低=\(minimum.value ?? "nil")；最高=\(maximum.value ?? "nil")")
        let save = app.buttons["tracker.intention.save"]
        scrollTo(app, element: save); save.tap()
        app.buttons["tracker.profile.intention"].tap()
        XCTAssertEqual(app.textFields["tracker.intention.position"].value as? String, desired)
        scrollTo(app, element: advanced); advanced.tap()
        scrollTo(app, element: industry)
        XCTAssertTrue(app.staticTexts[customIndustry].exists)
        scrollTo(app, element: salary); salary.tap()
        scrollTo(app, element: minimum)
        XCTAssertEqual((minimum.value as? String ?? "").filter(\.isNumber), "20")
        scrollTo(app, element: maximum)
        XCTAssertEqual((maximum.value as? String ?? "").filter(\.isNumber), "30")
        capture(app, name: "intention-native-form")
        // The first row is recycled offscreen on a compact display at AX XXXL.
        for _ in 0..<16 where !position.exists { app.swipeDown() }
        scrollTo(app, element: position)
        app.textFields["tracker.intention.position"].tap()
        app.textFields["tracker.intention.position"].typeText("未保存")
        app.buttons["tracker.intention.cancel"].tap()
        app.buttons["放弃修改"].tap()
        app.terminate()
        app.launch()
        profileTab.tap()
        app.buttons["tracker.profile.intention"].tap()
        XCTAssertEqual(app.textFields["tracker.intention.position"].value as? String, desired)
    }

    @MainActor
    func testAppearancePersistsAndDarkHomeRemainsUsable() {
        let app = launchLocalApp()
        let profile = app.buttons["tracker.tab.person"]
        profile.tap()
        let appearance = app.buttons["tracker.profile.appearance"]
        for _ in 0..<6 where !appearance.isHittable { app.swipeUp() }
        appearance.tap()
        app.buttons["tracker.appearance.dark"].tap()
        XCTAssertTrue(app.buttons["tracker.appearance.dark"].isSelected)
        app.buttons["BackButton"].tap()
        app.buttons["tracker.tab.house"].tap()
        XCTAssertTrue(app.buttons["tracker.add"].isHittable)
        capture(app, name: "home-dark-native")
        app.terminate()
        app.launch()
        profile.tap()
        for _ in 0..<6 where !appearance.isHittable { app.swipeUp() }
        appearance.tap()
        XCTAssertTrue(app.buttons["tracker.appearance.dark"].isSelected)
        app.buttons["tracker.appearance.system"].tap()
    }

    @MainActor
    func testAccessibilityTextProfileAndEditorRemainReachable() {
        let app = launchLocalApp(contentSize: "UICTContentSizeCategoryAccessibilityXXXL")
        app.buttons["tracker.tab.person"].tap()
        let edit = app.buttons["tracker.profile.edit"]
        for _ in 0..<6 where !edit.isHittable { app.swipeUp() }
        XCTAssertTrue(edit.isHittable)
        capture(app, name: "profile-accessibility-text")
        edit.tap()
        XCTAssertTrue(app.textFields["tracker.profile.name"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["tracker.profile.save"].isHittable)
        capture(app, name: "profile-editor-accessibility-text")
    }

    @MainActor
    func testBackupOpensNativeFilePickerAndCanCancel() {
        let app = launchLocalApp()
        app.buttons["tracker.tab.person"].tap()
        let backup = app.buttons["tracker.profile.backup"]
        for _ in 0..<6 where !backup.isHittable { app.swipeUp() }
        backup.tap()
        let export = app.buttons["tracker.backup.export"]
        XCTAssertTrue(export.waitForExistence(timeout: 5))
        export.tap()
        capture(app, name: "backup-native-file-exporter")
        cancelFilePanel(app)
        XCTAssertTrue(export.waitForExistence(timeout: 5))
        XCTAssertTrue(export.isHittable)
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }

    @MainActor
    func testBackupFileRoundTripRestoresDeletedRecord() {
        let app = launchLocalApp()
        app.buttons["tracker.tab.house"].tap()
        app.buttons["tracker.add"].tap()
        let token = String(UUID().uuidString.prefix(6))
        let name = "备份往返-" + token
        app.textFields["tracker.form.company"].tap()
        app.textFields["tracker.form.company"].typeText(name)
        app.textFields["tracker.form.position"].tap()
        app.textFields["tracker.form.position"].typeText("产品设计师")
        app.buttons["tracker.form.save"].tap()
        app.buttons["tracker.tab.person"].tap()
        let backup = app.buttons["tracker.profile.backup"]
        for _ in 0..<6 where !backup.isHittable { app.swipeUp() }
        backup.tap()
        app.buttons["tracker.backup.export"].tap()
        let filename = app.textFields["DOCPicker.filenameTextField"]
        XCTAssertTrue(filename.waitForExistence(timeout: 10))
        let uniqueFilename = "JobPal-QA-" + token
        filename.tap()
        let keyboard = app.keyboards.firstMatch
        if !keyboard.waitForExistence(timeout: 3) {
            filename.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
        }
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "文件名输入应取得键盘焦点")
        let initial = filename.value as? String ?? ""
        filename.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: initial.count) + uniqueFilename)
        let saveFile = app.buttons.matching(NSPredicate(format: "label IN %@", ["保存", "Save"])).firstMatch
        XCTAssertTrue(saveFile.isEnabled)
        capture(app, name: "backup-export-before-save")
        saveFile.tap()
        let saved = app.staticTexts["备份已保存到你选择的位置。"]
        if !saved.waitForExistence(timeout: 10) { capture(app, name: "backup-export-state"); print(app.debugDescription) }
        XCTAssertTrue(saved.exists)
        tapAlertButton(app, identifier: "tracker.backup.alert.close")
        app.buttons["BackButton"].tap()
        app.buttons["tracker.tab.house"].tap()
        searchForRecord(app, name: name)
        recordRow(app, name: name).press(forDuration: 0.8)
        app.buttons["删除"].tap()
        tapAlertButton(app, identifier: "tracker.record.confirm")
        XCTAssertFalse(app.staticTexts[name].firstMatch.exists)
        openBackup(app)
        app.buttons["tracker.backup.import"].tap()
        chooseLocalFile(app, filename: uniqueFilename + ".json", selectedPrefix: "tracker.backup.restore")
        XCTAssertTrue(app.buttons["tracker.backup.restore"].waitForExistence(timeout: 10))
        capture(app, name: "backup-review-real-file")
        app.buttons["tracker.backup.restore"].tap()
        let restored = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "恢复完成：")).firstMatch
        XCTAssertTrue(restored.waitForExistence(timeout: 10))
        tapAlertButton(app, identifier: "tracker.backup.alert.close")
        app.terminate()
        app.launch()
        app.buttons["tracker.tab.house"].tap()
        searchForRecord(app, name: name)
        XCTAssertTrue(app.staticTexts[name].firstMatch.waitForExistence(timeout: 5))
        capture(app, name: "backup-restored-after-relaunch")
        recordRow(app, name: name).press(forDuration: 0.8)
        app.buttons["删除"].tap()
        tapAlertButton(app, identifier: "tracker.record.confirm")
    }

    @MainActor
    func testCorruptStartupExportsOriginalAndRestoresThroughSystemFiles() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        let warning = app.descendants(matching: .any).matching(identifier: "tracker.backup.recovery").firstMatch
        guard warning.waitForExistence(timeout: 10) else {
            throw XCTSkip("Requires a separately snapshotted, dedicated QA simulator with an invalid savedJobs archive; no corruption is injected by the app")
        }
        let export = app.buttons["tracker.backup.export"]
        scrollTo(app, element: export); XCTAssertFalse(export.isEnabled)
        capture(app, name: "corrupt-startup-stops-normal-export")
        let raw = app.buttons["tracker.backup.raw"]
        scrollTo(app, element: raw); raw.tap()
        let filename = app.textFields["DOCPicker.filenameTextField"]
        XCTAssertTrue(filename.waitForExistence(timeout: 10))
        filename.tap()
        let name = "JobPal-Corrupt-QA-" + String(UUID().uuidString.prefix(6))
        let initial = filename.value as? String ?? ""
        filename.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: initial.count) + name)
        app.buttons.matching(NSPredicate(format: "label IN %@", ["保存", "Save"])).firstMatch.tap()
        XCTAssertTrue(app.buttons["tracker.backup.alert.close"].waitForExistence(timeout: 10))
        tapAlertButton(app, identifier: "tracker.backup.alert.close")
        let importing = app.buttons["tracker.backup.import"]
        scrollTo(app, element: importing); importing.tap()
        chooseLocalFile(app, filename: "JoJo-Legacy-Library-QA.json", selectedPrefix: "tracker.backup.restore")
        capture(app, name: "corrupt-startup-review-requires-replacement")
        app.buttons["tracker.backup.restore"].tap()
        tapInnermostButton(app, identifier: "确认替换并恢复")
        XCTAssertTrue(warning.wait(for: \.exists, toEqual: false, timeout: 10))
        app.terminate(); app.launch()
        XCTAssertFalse(warning.exists)
        app.buttons["tracker.tab.person"].tap()
        let library = app.buttons["tracker.profile.resumes"]
        returnToProfileTop(app)
        scrollTo(app, element: library); library.tap()
        XCTAssertTrue(app.staticTexts["JoJo恢复简历1"].waitForExistence(timeout: 5))
        capture(app, name: "corrupt-startup-recovery-after-relaunch")
    }

    @MainActor
    func testBackupReplacementCancelConfirmAndRawExportCancel() {
        let app = launchLocalApp()
        selectTab(app, identifier: "house"); app.buttons["tracker.add"].tap()
        let name = "替换保护-\(UUID().uuidString.prefix(6))"
        let company = app.textFields["tracker.form.company"]
        XCTAssertTrue(company.waitForExistence(timeout: 5)); company.tap(); company.typeText(name)
        app.textFields["tracker.form.position"].tap(); app.textFields["tracker.form.position"].typeText("设计师")
        app.buttons["tracker.form.save"].tap()
        openBackup(app)
        let raw = app.buttons["tracker.backup.raw"]
        scrollTo(app, element: raw); raw.tap()
        cancelFilePanel(app)
        XCTAssertFalse(app.alerts.firstMatch.exists, "取消导出不能显示保存成功")
        app.buttons["tracker.backup.import"].tap()
        chooseLocalFile(app, filename: "JoJo-Broken-Backup-QA.json", selectedPrefix: "tracker.backup.alert.close")
        XCTAssertTrue(app.alerts.firstMatch.exists)
        capture(app, name: "backup-corrupt-file-rejected")
        tapAlertButton(app, identifier: "tracker.backup.alert.close")
        app.buttons["tracker.backup.import"].tap()
        chooseLocalFile(app, filename: "JoJo-Legacy-Library-QA.json", selectedPrefix: "tracker.backup.restore")
        app.buttons["tracker.backup.mode"].tap(); app.buttons["替换本机记录"].tap()
        app.buttons["tracker.backup.restore"].tap()
        XCTAssertTrue(app.buttons["确认替换并恢复"].waitForExistence(timeout: 5))
        capture(app, name: "backup-replacement-explicit-confirmation")
        cancelSystemConfirmation(app)
        XCTAssertTrue(app.buttons["tracker.backup.restore"].exists)
        app.buttons["tracker.backup.review.cancel"].tap()
        app.buttons["BackButton"].tap()
        app.buttons["tracker.tab.house"].tap()
        searchForRecord(app, name: name)
        XCTAssertTrue(app.staticTexts[name].firstMatch.waitForExistence(timeout: 5), "取消替换保留当前记录")
        openBackup(app)
        app.buttons["tracker.backup.import"].tap()
        chooseLocalFile(app, filename: "JoJo-Legacy-Library-QA.json", selectedPrefix: "tracker.backup.restore")
        app.buttons["tracker.backup.mode"].tap(); app.buttons["替换本机记录"].tap()
        app.buttons["tracker.backup.restore"].tap(); tapInnermostButton(app, identifier: "确认替换并恢复")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "恢复完成：")).firstMatch.waitForExistence(timeout: 10))
        tapAlertButton(app, identifier: "tracker.backup.alert.close")
        app.terminate(); app.launch()
        app.buttons["tracker.tab.house"].tap()
        XCTAssertFalse(app.staticTexts[name].exists)
        app.buttons["tracker.tab.person"].tap(); app.buttons["tracker.profile.resumes"].tap()
        XCTAssertTrue(app.staticTexts["JoJo恢复简历1"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["JoJo恢复简历2"].exists)
        capture(app, name: "backup-restored-library-after-relaunch")
    }

    @MainActor
    func testRestoredResumeDefaultMissingRecoveryCorruptInputAndExportCancel() {
        let app = launchLocalApp(contentSize: "UICTContentSizeCategoryAccessibilityXXXL")
        openBackup(app)
        app.buttons["tracker.backup.import"].tap()
        chooseLocalFile(app, filename: "JoJo-Legacy-Library-QA.json", selectedPrefix: "tracker.backup.restore")
        let mode = app.buttons["tracker.backup.mode"]
        scrollTo(app, element: mode); mode.tap(); app.buttons["替换本机记录"].tap()
        app.buttons["tracker.backup.restore"].tap()
        tapInnermostButton(app, identifier: "确认替换并恢复")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "恢复完成：")).firstMatch.waitForExistence(timeout: 10))
        tapAlertButton(app, identifier: "tracker.backup.alert.close")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let appearance = app.buttons["tracker.profile.appearance"]
        scrollTo(app, element: appearance); appearance.tap(); app.buttons["tracker.appearance.dark"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let library = app.buttons["tracker.profile.resumes"]
        returnToProfileTop(app)
        scrollTo(app, element: library); library.tap()
        let second = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "tracker.resumes.menu.", "JoJo恢复简历2")).firstMatch
        scrollTo(app, element: second); second.tap(); app.buttons["设为默认"].tap()
        app.terminate(); app.launch(); app.buttons["tracker.tab.person"].tap()
        returnToProfileTop(app)
        scrollTo(app, element: library); library.tap()
        scrollTo(app, element: second); second.tap()
        XCTAssertFalse(app.buttons["设为默认"].exists, "默认简历重启后保留")
        app.buttons["预览"].tap()
        let text = app.staticTexts["tracker.resumes.preview.text"]
        XCTAssertTrue(text.waitForExistence(timeout: 5)); XCTAssertTrue(text.label.contains("JoJo restored resume 2"))
        capture(app, name: "resume-populated-dark-maximum-text-preview")
        app.buttons["tracker.resumes.preview.export"].tap()
        cancelFilePanel(app)
        XCTAssertFalse(app.alerts.firstMatch.exists)
        app.buttons["tracker.resumes.preview.done"].tap()
        let missing = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "tracker.resumes.preview.", "JoJo恢复简历3")).firstMatch
        scrollTo(app, element: missing); missing.tap()
        let replace = app.buttons["tracker.resumes.preview.replace"]
        XCTAssertTrue(replace.waitForExistence(timeout: 5))
        capture(app, name: "resume-missing-attachment-recovery")
        replace.tap()
        let choose = app.buttons["tracker.resumes.form.file"]
        scrollTo(app, element: choose); choose.tap()
        chooseLocalFile(app, filename: "JoJo-Broken-Resume-QA.pdf", selectedPrefix: "tracker.resumes.form.alert.close")
        capture(app, name: "resume-corrupt-pdf-rejected")
        tapAlertButton(app, identifier: "tracker.resumes.form.alert.close")
        XCTAssertFalse(app.buttons["tracker.resumes.form.save"].isEnabled)
        scrollTo(app, element: choose); choose.tap()
        chooseLocalFile(app, filename: "JoJo-Resume-QA.txt")
        app.buttons["tracker.resumes.form.save"].tap()
        scrollTo(app, element: missing); missing.tap()
        XCTAssertTrue(text.waitForExistence(timeout: 5)); XCTAssertTrue(text.label.contains("JoJo Resume QA"))
        capture(app, name: "resume-missing-attachment-recovered")
        app.buttons["tracker.resumes.preview.done"].tap()
    }

    @MainActor
    func testWorkflowRestoredHistoryCanBeEditedDiscardedAndDeletedWithoutUnlockingPro() {
        let app = launchLocalApp()
        openBackup(app); app.buttons["tracker.backup.import"].tap()
        chooseLocalFile(app, filename: "JoJo-Legacy-Library-QA.json", selectedPrefix: "tracker.backup.restore")
        app.buttons["tracker.backup.restore"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "恢复完成：")).firstMatch.waitForExistence(timeout: 10))
        tapAlertButton(app, identifier: "tracker.backup.alert.close")
        app.navigationBars.buttons["BackButton"].tap()
        let workflows = app.buttons["tracker.profile.workflows"]
        scrollTo(app, element: workflows); workflows.tap()
        let existing = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "tracker.workflow.edit.", "JoJo恢复流程")).firstMatch
        XCTAssertTrue(existing.waitForExistence(timeout: 5)); existing.tap()
        let name = app.textFields["tracker.workflow.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5)); replaceInput(name, with: "尚未保存的流程名称")
        app.buttons["tracker.workflow.cancel"].tap(); tapInnermostButton(app, identifier: "tracker.workflow.discard")
        XCTAssertTrue(existing.waitForExistence(timeout: 5)); existing.tap()
        XCTAssertEqual(name.value as? String, "JoJo恢复流程")
        replaceInput(name, with: "JoJo恢复流程-已修改")
        app.buttons["tracker.workflow.stage.add"].tap()
        XCTAssertFalse(app.buttons["tracker.workflow.save"].isEnabled)
        let fields = app.textFields.matching(NSPredicate(format: "identifier BEGINSWITH %@", "tracker.workflow.stage.name."))
        let newStage = fields.element(boundBy: fields.count - 1)
        scrollTo(app, element: newStage); newStage.tap()
        newStage.typeText("跟进结果")
        app.buttons["tracker.workflow.save"].tap()
        app.terminate(); app.launch(); app.buttons["tracker.tab.person"].tap()
        scrollTo(app, element: workflows); workflows.tap()
        let saved = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "tracker.workflow.edit.", "JoJo恢复流程-已修改")).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 5)); XCTAssertTrue(saved.label.contains("跟进结果"))
        capture(app, name: "workflow-edited-after-relaunch")
        saved.swipeLeft(); app.buttons["删除"].tap()
        tapAlertButton(app, identifier: "取消")
        XCTAssertTrue(saved.exists)
        saved.swipeLeft(); app.buttons["删除"].tap(); tapAlertButton(app, identifier: "删除")
        XCTAssertFalse(saved.exists)
        app.buttons["tracker.workflow.add"].tap()
        let close = app.buttons["tracker.workflow.upgrade.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        capture(app, name: "workflow-free-limit-upgrade-has-close")
        close.tap(); XCTAssertTrue(app.buttons["tracker.workflow.add"].exists)
    }

    @MainActor
    private func returnToProfileTop(_ app: XCUIApplication) {
        let edit = app.buttons["tracker.profile.edit"]
        for _ in 0..<10 {
            if edit.exists, edit.isHittable, edit.frame.midY < app.otherElements["tracker.tabs"].frame.minY { return }
            app.swipeDown()
        }
    }

    @MainActor
    private func openBackup(_ app: XCUIApplication) {
        app.buttons["tracker.tab.person"].tap()
        let backup = app.buttons["tracker.profile.backup"]
        if !backup.exists, app.navigationBars.buttons["BackButton"].exists { app.navigationBars.buttons["BackButton"].tap() }
        scrollTo(app, element: backup); backup.tap()
        scrollTo(app, element: app.buttons["tracker.backup.import"])
        XCTAssertTrue(app.buttons["tracker.backup.import"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testJobFormJDTextImagesDiscardAndReload() {
        let app = launchLocalApp()
        app.buttons["tracker.tab.house"].tap()
        app.buttons["tracker.add"].tap()
        let token = String(UUID().uuidString.prefix(6))
        let name = "JD闭环-" + token
        app.textFields["tracker.form.company"].tap()
        app.textFields["tracker.form.company"].typeText(name)
        app.textFields["tracker.form.position"].tap()
        app.textFields["tracker.form.position"].typeText("产品设计师")
        app.buttons["tracker.form.keyboard.done"].tap()
        let url = app.textFields["tracker.form.url"]
        scrollTo(app, element: url)
        url.tap(); url.typeText("javascript:alert(1)")
        XCTAssertFalse(app.buttons["tracker.form.save"].isEnabled)
        replaceInput(url, with: "careers.example.com/jobs/qa")
        XCTAssertTrue(app.buttons["tracker.form.save"].isEnabled)
        app.buttons["tracker.form.keyboard.done"].tap()
        let jd = app.buttons["tracker.form.jd.text"]
        scrollTo(app, element: jd); jd.tap()
        let editor = app.textViews["tracker.form.jd.editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        let content = "职责：设计求职体验，梳理真实用户反馈。" + token
        editor.tap(); editor.typeText(content)
        app.buttons["tracker.form.jd.done"].tap()
        let files = app.buttons["tracker.form.images.files"]
        scrollTo(app, element: files); files.tap()
        chooseLocalFile(app, filename: "JoJo-JD-QA.png", selectedPrefix: "tracker.form.image.preview.", multiple: true)
        capture(app, name: "job-native-jd-draft")
        app.buttons["tracker.form.save"].tap()
        searchForRecord(app, name: name)
        app.staticTexts[name].firstMatch.tap()
        app.buttons["tracker.detail.section.1"].tap()
        let image = app.buttons["tracker.detail.jd.image.0"]
        scrollTo(app, element: image); image.tap()
        XCTAssertTrue(app.buttons["tracker.jd.preview.done"].waitForExistence(timeout: 5))
        capture(app, name: "job-jd-image-real-preview")
        app.buttons["tracker.jd.preview.done"].tap()

        app.buttons["tracker.detail.edit"].tap()
        tapInnermostButton(app, identifier: "tracker.detail.edit.action")
        let menu = app.buttons["tracker.form.image.menu.0"]
        scrollTo(app, element: menu); menu.tap()
        app.buttons["tracker.form.image.remove"].tap()
        app.buttons["tracker.form.cancel"].tap()
        tapInnermostButton(app, identifier: "tracker.form.discard")
        XCTAssertTrue(image.waitForExistence(timeout: 5), "放弃草稿不能删除已保存的图片")
        app.terminate(); app.launch()
        app.buttons["tracker.tab.house"].tap()
        searchForRecord(app, name: name)
        app.staticTexts[name].firstMatch.tap()
        app.buttons["tracker.detail.section.1"].tap()
        scrollTo(app, element: image)
        XCTAssertTrue(image.exists)
        let text = app.staticTexts["tracker.detail.jd.text"]
        scrollTo(app, element: text)
        XCTAssertEqual(text.label, content)
        capture(app, name: "job-jd-both-preserved-after-relaunch")
        app.buttons["tracker.detail.edit"].tap()
        tapInnermostButton(app, identifier: "tracker.detail.edit.action")
        scrollTo(app, element: menu); menu.tap()
        app.buttons["tracker.form.image.remove"].tap()
        app.buttons["tracker.form.save"].tap()
        scrollTo(app, element: text)
        XCTAssertFalse(image.exists)
        XCTAssertEqual(text.label, content)
        capture(app, name: "job-jd-image-removed-text-kept")
    }

    @MainActor
    func testJobDateAndCampusTemplatePersistAtAccessibilityTextSize() {
        let app = launchLocalApp(contentSize: "UICTContentSizeCategoryAccessibilityXXXL")
        app.buttons["tracker.tab.house"].tap()
        app.buttons["tracker.add"].tap()
        let name = "窄屏长公司名称与日期校招验证-\(UUID().uuidString.prefix(6))"
        let company = app.textFields["tracker.form.company"]
        XCTAssertTrue(company.waitForExistence(timeout: 5))
        company.tap()
        if !app.keyboards.firstMatch.waitForExistence(timeout: 2) {
            company.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        }
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5)); company.typeText(name)
        app.buttons["tracker.form.keyboard.done"].tap()
        let position = app.textFields["tracker.form.position"]
        scrollTo(app, element: position); position.tap(); position.typeText("用户体验与交互设计实习生")
        app.buttons["tracker.form.keyboard.done"].tap()
        let template = app.buttons["tracker.form.template"]
        scrollTo(app, element: template); template.tap()
        app.buttons["中国校招"].tap()
        let stage = app.buttons["tracker.form.stage"]
        scrollTo(app, element: stage); stage.tap()
        app.buttons["测评/笔试"].tap()
        let includeDate = app.switches["tracker.form.date.include"]
        scrollTo(app, element: includeDate)
        XCTAssertEqual(includeDate.value as? String, "0")
        includeDate.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        XCTAssertEqual(includeDate.value as? String, "1")
        let date = app.descendants(matching: .any).matching(identifier: "tracker.form.date").firstMatch
        scrollTo(app, element: date)
        XCTAssertTrue(date.exists)
        capture(app, name: "job-date-campus-accessibility-form")
        app.buttons["tracker.form.save"].tap()
        app.terminate(); app.launch()
        app.buttons["tracker.tab.house"].tap()
        searchForRecord(app, name: name)
        let row = app.staticTexts[name].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5)); row.tap()
        app.buttons["tracker.detail.edit"].tap()
        tapInnermostButton(app, identifier: "tracker.detail.edit.action")
        scrollTo(app, element: template)
        XCTAssertTrue(template.label.contains("中国校招") || template.staticTexts["中国校招"].exists)
        scrollTo(app, element: stage)
        XCTAssertTrue(stage.label.contains("测评/笔试") || stage.staticTexts["测评/笔试"].exists)
        scrollTo(app, element: includeDate)
        XCTAssertEqual(includeDate.value as? String, "1")
        includeDate.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        XCTAssertFalse(date.exists)
        app.buttons["tracker.form.save"].tap()
        capture(app, name: "job-date-cleared-campus-saved")
    }

    @MainActor
    func testPhotosPickerImportsImageAndDiscardKeepsLibraryUnchanged() {
        let app = launchLocalApp()
        app.buttons["tracker.tab.house"].tap()
        app.buttons["tracker.add"].tap()
        importPhotoFromSystemLibrary(app)
        capture(app, name: "job-photos-imported-draft")
        app.buttons["tracker.form.cancel"].tap()
        tapInnermostButton(app, identifier: "tracker.form.discard")
        XCTAssertTrue(app.buttons["tracker.add"].waitForExistence(timeout: 5))
        app.buttons["tracker.add"].tap()
        let photos = app.buttons["tracker.form.images.photos"]
        scrollTo(app, element: photos)
        XCTAssertFalse(app.buttons["tracker.form.image.preview.0"].exists, "放弃的照片不能进入新草稿")
        app.buttons["tracker.form.cancel"].tap()
    }

    @MainActor
    private func importPhotoFromSystemLibrary(_ app: XCUIApplication, count: Int = 1) {
        let photos = app.buttons["tracker.form.images.photos"]
        scrollTo(app, element: photos)
        photos.tap()
        // Observed system identifier; label fallback supports both punctuation styles/locales.
        let tiles = app.images.matching(NSPredicate(
            format: "identifier == %@ OR label BEGINSWITH %@ OR label BEGINSWITH %@ OR label BEGINSWITH %@",
            "PXGGridLayout-Info", "照片,", "照片，", "Photo,"))
        let tile = tiles.firstMatch
        guard tile.waitForExistence(timeout: 8) else {
            capture(app, name: "job-photos-picker-state")
            XCTFail("系统照片库中需要至少一张 QA 图片")
            return
        }
        capture(app, name: "job-photos-picker-before-selection")
        XCTAssertGreaterThanOrEqual(tiles.count, count)
        for index in 0..<count {
            let selected = tiles.element(boundBy: index)
            if selected.isHittable {
                selected.tap()
            } else {
            // iOS 26.5 exposes a visible tile frame but returns {-1,-1} for its AX hit point.
            // Tap the centre of that observed frame, never a fixed screen coordinate.
            let frame = selected.frame
            XCTAssertGreaterThan(frame.width, 0)
            XCTAssertTrue(app.frame.contains(CGPoint(x: frame.midX, y: frame.midY)))
            selected.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            }
        }
        let add = app.buttons.matching(NSPredicate(format: "label IN %@", ["添加", "Add", "完成", "Done"])).firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        XCTAssertTrue(app.buttons["tracker.form.image.preview.0"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testPhotosPickerImageCanBeSavedAndPreviewedAfterRelaunch() {
        let app = launchLocalApp()
        app.buttons["tracker.tab.house"].tap()
        app.buttons["tracker.add"].tap()
        let name = "照片保存-\(UUID().uuidString.prefix(6))"
        let company = app.textFields["tracker.form.company"]
        XCTAssertTrue(company.waitForExistence(timeout: 5))
        company.tap(); company.typeText(name)
        let position = app.textFields["tracker.form.position"]
        position.tap(); position.typeText("产品设计师")
        app.buttons["tracker.form.keyboard.done"].tap()
        importPhotoFromSystemLibrary(app)
        app.buttons["tracker.form.save"].tap()
        app.terminate(); app.launch()
        app.buttons["tracker.tab.house"].tap()
        searchForRecord(app, name: name)
        let record = app.staticTexts[name].firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 5))
        record.tap()
        app.buttons["tracker.detail.section.1"].tap()
        let image = app.buttons["tracker.detail.jd.image.0"]
        scrollTo(app, element: image); image.tap()
        XCTAssertTrue(app.buttons["tracker.jd.preview.done"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["tracker.jd.preview.image"].firstMatch.exists)
        capture(app, name: "job-photos-saved-preview-after-relaunch")
        app.buttons["tracker.jd.preview.done"].tap()
    }

    @MainActor
    func testCleanupAbandonedBackupQARecordsThroughConfirmedDelete() {
        let app = launchLocalApp()
        searchForRecord(app, name: "备份往返-")
        let menus = recordRows(app, containing: "备份往返-")
        for _ in 0..<20 {
            guard menus.firstMatch.exists else { break }
            scrollTo(app, element: menus.firstMatch); menus.firstMatch.press(forDuration: 0.8)
            app.buttons["删除"].tap(); tapAlertButton(app, identifier: "tracker.record.confirm")
        }
        XCTAssertFalse(menus.firstMatch.exists)
    }

    @MainActor
    func testCleanupCalendarQARecordsThroughConfirmedDelete() {
        let app = launchLocalApp()
        searchForRecord(app, name: "日历验收-")
        let menus = recordRows(app, containing: "日历验收-")
        for _ in 0..<20 {
            guard menus.firstMatch.exists else { break }
            scrollTo(app, element: menus.firstMatch); menus.firstMatch.press(forDuration: 0.8)
            app.buttons["删除"].tap(); tapAlertButton(app, identifier: "tracker.record.confirm")
        }
        XCTAssertFalse(menus.firstMatch.exists)
    }

    @MainActor
    func testCalendarDeniedOffersRealSettingsAndKeepsInterview() {
        let app = launchLocalApp()
        _ = createCalendarInterview(app)
        app.buttons["tracker.interview.calendar"].tap()
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let deny = system.alerts.buttons.matching(NSPredicate(format: "label IN %@", ["不允许", "Don't Allow"])).firstMatch
        guard deny.waitForExistence(timeout: 8) else {
            capture(app, name: "calendar-permission-denial-state")
            print(system.debugDescription)
            XCTFail("此项需在专用 QA 设备重置日历权限后运行")
            return
        }
        deny.tap()
        let settings = app.buttons["tracker.interview.calendar.settings"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        capture(app, name: "calendar-denied-recovery")
        tapAlertButton(app, identifier: "tracker.interview.calendar.settings")
        let preferences = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        XCTAssertTrue(preferences.wait(for: .runningForeground, timeout: 8))
        app.activate()
        XCTAssertTrue(app.buttons["tracker.interview.calendar"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["tracker.interview.edit"].exists)
    }

    @MainActor
    func testCalendarEditorCancelSaveDuplicateAndInterviewDeletion() {
        let app = launchLocalApp()
        let name = createCalendarInterview(app)
        app.buttons["tracker.interview.calendar"].tap()
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        if system.alerts.firstMatch.waitForExistence(timeout: 3) {
            capture(app, name: "calendar-system-permission")
            let allow = system.alerts.buttons.matching(NSPredicate(format:
                "label IN %@", ["允许", "允许添加日程", "Allow", "Allow Adding Events"])).firstMatch
            guard allow.waitForExistence(timeout: 5) else { print(system.debugDescription); XCTFail("找不到系统日历授权操作"); return }
            allow.tap()
        }
        let nativeCancel = app.buttons.matching(NSPredicate(format: "label IN %@", ["取消", "Cancel"])).firstMatch
        let editorReady = nativeCancel.waitForExistence(timeout: 30)
        capture(app, name: "calendar-native-editor-before-cancel")
        XCTAssertTrue(editorReady)
        nativeCancel.tap()
        // EventKit 会确认放弃预填好的新日程，只有确认后才回到 App。
        let discard = app.buttons.matching(NSPredicate(format: "label IN %@", ["放弃更改", "Discard Changes"])).firstMatch
        if discard.waitForExistence(timeout: 3) { discard.tap() }
        XCTAssertTrue(app.buttons["tracker.interview.calendar"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["tracker.interview.calendar"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        app.buttons["tracker.interview.calendar"].tap()
        let nativeSave = app.buttons["add-button"]
        XCTAssertTrue(nativeSave.waitForExistence(timeout: 30), "取消系统编辑器后不能标记已添加或出现重复确认")
        nativeSave.tap()
        XCTAssertTrue(app.alerts.staticTexts["已保存到系统日历。"].waitForExistence(timeout: 5))
        tapAlertButton(app, identifier: "完成")
        app.buttons["tracker.interview.calendar"].tap()
        XCTAssertTrue(app.buttons["另外添加一份"].waitForExistence(timeout: 5))
        capture(app, name: "calendar-duplicate-confirmation")
        cancelSystemConfirmation(app)
        let remove = app.buttons["tracker.interview.delete"]
        scrollTo(app, element: remove); remove.tap()
        cancelSystemConfirmation(app)
        XCTAssertTrue(app.buttons["tracker.interview.edit"].exists)
        remove.tap()
        tapInnermostButton(app, identifier: "删除这场面试")
        XCTAssertTrue(app.buttons["tracker.detail.addInterview"].waitForExistence(timeout: 5))
        app.terminate(); app.launch()
        app.buttons["tracker.tab.house"].tap()
        searchForRecord(app, name: name)
        app.staticTexts[name].firstMatch.tap()
        XCTAssertFalse(app.staticTexts["视频面试"].exists)
        capture(app, name: "interview-deleted-after-calendar-copy")
    }

    @MainActor
    func testInterviewDayAndBothTimesPersistAtMaximumTextSize() throws {
        let app = launchLocalApp(contentSize: "UICTContentSizeCategoryAccessibilityXXXL")
        selectTab(app, identifier: "house")
        app.buttons["tracker.add"].tap()
        let name = "面试时间编辑-" + String(UUID().uuidString.prefix(6))
        let company = app.textFields["tracker.form.company"]
        XCTAssertTrue(company.waitForExistence(timeout: 5)); company.tap(); company.typeText(name)
        app.buttons["tracker.form.keyboard.done"].tap()
        let position = app.textFields["tracker.form.position"]
        scrollTo(app, element: position); position.tap(); position.typeText("设计师")
        app.buttons["tracker.form.save"].tap()
        searchForRecord(app, name: name); app.staticTexts[name].firstMatch.tap()
        let addInterview = app.buttons["tracker.detail.addInterview"]
        scrollTo(app, element: addInterview); addInterview.tap()
        let day = app.datePickers["tracker.interview.day"]
        scrollTo(app, element: day)
        let year = try advanceNumericWheel(day.pickerWheels.element(boundBy: 0))
        let start = app.datePickers["tracker.interview.start"]
        scrollTo(app, element: start)
        let minute = try advanceNumericWheel(start.pickerWheels.element(boundBy: start.pickerWheels.count - 1), wrap: 60, numericValueOnly: true)
        let end = app.datePickers["tracker.interview.end"]
        scrollTo(app, element: end)
        let endHour = end.pickerWheels.allElementsBoundByIndex.first { ($0.value as? String ?? "").rangeOfCharacter(from: .decimalDigits) != nil }
        let hour = try advanceNumericWheel(XCTUnwrap(endHour), numericValueOnly: true)
        capture(app, name: "interview-day-start-end-maximum-text-edited")
        XCTAssertTrue(app.buttons["tracker.interview.save"].isEnabled)
        app.buttons["tracker.interview.save"].tap()
        app.terminate(); app.launch()
        searchForRecord(app, name: name); app.staticTexts[name].firstMatch.tap()
        let interview = app.staticTexts["视频面试"].firstMatch
        scrollTo(app, element: interview); interview.tap()
        app.buttons["tracker.interview.edit"].tap()
        scrollTo(app, element: day)
        XCTAssertEqual(day.pickerWheels.element(boundBy: 0).value as? String, year)
        scrollTo(app, element: start)
        XCTAssertEqual(start.pickerWheels.element(boundBy: start.pickerWheels.count - 1).value as? String, minute)
        scrollTo(app, element: end)
        XCTAssertTrue(end.pickerWheels.allElementsBoundByIndex.contains { ($0.value as? String) == hour })
        capture(app, name: "interview-day-start-end-reloaded")
        app.buttons["tracker.interview.cancel"].tap()

        app.terminate()
        app.launch()
        let spotlight = app.buttons["tracker.home.nextInterview"]
        XCTAssertTrue(spotlight.waitForExistence(timeout: 5))
        capture(app, name: "home-window-accessibility-text")
        spotlight.tap()
        XCTAssertTrue(app.buttons["tracker.interview.edit"].waitForExistence(timeout: 5))

        app.terminate()
        let standardSizeApp = launchLocalApp()
        XCTAssertTrue(standardSizeApp.buttons["tracker.home.nextInterview"].waitForExistence(timeout: 5))
        capture(standardSizeApp, name: "home-window-interview")
        Thread.sleep(forTimeInterval: 3)
        capture(standardSizeApp, name: "home-window-interview-light")
    }

    @MainActor
    private func advanceNumericWheel(_ wheel: XCUIElement, wrap: Int? = nil, numericValueOnly: Bool = false) throws -> String {
        let value = try XCTUnwrap(wheel.value as? String)
        let range = try XCTUnwrap(value.range(of: "[0-9]+", options: .regularExpression))
        let number = try XCTUnwrap(Int(value[range]))
        let next = wrap.map { (number + 1) % $0 } ?? number + 1
        let replacement = String(format: "%0*d", value[range].count, next)
        let changed = value.replacingCharacters(in: range, with: replacement)
        wheel.adjust(toPickerWheelValue: numericValueOnly ? replacement : changed)
        XCTAssertEqual(wheel.value as? String, changed)
        return changed
    }

    @MainActor
    func testTwoPhotosCanBeReorderedRemovedAndPersistedInDarkAppearance() {
        let app = launchLocalApp()
        app.buttons["tracker.tab.person"].tap()
        let appearance = app.buttons["tracker.profile.appearance"]
        scrollTo(app, element: appearance); appearance.tap()
        app.buttons["tracker.appearance.dark"].tap()
        app.buttons["tracker.tab.house"].tap()
        app.buttons["tracker.add"].tap()
        let name = "双图排序-\(UUID().uuidString.prefix(6))"
        let company = app.textFields["tracker.form.company"]
        XCTAssertTrue(company.waitForExistence(timeout: 5))
        company.tap(); company.typeText(name)
        app.textFields["tracker.form.position"].tap(); app.textFields["tracker.form.position"].typeText("设计师")
        app.buttons["tracker.form.keyboard.done"].tap()
        importPhotoFromSystemLibrary(app, count: 2)
        let second = app.buttons["tracker.form.image.preview.1"]
        XCTAssertTrue(second.waitForExistence(timeout: 5))
        let menu = app.buttons["tracker.form.image.menu.1"]
        scrollTo(app, element: menu); menu.tap(); app.buttons["上移"].tap()
        capture(app, name: "job-two-photos-reordered-dark")
        app.buttons["tracker.form.save"].tap()
        app.terminate(); app.launch()
        searchForRecord(app, name: name); app.staticTexts[name].firstMatch.tap()
        app.buttons["tracker.detail.edit"].tap()
        tapInnermostButton(app, identifier: "tracker.detail.edit.action")
        scrollTo(app, element: second); XCTAssertTrue(second.exists)
        let firstMenu = app.buttons["tracker.form.image.menu.0"]
        scrollTo(app, element: firstMenu); firstMenu.tap()
        app.buttons["下移"].tap()
        scrollTo(app, element: menu); menu.tap(); app.buttons["tracker.form.image.remove"].tap()
        XCTAssertFalse(second.exists)
        capture(app, name: "job-two-photos-one-removed-dark")
        app.buttons["tracker.form.save"].tap()
        app.terminate(); app.launch()
        searchForRecord(app, name: name); app.staticTexts[name].firstMatch.tap()
        app.buttons["tracker.detail.section.1"].tap()
        let image = app.buttons["tracker.detail.jd.image.0"]
        scrollTo(app, element: image); XCTAssertTrue(image.exists)
        XCTAssertFalse(app.buttons["tracker.detail.jd.image.1"].exists)
        image.tap(); capture(app, name: "job-reordered-photo-dark-preview")
        app.buttons["tracker.jd.preview.done"].tap()
        app.buttons["tracker.tab.person"].tap()
        if !appearance.exists { app.navigationBars.buttons.element(boundBy: 0).tap() }
        scrollTo(app, element: appearance); appearance.tap(); app.buttons["tracker.appearance.system"].tap()
    }

    @MainActor
    func testPastedMailCanBeLinkedToExistingJobWithoutConnectingMailbox() {
        let app = launchLocalApp()
        app.buttons["tracker.tab.house"].tap(); app.buttons["tracker.add"].tap()
        let name = "邮件关联-\(UUID().uuidString.prefix(6))"
        let company = app.textFields["tracker.form.company"]
        XCTAssertTrue(company.waitForExistence(timeout: 5)); company.tap(); company.typeText(name)
        app.buttons["tracker.form.keyboard.done"].tap()
        let position = app.textFields["tracker.form.position"]
        scrollTo(app, element: position); position.tap(); position.typeText("设计师")
        app.buttons["tracker.form.keyboard.done"].tap()
        app.buttons["tracker.form.save"].tap()
        app.buttons["tracker.tab.tray"].tap(); app.buttons["tracker.mail.import"].tap()
        let sender = app.textFields["tracker.mail.form.sender"]
        XCTAssertTrue(sender.waitForExistence(timeout: 5)); sender.tap(); sender.typeText("qa@example.com")
        app.textFields["tracker.mail.form.subject"].tap(); app.textFields["tracker.mail.form.subject"].typeText(name)
        let body = app.textViews["tracker.mail.form.body"]
        scrollTo(app, element: body); body.tap(); body.typeText("这是本地保存的岗位跟进邮件。")
        app.buttons["tracker.mail.form.save"].tap()
        app.buttons["tracker.mail.pending"].tap()
        let accept = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "tracker.mail.accept.")).firstMatch
        scrollTo(app, element: accept); accept.tap()
        app.buttons["tracker.mail.confirm.job"].tap()
        let jobChoice = app.buttons[name + " · 设计师"]
        for _ in 0..<8 where !jobChoice.isHittable { app.collectionViews.element(boundBy: app.collectionViews.count - 1).swipeUp() }
        XCTAssertTrue(jobChoice.isHittable); jobChoice.tap()
        XCTAssertFalse(app.textFields["tracker.mail.confirm.company"].exists)
        app.buttons["tracker.mail.confirm.save"].tap()
        app.terminate(); app.launch()
        searchForRecord(app, name: name); app.staticTexts[name].firstMatch.tap()
        let mail = app.staticTexts.matching(NSPredicate(format: "identifier == %@ AND label == %@", "tracker.detail.event.summary", name)).firstMatch
        scrollTo(app, element: mail); XCTAssertTrue(mail.exists)
        capture(app, name: "mail-linked-existing-job-timeline")
        app.buttons["BackButton"].tap()
        app.buttons["tracker.tab.tray"].tap()
        XCTAssertTrue(app.buttons["tracker.mail.import"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["tracker.mail.connections"].exists)
    }

    @MainActor
    func testReminderDenialKeepsNextActionAndOffersRealSettings() {
        let (app, name) = prepareReminder()
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let deny = system.alerts.buttons.matching(NSPredicate(format: "label IN %@", ["不允许", "Don’t Allow", "Don't Allow"])).firstMatch
        XCTAssertTrue(deny.waitForExistence(timeout: 5)); deny.tap()
        app.terminate(); app.launch(); app.buttons["tracker.tab.house"].tap()
        searchForRecord(app, name: name); app.staticTexts[name].firstMatch.tap()
        app.buttons["tracker.detail.nextAction"].tap()
        let settings = app.buttons["tracker.next.settings"]
        scrollTo(app, element: settings); XCTAssertTrue(settings.waitForExistence(timeout: 5))
        capture(app, name: "reminder-denied-keeps-action-and-settings")
        settings.tap()
        XCTAssertTrue(XCUIApplication(bundleIdentifier: "com.apple.Preferences").wait(for: .runningForeground, timeout: 8))
        app.activate()
        XCTAssertTrue(app.buttons["tracker.next.save"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testReminderAuthorizationPreservesDeadlineAfterRelaunch() {
        let (app, name) = prepareReminder()
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        if system.alerts.firstMatch.waitForExistence(timeout: 3) {
            let allow = system.alerts.buttons.matching(NSPredicate(format: "label IN %@", ["允许", "Allow"])).firstMatch
            XCTAssertTrue(allow.waitForExistence(timeout: 5)); allow.tap()
        }
        app.terminate(); app.launch(); app.buttons["tracker.tab.house"].tap()
        searchForRecord(app, name: name); app.staticTexts[name].firstMatch.tap()
        app.buttons["tracker.detail.nextAction"].tap()
        XCTAssertEqual(app.switches["tracker.next.hasDue"].value as? String, "1")
        XCTAssertTrue(app.buttons["tracker.next.reminder"].label.contains("提前 1 小时"))
        XCTAssertFalse(app.buttons["tracker.next.settings"].exists)
        capture(app, name: "reminder-authorized-deadline-after-relaunch")
    }

    @MainActor
    private func prepareReminder() -> (XCUIApplication, String) {
        let app = launchLocalApp()
        app.buttons["tracker.tab.house"].tap(); app.buttons["tracker.add"].tap()
        let name = "通知验收-\(UUID().uuidString.prefix(6))"
        let company = app.textFields["tracker.form.company"]
        XCTAssertTrue(company.waitForExistence(timeout: 5)); company.tap(); company.typeText(name)
        app.textFields["tracker.form.position"].tap(); app.textFields["tracker.form.position"].typeText("设计师")
        app.buttons["tracker.form.save"].tap()
        searchForRecord(app, name: name); app.staticTexts[name].firstMatch.tap()
        app.buttons["tracker.detail.nextAction"].tap()
        let title = app.textFields["tracker.next.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5)); title.tap(); title.typeText("准备通知验收")
        let due = app.switches["tracker.next.hasDue"]
        due.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        let reminder = app.buttons["tracker.next.reminder"]
        scrollTo(app, element: reminder); reminder.tap(); app.buttons["提前 1 小时"].tap()
        app.buttons["tracker.next.save"].tap()
        return (app, name)
    }

    @MainActor
    private func createCalendarInterview(_ app: XCUIApplication) -> String {
        app.buttons["tracker.tab.house"].tap()
        app.buttons["tracker.add"].tap()
        let company = app.textFields["tracker.form.company"]
        XCTAssertTrue(company.waitForExistence(timeout: 5))
        let name = "日历验收-\(UUID().uuidString.prefix(6))"
        company.tap(); company.typeText(name)
        let position = app.textFields["tracker.form.position"]
        position.tap(); position.typeText("设计师")
        app.buttons["tracker.form.save"].tap()
        searchForRecord(app, name: name)
        app.staticTexts[name].firstMatch.tap()
        let add = app.buttons["tracker.detail.addInterview"]
        scrollTo(app, element: add); add.tap()
        app.buttons["tracker.interview.save"].tap()
        capture(app, name: "calendar-interview-saved-detail")
        XCTAssertTrue(app.buttons["tracker.detail.edit"].waitForExistence(timeout: 5), "保存面试后应保留职位详情导航")
        let interview = app.staticTexts["视频面试"].firstMatch
        scrollTo(app, element: interview); interview.tap()
        XCTAssertTrue(app.buttons["tracker.interview.calendar"].waitForExistence(timeout: 5))
        return name
    }

    @MainActor
    func testPastedMailRequiresConfirmationAndPersistsAsJobAfterRelaunch() {
        let app = launchLocalApp()
        app.buttons["tracker.tab.tray"].tap()
        app.buttons["tracker.mail.import"].tap()
        let sender = app.textFields["tracker.mail.form.sender"]
        XCTAssertTrue(sender.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["tracker.mail.form.save"].isEnabled)
        sender.tap(); sender.typeText("recruiter@example.com")
        let token = String(UUID().uuidString.prefix(6))
        let subject = "本地邮件-" + token
        let subjectField = app.textFields["tracker.mail.form.subject"]
        subjectField.tap(); subjectField.typeText(subject)
        let body = app.textViews["tracker.mail.form.body"]
        scrollTo(app, element: body); body.tap(); body.typeText("请查看这份招聘沟通，" + token)
        app.buttons["tracker.mail.form.save"].tap()
        XCTAssertTrue(app.staticTexts[subject].firstMatch.waitForExistence(timeout: 5))
        app.buttons["tracker.mail.pending"].tap()
        let card = app.cells.containing(.staticText, identifier: subject).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        let accept = card.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "tracker.mail.accept.")).firstMatch
        scrollTo(app, element: accept); accept.tap()
        let company = app.textFields["tracker.mail.confirm.company"]
        XCTAssertTrue(company.waitForExistence(timeout: 5))
        let name = "邮件确认公司-" + token
        replaceInput(company, with: name)
        XCTAssertEqual(company.value as? String, name)
        let position = app.textFields["tracker.mail.confirm.position"]
        company.typeText("\n")
        position.typeText("产品设计师\n")
        app.buttons["tracker.mail.confirm.save"].tap()
        capture(app, name: "mail-confirmed-local-record")
        app.terminate(); app.launch()
        app.buttons["tracker.tab.house"].tap()
        searchForRecord(app, name: name)
        XCTAssertTrue(app.staticTexts[name].firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testIgnoredMailKeepsOriginalRejectsDuplicateAndCanRetryChangedDraft() {
        let app = launchLocalApp()
        app.buttons["tracker.tab.tray"].tap()
        let token = String(UUID().uuidString.prefix(6))
        let subject = "忽略验收-" + token
        let content = "这是需要核对的原文，" + token
        fillMailDraft(app, subject: subject, body: content)
        app.buttons["tracker.mail.form.save"].tap()
        app.buttons["tracker.mail.pending"].tap()
        let card = app.cells.containing(.staticText, identifier: subject).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        let original = card.buttons["查看邮件原文"]
        scrollTo(app, element: original); original.tap()
        XCTAssertTrue(app.staticTexts[content].waitForExistence(timeout: 5))
        capture(app, name: "mail-original-before-ignore")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let ignore = card.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "tracker.mail.ignore.")).firstMatch
        scrollTo(app, element: ignore); ignore.tap()
        XCTAssertFalse(app.staticTexts[subject].exists)
        app.terminate(); app.launch()
        app.buttons["tracker.tab.tray"].tap()
        XCTAssertTrue(app.staticTexts[subject].firstMatch.waitForExistence(timeout: 5))
        fillMailDraft(app, subject: subject, body: content)
        app.buttons["tracker.mail.form.save"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        capture(app, name: "mail-duplicate-keeps-draft")
        tapAlertButton(app, identifier: "确定")
        XCTAssertEqual(app.textFields["tracker.mail.form.subject"].value as? String, subject)
        let body = app.textViews["tracker.mail.form.body"]
        scrollTo(app, element: body); body.tap(); body.typeText("补充新内容")
        app.buttons["tracker.mail.form.save"].tap()
        XCTAssertTrue(app.buttons["tracker.mail.pending"].waitForExistence(timeout: 5))
        app.buttons["tracker.mail.pending"].tap()
        XCTAssertTrue(app.staticTexts[subject].firstMatch.waitForExistence(timeout: 5))
        capture(app, name: "mail-corrected-draft-retry")
    }

    @MainActor
    private func fillMailDraft(_ app: XCUIApplication, subject: String, body content: String) {
        app.buttons["tracker.mail.import"].tap()
        let sender = app.textFields["tracker.mail.form.sender"]
        XCTAssertTrue(sender.waitForExistence(timeout: 5))
        sender.tap(); sender.typeText("qa@example.com")
        let subjectField = app.textFields["tracker.mail.form.subject"]
        subjectField.tap(); subjectField.typeText(subject)
        let body = app.textViews["tracker.mail.form.body"]
        scrollTo(app, element: body); body.tap(); body.typeText(content)
    }

    @MainActor
    func testStatisticsStageOpensItsRealRecordAndDetail() {
        let app = launchLocalApp()
        app.buttons["tracker.tab.house"].tap()
        app.buttons["tracker.add"].tap()
        let company = app.textFields["tracker.form.company"]
        XCTAssertTrue(company.waitForExistence(timeout: 5))
        let name = "统计跳转-\(UUID().uuidString.prefix(6))"
        company.tap(); company.typeText(name)
        let position = app.textFields["tracker.form.position"]
        position.tap(); position.typeText("设计师")
        app.buttons["tracker.form.save"].tap()
        app.buttons["tracker.tab.chart.bar"].tap()
        let period = app.buttons["tracker.analytics.period.1"]
        scrollTo(app, element: period); period.tap()
        capture(app, name: "job-search-review-30-days")
        let more = app.buttons["tracker.analytics.more"]
        scrollTo(app, element: more); more.press(forDuration: 0.8)
        let saved = app.buttons["tracker.analytics.records.saved"]
        scrollTo(app, element: saved)
        capture(app, name: "analytics-native-stage-counts")
        saved.tap()
        let row = app.staticTexts[name].firstMatch
        scrollTo(app, element: row)
        row.tap()
        XCTAssertTrue(app.buttons["tracker.detail.edit"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts[name].firstMatch.exists)
        capture(app, name: "analytics-record-opens-real-detail")
    }

    @MainActor
    func testHomeProgressAndWeeklyCalendarOpenFromActualTabs() {
        let app = launchLocalApp()
        selectTab(app, identifier: "house")
        app.buttons["tracker.add"].tap()
        let company = app.textFields["tracker.form.company"]
        XCTAssertTrue(company.waitForExistence(timeout: 5))
        let name = "进度验收-\(UUID().uuidString.prefix(6))"
        company.tap()
        if !app.keyboards.firstMatch.waitForExistence(timeout: 2) {
            company.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)).tap()
        }
        company.typeText(name)
        let position = app.textFields["tracker.form.position"]
        position.tap(); position.typeText("产品设计师")
        app.buttons["tracker.form.save"].tap()
        searchForRecord(app, name: name)
        let record = app.staticTexts[name].firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 5))
        capture(app, name: "home-progress")
        record.tap()
        XCTAssertTrue(app.staticTexts["岗位详情"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["tracker.tab.house"].exists)
        capture(app, name: "matched-job-detail")
        app.buttons["tracker.detail.stage"].tap()
        XCTAssertTrue(app.buttons["tracker.stage.save"].waitForExistence(timeout: 5))
        capture(app, name: "matched-stage-editor")
        app.buttons["取消"].firstMatch.tap()
        app.buttons["BackButton"].tap()
        XCTAssertTrue(record.waitForExistence(timeout: 5))

        let calendar = app.buttons["查看日程"]
        XCTAssertTrue(calendar.waitForExistence(timeout: 5))
        calendar.tap()
        XCTAssertTrue(app.staticTexts["日程"].waitForExistence(timeout: 5))
        let week = app.buttons["tracker.calendar.mode.0"]
        let month = app.buttons["tracker.calendar.mode.1"]
        XCTAssertTrue(week.wait(for: \.isSelected, toEqual: true, timeout: 5))
        capture(app, name: "weekly-calendar")
        month.tap()
        XCTAssertTrue(month.wait(for: \.isSelected, toEqual: true, timeout: 5))
        week.tap()
        XCTAssertTrue(week.wait(for: \.isSelected, toEqual: true, timeout: 5))
        app.swipeDown()
        app.buttons["BackButton"].tap()
        XCTAssertTrue(record.waitForExistence(timeout: 5))

        selectTab(app, identifier: "tray")
        XCTAssertTrue(app.buttons["tracker.mail.import"].waitForExistence(timeout: 5))
        capture(app, name: "matched-mail")
        selectTab(app, identifier: "chart.bar")
        XCTAssertTrue(app.staticTexts["求职回顾"].waitForExistence(timeout: 5))
        capture(app, name: "matched-review")
        selectTab(app, identifier: "person")
        XCTAssertTrue(app.buttons["tracker.profile.edit"].waitForExistence(timeout: 5))
        capture(app, name: "matched-profile")
        selectTab(app, identifier: "house")
        XCTAssertTrue(record.waitForExistence(timeout: 5))
    }

    @MainActor
    func testPrototypeAvatarAndReviewRoutes() throws {
        let app = launchLocalApp()
        selectTab(app, identifier: "house")
        let fixture = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
                                                        "tracker.job.open.", "澄海科技")).firstMatch
        try XCTSkipUnless(fixture.exists, "原型视觉验收需要隔离的岗位与相册示例数据")
        capture(app, name: "next-step-home")
        if app.buttons["tracker.home.nextInterview"].exists {
            app.buttons["tracker.home.nextInterview"].tap()
            XCTAssertTrue(app.buttons["tracker.interview.edit"].waitForExistence(timeout: 5))
            capture(app, name: "next-step-interview")
            app.buttons["BackButton"].tap()
        }
        let record = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "tracker.job.open.")).firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 5)); scrollTo(app, element: record); record.tap()
        XCTAssertTrue(app.buttons["tracker.detail.stage"].waitForExistence(timeout: 5))
        capture(app, name: "next-step-detail")
        app.buttons["tracker.detail.stage"].tap()
        XCTAssertTrue(app.buttons["tracker.stage.save"].waitForExistence(timeout: 5))
        capture(app, name: "next-step-stage")
        app.buttons["取消"].firstMatch.tap()
        app.buttons["BackButton"].tap()
        let calendar = app.buttons["查看日程"]
        scrollTo(app, element: calendar); calendar.tap()
        XCTAssertTrue(app.buttons["tracker.calendar.mode.0"].waitForExistence(timeout: 5))
        capture(app, name: "next-step-calendar")
        app.buttons["BackButton"].tap()

        selectTab(app, identifier: "tray")
        XCTAssertTrue(app.buttons["tracker.mail.import"].waitForExistence(timeout: 5))
        capture(app, name: "next-step-mail")
        selectTab(app, identifier: "chart.bar")
        XCTAssertTrue(app.buttons["tracker.analytics.trend.bin.0"].waitForExistence(timeout: 5))
        capture(app, name: "next-step-analytics")
        app.buttons["tracker.analytics.trend.bin.0"].tap()
        app.buttons["tracker.analytics.trend.records"].tap()
        XCTAssertTrue(app.buttons["BackButton"].waitForExistence(timeout: 5))
        app.buttons["BackButton"].tap()
        let conversion = app.buttons["tracker.analytics.conversion"]
        scrollTo(app, element: conversion); conversion.tap()
        XCTAssertTrue(app.buttons["tracker.analytics.conversion.offer"].waitForExistence(timeout: 5))
        capture(app, name: "next-step-conversion")
        app.buttons["BackButton"].tap()
        let dimensions = app.buttons["tracker.analytics.dimensions"]
        scrollTo(app, element: dimensions); dimensions.tap()
        XCTAssertTrue(app.buttons["tracker.analytics.dimension.1"].waitForExistence(timeout: 5))
        app.buttons["tracker.analytics.dimension.1"].tap()
        capture(app, name: "next-step-dimensions")
        app.buttons["BackButton"].tap()

        selectTab(app, identifier: "person")
        capture(app, name: "next-step-profile")
        app.buttons["tracker.profile.intention"].tap()
        let camera = app.buttons["tracker.avatar.camera"]
        XCTAssertTrue(camera.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["tracker.avatar.library"].exists)
        capture(app, name: "next-step-intention")
        camera.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        app.alerts.firstMatch.buttons.firstMatch.tap()
        app.buttons["tracker.avatar.library"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label IN %@", ["取消", "Cancel"])).firstMatch.waitForExistence(timeout: 5))
        capture(app, name: "next-step-photo-picker")
        let photo = app.images.matching(NSPredicate(
            format: "identifier == %@ OR label BEGINSWITH %@ OR label BEGINSWITH %@ OR label BEGINSWITH %@",
            "PXGGridLayout-Info", "照片,", "照片，", "Photo,")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 8))
        if photo.isHittable { photo.tap() }
        else { photo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        let remove = app.buttons["tracker.avatar.remove"]
        XCTAssertTrue(remove.waitForExistence(timeout: 8))
        let save = app.buttons["tracker.intention.save"]
        scrollTo(app, element: save); save.tap()
        XCTAssertTrue(app.buttons["tracker.profile.intention"].waitForExistence(timeout: 5))
        capture(app, name: "next-step-profile-avatar")
        app.terminate()
        app.launch()
        selectTab(app, identifier: "person")
        app.buttons["tracker.profile.intention"].tap()
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
    }

    @MainActor
    func testEveryLocalStatisticsDestinationCanReturnAtAccessibilitySize() {
        let app = launchLocalApp(contentSize: "UICTContentSizeCategoryAccessibilityXXXL")
        app.buttons["tracker.tab.chart.bar"].tap()
        let more = app.buttons["tracker.analytics.more"]
        if more.exists { scrollTo(app, element: more); more.tap() }
        let ids = ["all", "withInterview", "completed", "saved", "applied", "assessment", "recruiterScreen", "groupInterview", "interview", "firstRound", "secondRound", "finalRound", "offer", "rejected", "withdrawn"]
        for id in ids {
            let link = app.buttons["tracker.analytics.records." + id].firstMatch
            scrollTo(app, element: link); link.tap()
            let empty = app.staticTexts["tracker.analytics.records.empty"]
            let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "tracker.analytics.job.")).firstMatch
            XCTAssertTrue(empty.waitForExistence(timeout: 2) || row.waitForExistence(timeout: 2))
            capture(app, name: "statistics-destination-" + id)
            app.navigationBars.buttons["BackButton"].tap()
        }
        for kind in ["appliedDay", "interviewDay"] {
            let link = app.buttons["tracker.analytics." + kind + ".0"]
            scrollTo(app, element: link); link.tap()
            XCTAssertTrue(app.navigationBars.buttons["BackButton"].waitForExistence(timeout: 3))
            capture(app, name: "statistics-destination-" + kind)
            app.navigationBars.buttons["BackButton"].tap()
        }
        let stats = app.buttons["tracker.analytics.interviewStats"]
        scrollTo(app, element: stats); stats.tap()
        capture(app, name: "statistics-interview-detail-maximum-size")
        app.swipeUp(); capture(app, name: "statistics-interview-detail-scrolled")
        app.navigationBars.buttons["BackButton"].tap()
        XCTAssertTrue(stats.exists)
    }

    @MainActor
    func testInterviewStatisticsShowsSavedInterviewAtMaximumTextSize() {
        var app = launchLocalApp()
        let company = createCalendarInterview(app)
        app.terminate()
        app = launchLocalApp(contentSize: "UICTContentSizeCategoryAccessibilityXXXL")
        selectTab(app, identifier: "chart.bar")
        let stats = app.buttons["tracker.analytics.interviewStats"]
        scrollTo(app, element: stats); stats.tap()
        XCTAssertFalse(app.staticTexts["暂无面试记录"].exists)
        capture(app, name: "statistics-populated-summary-maximum-text")
        for section in ["面试类型统计", "按公司统计", "按岗位统计", "面试轮次表现", "时间趋势分析"] {
            scrollTo(app, element: app.staticTexts[section].firstMatch)
            XCTAssertTrue(app.staticTexts[section].firstMatch.isHittable)
            if section == "按公司统计" {
                scrollTo(app, element: app.staticTexts[company].firstMatch)
                capture(app, name: "statistics-populated-company-maximum-text")
            }
        }
        capture(app, name: "statistics-populated-trend-maximum-text")
        app.navigationBars.buttons["BackButton"].tap()
        selectTab(app, identifier: "house")
        searchForRecord(app, name: company)
        let more = recordRow(app, name: company)
        scrollTo(app, element: more); more.press(forDuration: 0.8)
        app.buttons["删除"].tap()
        tapAlertButton(app, identifier: "tracker.record.confirm")
        XCTAssertFalse(app.staticTexts[company].exists)
    }

    @MainActor
    func testMailOriginalCanScrollPastLongHeaderAtMaximumTextSize() {
        let app = launchLocalApp(contentSize: "UICTContentSizeCategoryAccessibilityXXXL")
        selectTab(app, identifier: "tray")
        app.buttons["tracker.mail.import"].tap()
        let subject = "邮件原文大字号-" + String(UUID().uuidString.prefix(6)) + "-招聘流程与面试准备的完整说明"
        let sender = app.textFields["tracker.mail.form.sender"]
        XCTAssertTrue(sender.waitForExistence(timeout: 5)); sender.tap(); sender.typeText("qa@example.com")
        let subjectField = app.textFields["tracker.mail.form.subject"]
        scrollTo(app, element: subjectField); subjectField.tap(); subjectField.typeText(subject)
        let body = app.textViews["tracker.mail.form.body"]
        scrollTo(app, element: body); body.tap(); body.typeText("感谢申请设计师岗位。这是一封供本地界面验证的招聘邮件。\n原文末尾可达-LOCAL-QA")
        app.buttons["tracker.mail.form.save"].tap()
        let row = app.staticTexts[subject].firstMatch
        scrollTo(app, element: row); row.tap()
        let original = app.staticTexts["tracker.mail.original.body"]
        scrollTo(app, element: original)
        XCTAssertTrue(original.label.contains("原文末尾可达-LOCAL-QA"))
        capture(app, name: "mail-original-body-maximum-text-after-long-header")
        app.navigationBars.buttons["BackButton"].tap()
    }

    @MainActor
    func testInterviewReflectionPersistsAllFieldsAndDiscardsChanges() {
        let app = launchLocalApp()
        let company = createCalendarInterview(app)
        capture(app, name: "matched-interview-detail")
        let open = app.buttons["tracker.interview.feedback"]
        scrollTo(app, element: open); open.tap()
        let fields = [
            ("tracker.interview.feedback.text", "Clear examples"),
            ("tracker.interview.feedback.questions", "Team goals"),
            ("tracker.interview.feedback.prepare", "Bring portfolio")
        ]
        for (identifier, value) in fields {
            let field = app.textViews[identifier]
            scrollTo(app, element: field)
            field.tap(); field.typeText(value)
        }
        app.buttons["tracker.interview.feedback.save"].tap()
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        app.terminate(); app.launch()
        searchForRecord(app, name: company); app.staticTexts[company].firstMatch.tap()
        let interview = app.staticTexts["视频面试"].firstMatch
        scrollTo(app, element: interview); interview.tap()
        scrollTo(app, element: open); open.tap()
        for (identifier, value) in fields {
            XCTAssertEqual(app.textViews[identifier].value as? String, value)
        }
        capture(app, name: "matched-interview-reflection")
        let questions = app.textViews[fields[1].0]
        questions.tap(); questions.typeText(" UNSAVED")
        app.buttons["tracker.interview.feedback.cancel"].tap()
        tapInnermostButton(app, identifier: "tracker.interview.feedback.discard")
        XCTAssertTrue(open.waitForExistence(timeout: 5)); open.tap()
        XCTAssertEqual(questions.value as? String, fields[1].1)
        app.buttons["tracker.interview.feedback.cancel"].tap()
    }

    @MainActor
    func testMailDraftCanBeDiscardedAtAccessibilityTextSize() {
        let app = launchLocalApp(contentSize: "UICTContentSizeCategoryAccessibilityXXXL")
        app.buttons["tracker.tab.tray"].tap()
        app.buttons["tracker.mail.import"].tap()
        let sender = app.textFields["tracker.mail.form.sender"]
        scrollTo(app, element: sender)
        let cancel = app.buttons["tracker.mail.form.cancel"]
        XCTAssertTrue(app.frame.contains(sender.frame))
        XCTAssertTrue(app.frame.contains(cancel.frame))
        capture(app, name: "matched-mail-import-accessibility")
        sender.tap(); sender.typeText("discard@example.com")
        XCTAssertTrue(app.frame.contains(cancel.frame))
        capture(app, name: "mail-draft-accessibility-text")
        cancel.tap()
        tapInnermostButton(app, identifier: "tracker.mail.form.discard")
        XCTAssertTrue(app.buttons["tracker.mail.import"].waitForExistence(timeout: 5))
        app.buttons["tracker.mail.import"].tap()
        scrollTo(app, element: sender)
        XCTAssertNotEqual(sender.value as? String, "discard@example.com")
        XCTAssertFalse(app.buttons["tracker.mail.form.save"].isEnabled)
        app.buttons["tracker.mail.form.cancel"].tap()
    }

    @MainActor
    func testIMAPAuthorizationShowsProviderAndRequiresDedicatedCode() {
        let app = launchLocalApp()
        app.buttons["tracker.tab.tray"].tap()
        app.buttons["tracker.mail.connections"].tap()
        let provider = app.buttons["tracker.mail.provider.qq"]
        scrollTo(app, element: provider); provider.tap()
        let connect = app.buttons["tracker.mail.imap.connect"]
        XCTAssertTrue(connect.waitForExistence(timeout: 5))
        XCTAssertFalse(connect.isEnabled)
        let server = app.staticTexts["tracker.mail.imap.server"]
        XCTAssertEqual(server.value as? String, "imap.qq.com")
        capture(app, name: "matched-imap-authorization")
        app.buttons["tracker.mail.imap.cancel"].tap()
        XCTAssertTrue(provider.waitForExistence(timeout: 5))
    }

    @MainActor
    func testAboutShowsLocalCapabilitiesAndCopyFeedbackAtAccessibilitySize() {
        let app = launchLocalApp(contentSize: "UICTContentSizeCategoryAccessibilityXXXL")
        app.buttons["tracker.tab.person"].tap()
        let about = app.buttons["tracker.profile.about"]
        scrollTo(app, element: about); about.tap()
        let copy = app.buttons["tracker.about.copyEmail"]
        scrollTo(app, element: copy)
        capture(app, name: "about-native-accessibility-text")
        copy.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.alerts.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "contact@stevyin.com")).firstMatch.exists)
        capture(app, name: "about-email-copied-feedback")
        app.alerts.buttons.firstMatch.tap()
    }

    @MainActor
    func testLanguageSelectionPersistsAndStageNamesUseChosenLanguage() {
        let app = launchLocalApp()
        app.buttons["tracker.tab.person"].tap()
        let language = app.buttons["tracker.profile.language"]
        scrollTo(app, element: language); language.tap()
        app.buttons["tracker.language.en"].tap()
        XCTAssertTrue(app.buttons["tracker.tab.house"].wait(for: \.label, toEqual: "Jobs", timeout: 5))
        app.terminate(); app.launch()
        XCTAssertTrue(app.buttons["tracker.tab.house"].wait(for: \.label, toEqual: "Jobs", timeout: 5))
        app.buttons["tracker.tab.house"].tap()
        app.buttons["tracker.add"].tap()
        let stage = app.buttons["tracker.form.stage"]
        scrollTo(app, element: stage)
        XCTAssertTrue(stage.label.contains("Saved") || (stage.value as? String)?.contains("Saved") == true || stage.staticTexts["Saved"].exists)
        capture(app, name: "language-english-stage-form-after-relaunch")
        app.buttons["tracker.form.cancel"].tap()
        app.buttons["tracker.tab.person"].tap()
        scrollTo(app, element: language); language.tap()
        app.buttons["tracker.language.system"].tap()
        XCTAssertTrue(app.buttons["tracker.tab.house"].wait(for: \.label, toEqual: "求职", timeout: 5))
    }

    @MainActor
    private func scrollTo(_ app: XCUIApplication, element: XCUIElement) {
        func visibleBounds() -> (CGFloat, CGFloat) {
            let bars = app.navigationBars.allElementsBoundByIndex
            let top = (bars.last(where: \.isHittable) ?? bars.last)?.frame.maxY ?? app.frame.minY
            let tabTop = app.otherElements.matching(identifier: "tracker.tabs").allElementsBoundByIndex.first(where: \.isHittable)?.frame.minY ?? app.frame.maxY
            let keyboardTop = app.keyboards.firstMatch.exists ? app.keyboards.firstMatch.frame.minY : app.frame.maxY
            return (top + 8, min(tabTop, keyboardTop) - 12)
        }
        for _ in 0..<24 {
            let (top, bottom) = visibleBounds()
            let exists = element.exists
            if exists && element.isHittable && element.frame.midY > top && element.frame.midY < bottom { return }
            let center = (top + bottom) / 2
            let distance = min(70, max(30, (bottom - top) / 4))
            let down = exists && element.frame.midY < top
            let startY = center + (down ? -distance : distance)
            let endY = center + (down ? distance : -distance)
            let origin = app.coordinate(withNormalizedOffset: .zero)
            // Form margins remain part of its scroll view, outside native wheels.
            let scrollX = app.frame.width - 8
            origin.withOffset(CGVector(dx: scrollX, dy: startY))
                .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: scrollX, dy: endY)))
        }
        capture(app, name: "scroll-target-unreachable-" + element.identifier)
        XCTFail("滚动后仍无法在导航栏、键盘与标签栏之间操作：" + element.identifier)
    }

    @MainActor
    private func replaceNumericInput(_ app: XCUIApplication, field: XCUIElement, with value: String) {
        let previous = field.value as? String ?? ""
        // Place the caret after the final digit, including when the field trails the row.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.999, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: previous.count) + value)
        XCTAssertEqual(field.value as? String, value)
    }

    @MainActor
    private func replaceInput(_ field: XCUIElement, with value: String) {
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        let previous = field.value as? String ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: previous.count) + value)
    }

    @MainActor
    func testResumeDraftCanBeDiscardedAtAccessibilityTextSize() {
        let app = launchLocalApp(contentSize: "UICTContentSizeCategoryAccessibilityXXXL")
        app.buttons["tracker.tab.person"].tap()
        let library = app.buttons["tracker.profile.resumes"]
        for _ in 0..<6 where !library.isHittable { app.swipeUp() }
        XCTAssertTrue(library.isHittable)
        library.tap()
        XCTAssertTrue(app.staticTexts["简历管理"].waitForExistence(timeout: 5))
        capture(app, name: "resume-library-accessibility-text")
        let menu = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "tracker.resumes.menu.")).firstMatch
        if menu.exists {
            menu.tap()
            app.buttons["tracker.resumes.edit"].tap()
        } else { app.buttons["tracker.resumes.add.toolbar"].tap() }
        let field = app.textFields["tracker.resumes.form.name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        capture(app, name: "resume-form-accessibility-text")
        field.tap()
        field.typeText("未保存的简历草稿")
        app.buttons["tracker.resumes.form.cancel"].tap()
        tapInnermostButton(app, identifier: "tracker.resumes.form.discard")
        XCTAssertTrue(app.buttons["tracker.resumes.add.toolbar"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["未保存的简历草稿"].exists)
    }

    @MainActor
    func testResumeLibraryAndFormRemainUsableInDarkAppearance() {
        let app = launchLocalApp()
        app.buttons["tracker.tab.person"].tap()
        let appearance = app.buttons["tracker.profile.appearance"]
        for _ in 0..<6 where !appearance.isHittable { app.swipeUp() }
        appearance.tap()
        app.buttons["tracker.appearance.dark"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let library = app.buttons["tracker.profile.resumes"]
        for _ in 0..<6 where !library.isHittable { app.swipeDown() }
        library.tap()
        XCTAssertTrue(app.staticTexts["简历管理"].waitForExistence(timeout: 5))
        capture(app, name: "resume-library-dark")
        let menu = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "tracker.resumes.menu.")).firstMatch
        if menu.exists {
            menu.tap(); app.buttons["tracker.resumes.edit"].tap()
        } else { app.buttons["tracker.resumes.add.toolbar"].tap() }
        XCTAssertTrue(app.textFields["tracker.resumes.form.name"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["tracker.resumes.form.cancel"].isHittable)
        capture(app, name: "resume-form-dark")
        app.buttons["tracker.resumes.form.cancel"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        for _ in 0..<6 where !appearance.isHittable { app.swipeUp() }
        appearance.tap()
        app.buttons["tracker.appearance.system"].tap()
    }

    @MainActor
    func testResumeRealFileImportReplaceExportLinkAndDelete() {
        let app = launchLocalApp()
        let token = String(UUID().uuidString.prefix(6))
        let name = "JoJoQA-" + token
        app.buttons["tracker.tab.person"].tap()
        let library = app.buttons["tracker.profile.resumes"]
        XCTAssertTrue(library.waitForExistence(timeout: 5))
        library.tap()
        // 只清理此前失败运行留下的专用 QA 简历，通过真实删除确认完成。
        let priorQA = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "tracker.resumes.menu.", "JoJoQA-"))
        if priorQA.firstMatch.exists {
            priorQA.firstMatch.tap()
            app.buttons["tracker.resumes.delete"].tap()
            tapAlertButton(app, identifier: "tracker.resumes.delete.confirm")
        }
        app.buttons["tracker.resumes.add.toolbar"].tap()
        let save = app.buttons["tracker.resumes.form.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertFalse(save.isEnabled)
        app.buttons["tracker.resumes.form.file"].tap()
        chooseLocalFile(app, filename: "JoJo-Resume-QA.txt")
        let field = app.textViews["tracker.resumes.form.name"].exists ? app.textViews["tracker.resumes.form.name"] : app.textFields["tracker.resumes.form.name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        let previous = field.value as? String ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: previous.count) + name)
        capture(app, name: "resume-native-import-draft")
        save.tap()
        XCTAssertTrue(app.staticTexts[name].firstMatch.waitForExistence(timeout: 5))
        let previews = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "tracker.resumes.preview."))
        previews.firstMatch.tap()
        let export = app.buttons["tracker.resumes.preview.export"]
        XCTAssertTrue(export.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["tracker.resumes.preview.text"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["tracker.resumes.preview.text"].label.contains("JoJo Resume QA"))
        capture(app, name: "resume-txt-preview")
        export.tap()
        let filename = app.textFields["DOCPicker.filenameTextField"]
        XCTAssertTrue(filename.waitForExistence(timeout: 10))
        filename.tap()
        if !app.keyboards.firstMatch.waitForExistence(timeout: 3) {
            filename.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
        }
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        let oldFilename = filename.value as? String ?? ""
        filename.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: oldFilename.count) + "JoJo-Resume-Export-" + token)
        app.buttons.matching(NSPredicate(format: "label IN %@", ["保存", "Save"])).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["简历已保存到你选择的位置。"].waitForExistence(timeout: 10))
        tapAlertButton(app, identifier: "tracker.resumes.alert.close")
        app.buttons["tracker.resumes.preview.replace"].tap()
        XCTAssertTrue(app.buttons["tracker.resumes.form.file"].waitForExistence(timeout: 5))
        app.buttons["tracker.resumes.form.file"].tap()
        chooseLocalFile(app, filename: "JoJo-Resume-Replacement-QA.pdf")
        app.buttons["tracker.resumes.form.cancel"].tap()
        tapInnermostButton(app, identifier: "tracker.resumes.form.discard")
        XCTAssertTrue(app.staticTexts[name].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "TXT ·")).firstMatch.exists)
        previews.firstMatch.tap()
        XCTAssertTrue(app.buttons["tracker.resumes.preview.replace"].waitForExistence(timeout: 5))
        app.buttons["tracker.resumes.preview.replace"].tap()
        XCTAssertTrue(app.buttons["tracker.resumes.form.file"].waitForExistence(timeout: 5))
        app.buttons["tracker.resumes.form.file"].tap()
        chooseLocalFile(app, filename: "JoJo-Resume-Replacement-QA.pdf")
        app.buttons["tracker.resumes.form.save"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "PDF ·")).firstMatch.waitForExistence(timeout: 5))
        capture(app, name: "resume-replaced-library")

        app.buttons["tracker.tab.house"].tap()
        app.buttons["tracker.add"].tap()
        app.textFields["tracker.form.company"].tap()
        app.textFields["tracker.form.company"].typeText(name)
        app.textFields["tracker.form.position"].tap()
        app.textFields["tracker.form.position"].typeText("设计师")
        app.buttons["tracker.form.save"].tap()
        searchForRecord(app, name: name)
        app.staticTexts[name].firstMatch.tap()
        app.buttons["tracker.detail.section.1"].tap()
        let select = app.buttons["tracker.detail.resume.select"]
        for _ in 0..<8 where !select.isHittable { app.swipeUp() }
        XCTAssertTrue(select.isHittable)
        select.tap()
        let choice = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "tracker.resume.select.")).firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        choice.tap()
        let preview = app.buttons["tracker.detail.resume.preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        preview.tap()
        XCTAssertTrue(app.buttons["tracker.resumes.preview.export"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["tracker.resumes.preview.pdf"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "JoJo Resume Replacement QA")).firstMatch.waitForExistence(timeout: 5))
        capture(app, name: "resume-pdf-linked-job-preview")
        app.buttons["tracker.resumes.preview.done"].tap()
        app.terminate(); app.launch()
        app.buttons["tracker.tab.house"].tap()
        searchForRecord(app, name: name)
        app.staticTexts[name].firstMatch.tap()
        for _ in 0..<8 where !preview.isHittable { app.swipeUp() }
        XCTAssertTrue(preview.isHittable, "重启后职位仍关联替换后的文件")
        capture(app, name: "resume-association-after-relaunch")
        select.tap()
        app.buttons["tracker.resume.unlink"].tap()
        XCTAssertTrue(select.waitForExistence(timeout: 5))
        XCTAssertFalse(preview.exists)
        app.buttons["tracker.tab.person"].tap()
        if library.waitForExistence(timeout: 2) { library.tap() }
        let menu = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "tracker.resumes.menu.")).firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        menu.tap()
        app.buttons["tracker.resumes.delete"].tap()
        tapAlertButton(app, identifier: "tracker.resumes.delete.confirm")
        XCTAssertFalse(app.staticTexts[name].exists)
        capture(app, name: "resume-library-after-delete")
    }

    @MainActor
    private func chooseLocalFile(_ app: XCUIApplication, filename: String, selectedPrefix: String = "tracker.resumes.form.remove", multiple: Bool = false) {
        let stem = (filename as NSString).deletingPathExtension
        let file = app.cells.matching(NSPredicate(format: "label BEGINSWITH %@ OR label BEGINSWITH %@", stem + ",", filename + ",")).firstMatch
        let tabs = app.tabBars["DOC.browsingModeTabBar"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        let localRoot = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH %@", "DOC.browsingRoot Source: com.apple.FileProvider.LocalStorage")).firstMatch
        if !localRoot.exists {
            let browse = tabs.buttons["浏览"]
            if !browse.isSelected { browse.tap() }
            let local = app.cells["DOC.sidebar.item.我的iPhone"]
            if !local.waitForExistence(timeout: 2) {
                let back = app.navigationBars["FullDocumentManagerViewControllerNavigationBar"].buttons["BackButton"]
                if back.exists { back.tap() }
            }
            XCTAssertTrue(local.waitForExistence(timeout: 5)); local.tap()
        }
        for _ in 0..<8 where !file.exists { app.swipeUp() }
        if !file.waitForExistence(timeout: 10) { capture(app, name: "resume-file-picker-state"); print(app.debugDescription) }
        XCTAssertTrue(file.exists)
        let icon = file.images.firstMatch
        for _ in 0..<8 {
            let searchBottom = app.searchFields.firstMatch.exists ? app.searchFields.firstMatch.frame.maxY : 0
            let top = max(app.navigationBars["FullDocumentManagerViewControllerNavigationBar"].frame.maxY, searchBottom) + 8
            if icon.exists, icon.frame.midY > top, icon.frame.midY < tabs.frame.minY - 12 { break }
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let down = icon.exists && icon.frame.midY < top
            let center = (top + tabs.frame.minY - 12) / 2
            origin.withOffset(CGVector(dx: 8, dy: center + (down ? -55 : 55)))
                .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: 8, dy: center + (down ? 55 : -55))))
        }
        XCTAssertTrue(icon.exists)
        capture(app, name: "resume-file-choice-" + stem)
        icon.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        if multiple {
            let open = app.buttons.matching(NSPredicate(format: "label IN %@", ["打开", "Open"])).firstMatch
            if open.waitForExistence(timeout: 3) { open.tap() }
        }
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", selectedPrefix)).firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    private func cancelFilePanel(_ app: XCUIApplication) {
        let save = app.buttons.matching(NSPredicate(format: "label IN %@", ["保存", "Save"])).firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        let panel = app.navigationBars["FullDocumentManagerViewControllerNavigationBar"]
        XCTAssertTrue(panel.waitForExistence(timeout: 5))
        // The remote Files AX cancel frame overlaps More on iOS 26. Its visible
        // close control is the leading item in the observed native toolbar.
        capture(app, name: "native-files-before-cancel")
        let cancel = panel.buttons.matching(NSPredicate(format: "label IN %@", ["取消", "Cancel"])).firstMatch
        let leading = panel.buttons["BackButton"]
        if !cancel.exists, leading.exists {
            leading.tap()
        }
        XCTAssertTrue(cancel.waitForExistence(timeout: 5)); cancel.tap()
        XCTAssertTrue(panel.wait(for: \.exists, toEqual: false, timeout: 5))
        XCTAssertTrue(save.wait(for: \.exists, toEqual: false, timeout: 5))
    }

    @MainActor
    private func cancelSystemConfirmation(_ app: XCUIApplication) {
        let cancel = app.buttons["取消"]
        if cancel.exists { tapInnermostButton(app, identifier: "取消"); return }
        // iOS 26 的 popover 省略取消行，通过真实的外侧关闭区域取消。
        let region = app.otherElements["PopoverDismissRegion"]
        XCTAssertTrue(region.waitForExistence(timeout: 3))
        let popover = app.popovers.firstMatch
        let frame = region.frame
        let offsets = [CGVector(dx: 0.95, dy: 0.95), CGVector(dx: 0.05, dy: 0.95), CGVector(dx: 0.95, dy: 0.1)]
        guard let offset = offsets.first(where: {
            !popover.frame.contains(CGPoint(x: frame.minX + frame.width * $0.dx, y: frame.minY + frame.height * $0.dy))
        }) else { XCTFail("找不到确认弹出框外的关闭区域"); return }
        region.coordinate(withNormalizedOffset: offset).tap()
    }

    @MainActor
    private func tapInnermostButton(_ app: XCUIApplication, identifier: String) {
        let popoverMatches = app.popovers.buttons.matching(identifier: identifier)
        let sheetMatches = app.sheets.buttons.matching(identifier: identifier)
        let matches = popoverMatches.firstMatch.exists ? popoverMatches : (sheetMatches.firstMatch.exists ? sheetMatches : app.buttons.matching(identifier: identifier))
        XCTAssertTrue(matches.firstMatch.waitForExistence(timeout: 5))
        matches.element(boundBy: matches.count - 1).tap()
    }

    @MainActor
    private func selectTab(_ app: XCUIApplication, identifier: String) {
        let tab = app.buttons["tracker.tab.\(identifier)"]
        XCTAssertTrue(tab.waitForExistence(timeout: 5))
        tab.tap()
        if !tab.wait(for: \.isSelected, toEqual: true, timeout: 3) {
            tab.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        XCTAssertTrue(tab.wait(for: \.isSelected, toEqual: true, timeout: 3))
    }

    @MainActor
    private func searchForRecord(_ app: XCUIApplication, name: String) {
        app.buttons["tracker.tab.house"].tap()
        let search = app.textFields["tracker.search"]
        for _ in 0..<10 where !search.isHittable { app.swipeDown() }
        XCTAssertTrue(search.waitForExistence(timeout: 5)); scrollTo(app, element: search)
        search.tap()
        let previous = search.value as? String ?? ""
        let existingCount = previous == "搜索公司或职位" ? 0 : previous.count
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: existingCount) + name + "\n")
    }

    @MainActor
    private func recordRow(_ app: XCUIApplication, name: String) -> XCUIElement {
        recordRows(app, containing: name).firstMatch
    }

    @MainActor
    private func recordRows(_ app: XCUIApplication, containing name: String) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "tracker.job.open.", name))
    }

    @MainActor
    private func tapAlertButton(_ app: XCUIApplication, identifier: String) {
        let matches = app.alerts.buttons.matching(identifier: identifier)
        XCTAssertTrue(matches.firstMatch.waitForExistence(timeout: 5))
        // iOS 26 将 SwiftUI 警告操作暴露为嵌套按钮；点击内层实际操作。
        matches.element(boundBy: matches.count - 1).tap()
    }

    @MainActor
    private func launchLocalApp(contentSize: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        if let contentSize { app.launchArguments += ["-UIPreferredContentSizeCategoryName", contentSize] }
        app.launch()
        let skip = app.buttons["onboarding.skip"]
        if skip.waitForExistence(timeout: 3) { skip.tap() }
        XCTAssertTrue(app.otherElements["tracker.tabs"].waitForExistence(timeout: 8))
        return app
    }

    @MainActor
    private func capture(_ app: XCUIApplication, name: String) {
        // Remote native panels can report idle before their final animation frame.
        Thread.sleep(forTimeInterval: 0.5)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
