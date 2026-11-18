import XCTest

/// 通过真实表单保存并重启 App，验证本地记录不依赖登录与测试数据注入。
final class LocalTrackerFlowUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testCreateRecordWithoutAccountPersistsAfterRelaunch() {
        let app = launchLocalApp()
        app.tabBars.buttons.element(boundBy: 0).tap()

        let emptyAdd = app.buttons["tracker.empty.add"]
        let add = emptyAdd.waitForExistence(timeout: 2) ? emptyAdd : app.buttons["tracker.add"]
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
        position.tap()
        position.typeText("产品设计实习生")
        XCTAssertFalse(save.isEnabled, "必填项不能只包含空格")

        let name = "本地闭环验证-\(UUID().uuidString.prefix(6))"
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
        app.tabBars.buttons.element(boundBy: app.tabBars.buttons.count - 1).tap()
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
        app.tabBars.buttons.element(boundBy: app.tabBars.buttons.count - 1).tap()
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5))
    }

    @MainActor
    func testProgressNextActionAndInterviewPersistTogether() {
        let app = launchLocalApp()
        app.tabBars.buttons.element(boundBy: 0).tap()
        app.buttons["tracker.add"].tap()
        let name = "面试流程-\(UUID().uuidString.prefix(6))"
        let company = app.textFields["tracker.form.company"]
        XCTAssertTrue(company.waitForExistence(timeout: 5))
        company.tap()
        company.typeText(name)
        app.textFields["tracker.form.position"].tap()
        app.textFields["tracker.form.position"].typeText("产品经理")
        app.buttons["tracker.form.save"].tap()
        let search = app.textFields["tracker.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        if let existing = search.value as? String, existing != search.placeholderValue {
            search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: existing.count))
        }
        search.typeText(name + "\n")
        let record = app.staticTexts[name].firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 5))
        record.tap()

        let stage = app.buttons["tracker.detail.stage"]
        XCTAssertTrue(stage.waitForExistence(timeout: 5))
        stage.tap()
        app.buttons["tracker.stage.selection"].tap()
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
        XCTAssertTrue(app.buttons["成功"].waitForNonExistence(timeout: 5))
        let resultUpdated = NSPredicate(format: "label == %@", "成功")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: resultUpdated, object: app.staticTexts["tracker.interview.result.value"])], timeout: 5), .completed)
        XCTAssertEqual(app.staticTexts["tracker.interview.result.value"].label, "成功")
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
        app.buttons["更多操作，" + name].tap()
        app.buttons["删除"].tap()
        tapAlertButton(app, identifier: "tracker.record.confirm")
    }

    @MainActor
    func testInterviewStatusArchiveRestoreAndDelete() {
        let app = launchLocalApp()
        app.tabBars.buttons.element(boundBy: 0).tap()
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
        let home = app.tabBars.buttons.element(boundBy: 0)
        home.tap()
        let searchReloaded = app.textFields["tracker.search"]
        searchReloaded.tap()
        searchReloaded.typeText(name + "\n")
        let more = app.buttons["更多操作，" + name]
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        more.tap()
        app.buttons["置顶"].tap()
        more.tap()
        XCTAssertTrue(app.buttons["取消置顶"].exists)
        app.buttons["归档"].tap()
        tapAlertButton(app, identifier: "取消")
        XCTAssertTrue(app.staticTexts[name].firstMatch.exists, "取消归档应保留首页记录")
        more.tap()
        app.buttons["归档"].tap()
        tapAlertButton(app, identifier: "tracker.record.confirm")
        capture(app, name: "after-archive-confirm")
        let removed = NSPredicate(format: "exists == false")
        let removedExpectation = expectation(for: removed, evaluatedWith: more)
        _ = XCTWaiter.wait(for: [removedExpectation], timeout: 5)
        if more.exists { capture(app, name: "archive-confirm-failed"); print(app.debugDescription) }
        XCTAssertFalse(more.exists)
        app.tabBars.buttons.element(boundBy: app.tabBars.buttons.count - 1).tap()
        app.buttons["tracker.profile.archive"].tap()
        let archivedMore = app.buttons["更多操作，" + name]
        XCTAssertTrue(archivedMore.waitForExistence(timeout: 5))
        capture(app, name: "archive-native-list")
        archivedMore.tap()
        app.buttons["恢复"].tap()
        tapAlertButton(app, identifier: "tracker.record.confirm")
        XCTAssertFalse(archivedMore.exists)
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
        more.tap()
        app.buttons["删除"].tap()
        tapAlertButton(app, identifier: "取消")
        XCTAssertTrue(more.exists, "取消删除应保留记录")
        more.tap()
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
        let app = launchLocalApp()
        let profileTab = app.tabBars.buttons.element(boundBy: app.tabBars.buttons.count - 1)
        profileTab.tap()
        app.buttons["tracker.profile.intention"].tap()
        let position = app.textFields["tracker.intention.position"]
        XCTAssertTrue(position.waitForExistence(timeout: 5))
        let desired = "体验设计-\(UUID().uuidString.prefix(4))"
        position.tap()
        let old = position.value as? String ?? ""
        if old != "如：高级前端工程师" {
            position.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count))
        }
        position.typeText("   ")
        XCTAssertFalse(app.buttons["tracker.intention.save"].isEnabled)
        position.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + desired)
        app.buttons["tracker.intention.cities"].tap()
        if !app.buttons["杭州"].isSelected { app.buttons["杭州"].tap() }
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts["杭州"].exists)
        app.buttons["tracker.intention.save"].tap()
        app.buttons["tracker.profile.intention"].tap()
        XCTAssertEqual(app.textFields["tracker.intention.position"].value as? String, desired)
        capture(app, name: "intention-native-form")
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
        let profile = app.tabBars.buttons.element(boundBy: app.tabBars.buttons.count - 1)
        profile.tap()
        let appearance = app.buttons["tracker.profile.appearance"]
        for _ in 0..<6 where !appearance.isHittable { app.swipeUp() }
        appearance.tap()
        app.buttons["tracker.appearance.dark"].tap()
        XCTAssertTrue(app.buttons["tracker.appearance.dark"].isSelected)
        app.tabBars.buttons.element(boundBy: 0).tap()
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
        app.tabBars.buttons.element(boundBy: app.tabBars.buttons.count - 1).tap()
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
        app.tabBars.buttons.element(boundBy: app.tabBars.buttons.count - 1).tap()
        let backup = app.buttons["tracker.profile.backup"]
        for _ in 0..<6 where !backup.isHittable { app.swipeUp() }
        backup.tap()
        let export = app.buttons["tracker.backup.export"]
        XCTAssertTrue(export.waitForExistence(timeout: 5))
        export.tap()
        let cancel = app.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", ["取消", "Cancel"]))
        XCTAssertTrue(cancel.firstMatch.waitForExistence(timeout: 10))
        capture(app, name: "backup-native-file-exporter")
        // 系统导出面板在当前位置以原生下拉手势关闭，不点击不可命中的辅助元素。
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.09))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)))
        XCTAssertTrue(export.waitForExistence(timeout: 5))
        XCTAssertTrue(export.isHittable)
    }

    @MainActor
    func testBackupFileRoundTripRestoresDeletedRecord() {
        let app = launchLocalApp()
        app.tabBars.buttons.element(boundBy: 0).tap()
        app.buttons["tracker.add"].tap()
        let token = String(UUID().uuidString.prefix(6))
        let name = "备份往返-" + token
        app.textFields["tracker.form.company"].tap()
        app.textFields["tracker.form.company"].typeText(name)
        app.textFields["tracker.form.position"].tap()
        app.textFields["tracker.form.position"].typeText("产品设计师")
        app.buttons["tracker.form.save"].tap()
        app.tabBars.buttons.element(boundBy: app.tabBars.buttons.count - 1).tap()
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
        app.tabBars.buttons.element(boundBy: 0).tap()
        searchForRecord(app, name: name)
        app.buttons["更多操作，" + name].tap()
        app.buttons["删除"].tap()
        tapAlertButton(app, identifier: "tracker.record.confirm")
        XCTAssertFalse(app.staticTexts[name].firstMatch.exists)
        app.tabBars.buttons.element(boundBy: app.tabBars.buttons.count - 1).tap()
        app.buttons["tracker.backup.import"].tap()
        let file = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", uniqueFilename)).firstMatch
        let browserTabs = app.tabBars["DOC.browsingModeTabBar"]
        if browserTabs.waitForExistence(timeout: 5), !browserTabs.buttons["浏览"].isSelected {
            browserTabs.buttons["浏览"].tap()
        }
        let local = app.cells["DOC.sidebar.item.我的iPhone"]
        if local.waitForExistence(timeout: 3) { local.tap() }
        if !file.waitForExistence(timeout: 10) { capture(app, name: "backup-import-file-browser"); print(app.debugDescription) }
        XCTAssertTrue(file.exists)
        XCTAssertTrue(file.isEnabled)
        file.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.22)).tap()
        XCTAssertTrue(app.buttons["tracker.backup.restore"].waitForExistence(timeout: 10))
        capture(app, name: "backup-review-real-file")
        app.buttons["tracker.backup.restore"].tap()
        let restored = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "恢复完成：")).firstMatch
        XCTAssertTrue(restored.waitForExistence(timeout: 10))
        tapAlertButton(app, identifier: "tracker.backup.alert.close")
        app.terminate()
        app.launch()
        app.tabBars.buttons.element(boundBy: 0).tap()
        searchForRecord(app, name: name)
        XCTAssertTrue(app.staticTexts[name].firstMatch.waitForExistence(timeout: 5))
        capture(app, name: "backup-restored-after-relaunch")
        app.buttons["更多操作，" + name].tap()
        app.buttons["删除"].tap()
        tapAlertButton(app, identifier: "tracker.record.confirm")
    }

    @MainActor
    func testJobFormJDTextImagesDiscardAndReload() {
        let app = launchLocalApp()
        app.tabBars.buttons.element(boundBy: 0).tap()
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
        let image = app.buttons["tracker.detail.jd.image.0"]
        scrollTo(app, element: image); image.tap()
        XCTAssertTrue(app.buttons["tracker.jd.preview.done"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["tracker.jd.preview.image"].exists)
        capture(app, name: "job-jd-image-real-preview")
        app.buttons["tracker.jd.preview.done"].tap()

        app.buttons["tracker.detail.edit"].tap()
        let menu = app.buttons["tracker.form.image.menu.0"]
        scrollTo(app, element: menu); menu.tap()
        app.buttons["tracker.form.image.remove"].tap()
        app.buttons["tracker.form.cancel"].tap()
        tapInnermostButton(app, identifier: "tracker.form.discard")
        XCTAssertTrue(image.waitForExistence(timeout: 5), "放弃草稿不能删除已保存的图片")
        app.terminate(); app.launch()
        app.tabBars.buttons.element(boundBy: 0).tap()
        searchForRecord(app, name: name)
        app.staticTexts[name].firstMatch.tap()
        scrollTo(app, element: image)
        XCTAssertTrue(image.exists)
        image.tap()
        XCTAssertTrue(app.buttons["tracker.jd.preview.done"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["tracker.jd.preview.image"].exists)
        capture(app, name: "job-jd-file-image-preview-after-relaunch")
        app.buttons["tracker.jd.preview.done"].tap()
        let text = app.staticTexts["tracker.detail.jd.text"]
        scrollTo(app, element: text)
        XCTAssertEqual(text.label, content)
        capture(app, name: "job-jd-both-preserved-after-relaunch")
        app.buttons["tracker.detail.edit"].tap()
        scrollTo(app, element: menu); menu.tap()
        app.buttons["tracker.form.image.remove"].tap()
        app.buttons["tracker.form.save"].tap()
        scrollTo(app, element: text)
        XCTAssertFalse(image.exists)
        XCTAssertEqual(text.label, content)
        capture(app, name: "job-jd-image-removed-text-kept")
        deleteMatrixRecord(app, name: name)
    }

    @MainActor
    func testPhotosPickerImportsImageAndDiscardKeepsLibraryUnchanged() {
        let app = launchLocalApp()
        app.tabBars.buttons.element(boundBy: 0).tap()
        app.buttons["tracker.add"].tap()
        let name = "照片闭环-\(UUID().uuidString.prefix(6))"
        let company = app.textFields["tracker.form.company"]
        let position = app.textFields["tracker.form.position"]
        XCTAssertTrue(company.waitForExistence(timeout: 5))
        company.tap(); company.typeText(name)
        position.tap(); position.typeText("产品设计师")
        app.buttons["tracker.form.keyboard.done"].tap()

        // 先取消系统面板，确保没有把取消解释成导入成功。
        let photos = app.buttons["tracker.form.images.photos"]
        scrollTo(app, element: photos); photos.tap()
        XCTAssertTrue(photoTile(app).waitForExistence(timeout: 8))
        let cancel = app.buttons.matching(NSPredicate(format: "label IN %@ AND identifier != %@", ["取消", "Cancel"], "tracker.form.cancel")).firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        XCTAssertTrue(cancel.isHittable); cancel.tap()
        XCTAssertTrue(photoTile(app).waitForNonExistence(timeout: 5), "系统照片面板必须真正关闭")
        XCTAssertTrue(photos.waitForExistence(timeout: 5))
        let draftImage = app.buttons["tracker.form.image.preview.0"]
        XCTAssertFalse(draftImage.exists)

        choosePhoto(app)
        XCTAssertTrue(draftImage.waitForExistence(timeout: 10))
        capture(app, name: "job-photos-imported-draft")
        app.buttons["tracker.form.cancel"].tap()
        tapInnermostButton(app, identifier: "tracker.form.discard")
        XCTAssertTrue(app.buttons["tracker.add"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts[name].exists, "放弃草稿不能创建职位")

        // 重新填写真实表单、重新走系统照片选择；不复用已放弃的图片草稿。
        app.buttons["tracker.add"].tap()
        XCTAssertTrue(company.waitForExistence(timeout: 5))
        XCTAssertFalse(draftImage.exists, "新草稿不能继承放弃的图片")
        company.tap(); company.typeText(name)
        position.tap(); position.typeText("产品设计师")
        app.buttons["tracker.form.keyboard.done"].tap()
        choosePhoto(app)
        XCTAssertTrue(draftImage.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["tracker.form.save"].isEnabled)
        app.buttons["tracker.form.save"].tap()
        let search = app.textFields["tracker.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        if let existing = search.value as? String, existing != search.placeholderValue {
            search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: existing.count))
        }
        search.typeText(name + "\n")
        let record = app.staticTexts[name].firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 5)); record.tap()
        let image = app.buttons["tracker.detail.jd.image.0"]
        scrollTo(app, element: image); image.tap()
        XCTAssertTrue(app.buttons["tracker.jd.preview.done"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["tracker.jd.preview.image"].exists)
        capture(app, name: "job-photos-saved-image-preview")
        app.buttons["tracker.jd.preview.done"].tap()

        app.terminate(); app.launch()
        app.tabBars.buttons.element(boundBy: 0).tap()
        searchForRecord(app, name: name)
        XCTAssertTrue(record.waitForExistence(timeout: 5)); record.tap()
        scrollTo(app, element: image); image.tap()
        XCTAssertTrue(app.buttons["tracker.jd.preview.done"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["tracker.jd.preview.image"].exists)
        capture(app, name: "job-photos-image-preview-after-relaunch")
        app.buttons["tracker.jd.preview.done"].tap()
        deleteMatrixRecord(app, name: name)
    }

    @MainActor
    func testJDMultipleSystemFilesReorderRemoveAndRelaunch() {
        let app = launchLocalApp()
        let name = beginMatrixDraft(app, prefix: "JD多图")
        let text = "三图顺序与取消移除必须保留的 JD：" + name
        let jd = app.buttons["tracker.form.jd.text"]
        matrixScrollTo(app, element: jd); jd.tap()
        let editor = app.textViews["tracker.form.jd.editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.tap(); editor.typeText(text)
        app.buttons["tracker.form.jd.done"].tap()
        let files = app.buttons["tracker.form.images.files"]
        matrixScrollTo(app, element: files); files.tap()
        captureJDBoundary(app, name: "multi-files-open")
        chooseLocalFiles(app, filenames: ["JD-Matrix-A.png", "JD-Matrix-B.png", "JD-Matrix-C.png"])
        captureJDBoundary(app, name: "multi-import-returned")
        // Form virtualizes rows; verify all three by visiting each real preview in order.
        let initialOrder = captureMatrixPreviews(app, prefix: "multi-import", count: 3, editing: true)
        XCTAssertTrue(app.buttons["tracker.form.image.preview.2"].exists)
        print("JD_ACTUAL_SYSTEM_ORDER \(name) S=\(initialOrder)")
        XCTAssertEqual(Set(initialOrder), Set([0, 1, 2]), "系统真实返回的三张图片必须各出现一次")
        app.buttons["tracker.form.save"].tap()
        jdHome(app, boundary: "multi-first-save-home")
        openMatrixRecord(app, name: name)
        captureJDBoundary(app, name: "multi-first-save-detail")
        app.terminate(); app.launch()
        jdHome(app, boundary: "multi-first-relaunch-home")
        openMatrixRecord(app, name: name)
        captureJDBoundary(app, name: "multi-first-relaunch-detail")
        captureMatrixPreviews(app, prefix: "multi-first-relaunch", count: 3, editing: false, colors: initialOrder)
        // 移除仅修改草稿；取消并放弃修改后仍应是完整 S。
        app.buttons["tracker.detail.edit"].tap()
        let last = app.buttons["tracker.form.image.menu.2"]
        matrixScrollTo(app, element: last); last.tap(); app.buttons["tracker.form.image.remove"].tap()
        XCTAssertFalse(app.buttons["tracker.form.image.preview.2"].exists)
        captureJDBoundary(app, name: "multi-remove-draft")
        app.buttons["tracker.form.cancel"].tap()
        tapInnermostButton(app, identifier: "tracker.form.discard")
        XCTAssertTrue(app.buttons["tracker.form.save"].waitForNonExistence(timeout: 5))
        captureJDBoundary(app, name: "multi-remove-cancelled")
        captureMatrixPreviews(app, prefix: "multi-cancel-preserved", count: 3, editing: false, colors: initialOrder)
        app.buttons["tracker.detail.edit"].tap()
        let menu = app.buttons["tracker.form.image.menu.0"]
        matrixScrollTo(app, element: menu); menu.tap(); app.buttons["下移"].tap()
        captureJDBoundary(app, name: "multi-first-moved-down")
        matrixScrollTo(app, element: last); last.tap(); app.buttons["上移"].tap()
        captureJDBoundary(app, name: "multi-last-moved-up")
        // S 使用零起始下标：[S0,S1,S2] → [S1,S0,S2] → [S1,S2,S0] → [S1,S2]。
        matrixScrollTo(app, element: last); last.tap(); app.buttons["tracker.form.image.remove"].tap()
        XCTAssertFalse(app.buttons["tracker.form.image.preview.2"].exists)
        captureMatrixPreviews(app, prefix: "multi-reordered-removed", count: 2, editing: true, colors: [initialOrder[1], initialOrder[2]])
        app.buttons["tracker.form.save"].tap()
        jdHome(app, boundary: "multi-second-save-home")
        app.terminate(); app.launch()
        jdHome(app, boundary: "multi-second-relaunch-home")
        openMatrixRecord(app, name: name)
        captureJDBoundary(app, name: "multi-second-relaunch-detail")
        XCTAssertFalse(app.buttons["tracker.detail.jd.image.2"].exists)
        captureMatrixPreviews(app, prefix: "multi-final-relaunch", count: 2, editing: false, colors: [initialOrder[1], initialOrder[2]])
        let savedText = app.staticTexts["tracker.detail.jd.text"]
        matrixScrollTo(app, element: savedText)
        XCTAssertEqual(savedText.label, text)
        XCTAssertFalse(app.buttons["tracker.detail.jd.image.2"].exists)
        captureJDBoundary(app, name: "multi-final-text-preserved")
        deleteMatrixRecord(app, name: name)
        captureJDBoundary(app, name: "multi-own-record-deleted")
    }

    @MainActor
    private func captureJDBoundary(_ app: XCUIApplication, name: String) {
        capture(app, name: name)
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = name + "-tree"
        tree.lifetime = .keepAlways
        add(tree)
    }

    @MainActor
    private func jdHome(_ app: XCUIApplication, boundary: String) {
        XCTAssertTrue(app.buttons["tracker.form.save"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["tracker.jd.preview.done"].waitForNonExistence(timeout: 5))
        if app.buttons["tracker.detail.edit"].exists {
            let back = app.navigationBars.buttons["BackButton"]
            XCTAssertTrue(back.waitForExistence(timeout: 5)); back.tap()
        }
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
        app.tabBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.textFields["tracker.search"].waitForExistence(timeout: 5))
        captureJDBoundary(app, name: boundary)
    }

    @MainActor
    func testJDBadSystemFileErrorDismissAndReimport() {
        let app = launchLocalApp()
        let name = beginMatrixDraft(app, prefix: "JD坏图恢复")
        let jd = app.buttons["tracker.form.jd.text"]
        matrixScrollTo(app, element: jd); jd.tap()
        app.textViews["tracker.form.jd.editor"].tap()
        app.textViews["tracker.form.jd.editor"].typeText("坏图后必须保留的真实草稿")
        app.buttons["tracker.form.jd.done"].tap()
        let files = app.buttons["tracker.form.images.files"]
        matrixScrollTo(app, element: files); files.tap()
        chooseLocalFiles(app, filenames: ["JD-Matrix-Bad.png"], expected: "tracker.form.alert.close")
        XCTAssertTrue(app.alerts.staticTexts["图片无法读取或超过 25 MB，请重新选择。"].exists)
        capture(app, name: "bad-file-real-import-error")
        tapAlertButton(app, identifier: "tracker.form.alert.close")
        XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["tracker.form.image.preview.0"].exists)
        matrixScrollTo(app, element: files); files.tap()
        chooseLocalFiles(app, filenames: ["JD-Matrix-A.png"])
        captureMatrixPreviews(app, prefix: "bad-file-recovered", count: 1, editing: true)
        app.buttons["tracker.form.save"].tap()
        app.terminate(); app.launch(); openMatrixRecord(app, name: name)
        captureMatrixPreviews(app, prefix: "bad-file-recovered-relaunch", count: 1, editing: false)
        let text = app.staticTexts["tracker.detail.jd.text"]
        matrixScrollTo(app, element: text)
        XCTAssertEqual(text.label, "坏图后必须保留的真实草稿")
        deleteMatrixRecord(app, name: name)
    }

    @MainActor
    func testJDWorkflowAndDateEditingPersist() {
        let app = launchLocalApp()
        let name = beginMatrixDraft(app, prefix: "JD日期流程")
        let include = app.switches["tracker.form.date.include"]
        reachMatrixElement(app, include)
        XCTAssertEqual(include.value as? String, "0")
        XCTAssertFalse(app.datePickers["tracker.form.date"].exists)
        selectMatrixPicker(app, id: "tracker.form.template", option: "中国校招")
        selectMatrixPicker(app, id: "tracker.form.stage", option: "群面")
        app.buttons["tracker.form.save"].tap()
        app.terminate(); app.launch(); openMatrixRecord(app, name: name)
        XCTAssertTrue(app.staticTexts["群面"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["tracker.detail.edit"].tap()
        reachMatrixElement(app, include)
        XCTAssertEqual(include.value as? String, "0")
        toggleMatrixSwitch(include, to: "1")
        let date = app.datePickers["tracker.form.date"]
        reachMatrixElement(app, date)
        XCTAssertTrue(date.exists)
        date.tap()
        capture(app, name: "date-system-calendar-open")
        let day = app.buttons.matching(NSPredicate(format: "label MATCHES %@", "[0-9]+月15日 .*")).firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: 5))
        day.tap()
        // 日期选择后先点系统的弹层关闭区域，再使用流程菜单。
        app.buttons["PopoverDismissRegion"].tap()
        let editedDate = date.otherElements.firstMatch.value as? String
        XCTAssertTrue(editedDate?.contains("15日") == true)
        selectMatrixPicker(app, id: "tracker.form.template", option: "国际招聘")
        selectMatrixPicker(app, id: "tracker.form.stage", option: "招聘初筛")
        capture(app, name: "date-present-international-draft")
        app.buttons["tracker.form.save"].tap()
        app.terminate(); app.launch(); openMatrixRecord(app, name: name)
        XCTAssertTrue(app.staticTexts["招聘初筛"].firstMatch.waitForExistence(timeout: 5))
        capture(app, name: "date-present-international-relaunch")
        app.buttons["tracker.detail.edit"].tap()
        reachMatrixElement(app, include)
        XCTAssertEqual(include.value as? String, "1")
        XCTAssertEqual(date.otherElements.firstMatch.value as? String, editedDate)
        XCTAssertTrue(app.buttons["tracker.form.template"].label.contains("国际招聘"))
        capture(app, name: "date-edited-relaunch-form")
        toggleMatrixSwitch(include, to: "0")
        XCTAssertFalse(date.exists)
        selectMatrixPicker(app, id: "tracker.form.template", option: "中国校招")
        selectMatrixPicker(app, id: "tracker.form.stage", option: "一面")
        app.buttons["tracker.form.save"].tap()
        app.terminate(); app.launch(); openMatrixRecord(app, name: name)
        XCTAssertTrue(app.staticTexts["一面"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["tracker.detail.edit"].tap()
        reachMatrixElement(app, include)
        XCTAssertEqual(include.value as? String, "0")
        XCTAssertFalse(date.exists)
        XCTAssertTrue(app.buttons["tracker.form.template"].label.contains("中国校招"))
        capture(app, name: "date-removed-campus-relaunch")
        app.buttons["tracker.form.cancel"].tap()
        deleteMatrixRecord(app, name: name)
    }

    @MainActor func testJDSELightDefault() { runJDVisualMatrix(dark: false, large: false) }
    @MainActor func testJDSEDarkDefault() { runJDVisualMatrix(dark: true, large: false) }
    @MainActor func testJDSELightAccessibilityMaximum() { runJDVisualMatrix(dark: false, large: true) }
    @MainActor func testJDSEDarkAccessibilityMaximum() { runJDVisualMatrix(dark: true, large: true) }

    @MainActor
    private func runJDVisualMatrix(dark: Bool, large: Bool) {
        let app = launchLocalApp(contentSize: large ? "UICTContentSizeCategoryAccessibilityXXXL" : nil)
        app.tabBars.buttons.element(boundBy: app.tabBars.buttons.count - 1).tap()
        let appearance = app.buttons["tracker.profile.appearance"]
        matrixScrollTo(app, element: appearance); appearance.tap()
        app.buttons[dark ? "tracker.appearance.dark" : "tracker.appearance.light"].tap()
        app.tabBars.buttons.element(boundBy: 0).tap()
        let mode = "SE-\(dark ? "dark" : "light")-\(large ? "AXXXL" : "default")"
        let name = beginMatrixDraft(app, prefix: mode)
        capture(app, name: mode + "-form-top-keyboard-dismissed")
        selectMatrixPicker(app, id: "tracker.form.template", option: "中国校招")
        selectMatrixPicker(app, id: "tracker.form.stage", option: "一面")
        let include = app.switches["tracker.form.date.include"]
        reachMatrixElement(app, include); toggleMatrixSwitch(include, to: "1")
        capture(app, name: mode + "-progress-date")
        let url = app.textFields["tracker.form.url"]
        matrixScrollTo(app, element: url); url.tap(); url.typeText("https://example.com/job/qa")
        app.buttons["tracker.form.keyboard.done"].tap()
        let jd = app.buttons["tracker.form.jd.text"]
        matrixScrollTo(app, element: jd); jd.tap()
        let editor = app.textViews["tracker.form.jd.editor"]
        editor.tap(); editor.typeText("职责：梳理真实用户需求，设计可访问的求职体验。\n要求：跨团队沟通与原生应用开发经验。")
        capture(app, name: mode + "-jd-text-keyboard")
        app.buttons["tracker.form.jd.done"].tap()
        let files = app.buttons["tracker.form.images.files"]
        matrixScrollTo(app, element: files); files.tap()
        chooseLocalFiles(app, filenames: ["JD-Matrix-B.png"])
        captureMatrixPreviews(app, prefix: mode + "-draft", count: 1, editing: true)
        let notes = app.textFields["tracker.form.notes"]
        matrixScrollTo(app, element: notes); notes.tap(); notes.typeText("窄屏与辅助字号验收备注")
        app.buttons["tracker.form.keyboard.done"].tap()
        let person = app.textFields["tracker.form.contact.person"]
        matrixScrollTo(app, element: person); person.tap(); person.typeText("QA合成联系人")
        app.buttons["tracker.form.keyboard.done"].tap()
        let phone = app.textFields["tracker.form.contact.phone"]
        matrixScrollTo(app, element: phone)
        capture(app, name: mode + "-form-bottom")
        XCTAssertTrue(app.buttons["tracker.form.save"].isHittable)
        app.buttons["tracker.form.save"].tap()
        app.terminate(); app.launch(); openMatrixRecord(app, name: name)
        capture(app, name: mode + "-detail-top-relaunch")
        captureMatrixPreviews(app, prefix: mode + "-detail-relaunch", count: 1, editing: false)
        let text = app.staticTexts["tracker.detail.jd.text"]
        matrixScrollTo(app, element: text)
        XCTAssertTrue(text.label.contains("真实用户需求"))
        capture(app, name: mode + "-detail-jd-text")
        if large {
            matrixSwipe(app, up: true)
            capture(app, name: mode + "-detail-jd-text-continued")
        }
        app.buttons["tracker.detail.edit"].tap()
        reachMatrixElement(app, app.buttons["tracker.form.template"])
        capture(app, name: mode + "-edit-relaunch")
        reachMatrixElement(app, app.switches["tracker.form.date.include"])
        XCTAssertEqual(app.switches["tracker.form.date.include"].value as? String, "1")
        capture(app, name: mode + "-edit-date-relaunch")
        app.buttons["tracker.form.cancel"].tap()
        deleteMatrixRecord(app, name: name)
    }

    @MainActor
    private func beginMatrixDraft(_ app: XCUIApplication, prefix: String) -> String {
        app.tabBars.buttons.element(boundBy: 0).tap()
        app.buttons["tracker.add"].tap()
        let name = prefix + "-" + UUID().uuidString
        let company = app.textFields["tracker.form.company"]
        XCTAssertTrue(company.waitForExistence(timeout: 5))
        company.tap(); company.typeText(name)
        app.textFields["tracker.form.position"].tap()
        app.textFields["tracker.form.position"].typeText("高级产品体验设计与无障碍工程岗位")
        app.buttons["tracker.form.keyboard.done"].tap()
        return name
    }

    @MainActor
    private func reachMatrixElement(_ app: XCUIApplication, _ element: XCUIElement) {
        let top = app.textFields["tracker.form.company"]
        for _ in 0..<40 {
            if matrixIsVisible(app, element) { return }
            if top.exists && top.isHittable { break }
            matrixSwipe(app, up: false)
        }
        matrixScrollTo(app, element: element)
    }

    @MainActor
    private func matrixScrollContainer(_ app: XCUIApplication) -> XCUIElement {
        // 在前景原生 Form/List 内滚动，避免全屏手势命中 sheet 外的底层页面。
        let lists = app.collectionViews
        return lists.count > 0 ? lists.element(boundBy: lists.count - 1) : app
    }

    @MainActor
    private func matrixSwipe(_ app: XCUIApplication, up: Bool) {
        let container = matrixScrollContainer(app)
        // 沿表单右侧留白短距离拖动并停稳，避免大字号下惯性滚过整行或拖选文本。
        let start = container.coordinate(withNormalizedOffset: CGVector(dx: 0.96, dy: up ? 0.72 : 0.4))
        let end = container.coordinate(withNormalizedOffset: CGVector(dx: 0.96, dy: up ? 0.4 : 0.72))
        start.press(forDuration: 0.01, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
    }

    @MainActor
    private func matrixIsVisible(_ app: XCUIApplication, _ element: XCUIElement) -> Bool {
        guard element.exists && element.isHittable else { return false }
        let frame = element.frame
        // 大字号下整行可命中，并不代表右侧开关/菜单也位于安全区内。
        let bottom: CGFloat
        if app.buttons["tracker.form.save"].exists {
            bottom = app.frame.maxY - 12
        } else if app.tabBars.firstMatch.exists {
            bottom = app.tabBars.firstMatch.frame.minY - 12
        } else {
            bottom = app.frame.maxY - 12
        }
        if frame.height > bottom - 120 {
            return frame.minY < bottom - 44 && frame.maxY > 164
        }
        return frame.minY >= 120 && frame.maxY <= bottom
    }

    @MainActor
    private func matrixScrollTo(_ app: XCUIApplication, element: XCUIElement) {
        for _ in 0..<40 {
            if matrixIsVisible(app, element) { return }
            let above = element.exists && element.frame.minY < 120
            matrixSwipe(app, up: !above)
        }
        capture(app, name: "matrix-unreachable-element")
        print(app.debugDescription)
        XCTAssertTrue(element.exists && element.isHittable)
    }

    @MainActor
    private func toggleMatrixSwitch(_ element: XCUIElement, to value: String) {
        print("MATRIX_SWITCH frame=\(element.frame) before=\(String(describing: element.value))")
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 3), .completed, "开关应在继续编辑前实际改变")
    }

    @MainActor
    private func selectMatrixPicker(_ app: XCUIApplication, id: String, option: String) {
        let picker = app.descendants(matching: .any).matching(identifier: id).firstMatch
        reachMatrixElement(app, picker); picker.tap()
        let choice = app.buttons[option]
        XCTAssertTrue(choice.waitForExistence(timeout: 5)); choice.tap()
    }

    @MainActor
    private func openMatrixRecord(_ app: XCUIApplication, name: String) {
        app.tabBars.buttons.element(boundBy: 0).tap()
        let search = app.textFields["tracker.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        if let existing = search.value as? String, existing != search.placeholderValue {
            search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: existing.count))
        }
        search.typeText(name + "\n")
        let record = app.staticTexts[name].firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 5)); record.tap()
    }

    @MainActor
    private func deleteMatrixRecord(_ app: XCUIApplication, name: String) {
        app.terminate(); app.launch()
        app.tabBars.buttons.element(boundBy: 0).tap()
        searchForRecord(app, name: name)
        app.buttons["更多操作，" + name].tap(); app.buttons["删除"].tap()
        tapAlertButton(app, identifier: "tracker.record.confirm")
        XCTAssertTrue(app.staticTexts[name].firstMatch.waitForNonExistence(timeout: 5))
    }

    @MainActor
    @discardableResult
    private func captureMatrixPreviews(_ app: XCUIApplication, prefix: String, count: Int, editing: Bool, colors: [Int]? = nil) -> [Int] {
        var actual: [Int] = []
        for i in 0..<count {
            let image = app.buttons[(editing ? "tracker.form.image.preview." : "tracker.detail.jd.image.") + String(i)]
            if i == 0 { reachMatrixElement(app, image) }
            else { matrixScrollTo(app, element: image) }
            captureJDBoundary(app, name: prefix + "-list-" + String(i))
            image.tap()
            let done = app.buttons["tracker.jd.preview.done"]
            let presented = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                done.exists && done.isHittable && done.frame.minY < 180
                    && app.descendants(matching: .any)["tracker.jd.preview.image"].exists
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [presented], timeout: 20), .completed,
                           "预览内容与完成按钮应在弹层转场结束后可访问")
            XCTAssertTrue(done.exists)
            captureJDBoundary(app, name: prefix + "-preview-" + String(i))
            let color = matrixPreviewColor(app)
            actual.append(color)
            if let colors { XCTAssertEqual(color, colors[i], "真实预览的图片顺序应保持一致") }
            app.buttons["tracker.jd.preview.done"].tap()
            XCTAssertTrue(app.buttons["tracker.jd.preview.done"].waitForNonExistence(timeout: 5))
            XCTAssertTrue(image.waitForExistence(timeout: 5))
            captureJDBoundary(app, name: prefix + "-closed-" + String(i))
        }
        return actual
    }

    @MainActor
    private func matrixPreviewColor(_ app: XCUIApplication) -> Int {
        // 合成 PNG 的中心是纯红/绿/蓝。读取真实预览截图，校验顺序而非只计数。
        let image = app.screenshot().image.cgImage!
        let sample = image.cropping(to: CGRect(x: image.width / 2, y: image.height / 2, width: 1, height: 1))!
        var rgba = [UInt8](repeating: 0, count: 4)
        rgba.withUnsafeMutableBytes { bytes in
            let context = CGContext(data: bytes.baseAddress, width: 1, height: 1, bitsPerComponent: 8,
                                    bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
            context.draw(sample, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        let channel = (0..<3).max { rgba[$0] < rgba[$1] }!
        print("MATRIX_PREVIEW_RGBA \(rgba) channel=\(channel)")
        XCTAssertGreaterThan(Int(rgba[channel]), Int(rgba[(channel + 1) % 3]) + 60)
        XCTAssertGreaterThan(Int(rgba[channel]), Int(rgba[(channel + 2) % 3]) + 60)
        return channel
    }

    @MainActor
    private func chooseLocalFiles(_ app: XCUIApplication, filenames: [String], expected: String = "tracker.form.image.preview.0") {
        let tabs = app.tabBars["DOC.browsingModeTabBar"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        let browse = tabs.buttons["浏览"]
        if !browse.isSelected { browse.tap() }
        let local = app.cells["DOC.sidebar.item.我的iPhone"]
        if !local.waitForExistence(timeout: 2) { browse.tap() }
        XCTAssertTrue(local.waitForExistence(timeout: 5)); local.tap()
        // 首张被选中后，系统会将底部浏览栏换为多选工具栏；预先记录可见边界。
        let fileBottom = tabs.frame.minY
        print("MATRIX_FILES_LIMIT \(fileBottom)")
        let fileView = app.collectionViews["File View"]
        XCTAssertTrue(fileView.waitForExistence(timeout: 5))
        let targets = filenames.map { filename in
            let stem = (filename as NSString).deletingPathExtension
            return fileView.cells.matching(NSPredicate(format: "label BEGINSWITH %@", stem + ",")).firstMatch
        }
        captureJDBoundary(app, name: "matrix-system-files-before-selection")
        for (index, file) in targets.enumerated() {
            XCTAssertTrue(file.waitForExistence(timeout: 10))
            for _ in 0..<8 {
                if file.isHittable && file.frame.maxY < fileBottom - 12 { break }
                matrixSwipe(app, up: true)
            }
            XCTAssertTrue(file.isHittable)
            print("JD_FILE_SELECTION before \(filenames[index]) selected=\(file.isSelected)")
            if !file.isSelected { file.tap() }
            let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: file)
            XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 10), .completed)
            captureJDBoundary(app, name: "matrix-system-file-selected-" + filenames[index])
        }
        // Files can retain selection state. Reconcile only these explicit QA files through UI.
        for file in targets where !file.isSelected {
            XCTAssertTrue(file.isHittable); file.tap()
            let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: file)
            XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 10), .completed)
        }
        XCTAssertTrue(targets.allSatisfy { $0.isSelected }, "打开前每个指定系统文件都必须 Selected")
        XCTAssertEqual(fileView.cells.allElementsBoundByIndex.filter { $0.isSelected }.count, filenames.count,
                       "不能把点击次数当成真实选择数量，也不能导入其他残留文件")
        captureJDBoundary(app, name: "matrix-system-files-selected-" + filenames.joined(separator: "+"))
        let open = app.buttons.matching(NSPredicate(format: "label IN %@", ["打开", "Open"])).firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 5)); open.tap()
        XCTAssertTrue(app.buttons[expected].waitForExistence(timeout: 10))
    }

    @MainActor
    private func photoTile(_ app: XCUIApplication) -> XCUIElement {
        // HANDOFF 的真实系统树：Image / PXGGridLayout-Info / 照片, …（ASCII 逗号）。
        app.images.matching(NSPredicate(format: "identifier == %@ AND label BEGINSWITH %@", "PXGGridLayout-Info", "照片,")).firstMatch
    }

    @MainActor
    private func choosePhoto(_ app: XCUIApplication) {
        let photos = app.buttons["tracker.form.images.photos"]
        scrollTo(app, element: photos); photos.tap()
        let tile = photoTile(app)
        if !tile.waitForExistence(timeout: 8) { capture(app, name: "job-photos-picker-state"); print(app.debugDescription) }
        XCTAssertTrue(tile.exists)
        print(app.debugDescription)
        // 系统首次使用提示是可关闭的真实节点；不点任意坐标或容器中心。
        let onboardingClose = app.buttons.matching(NSPredicate(format: "label == %@", "关闭")).firstMatch
        if onboardingClose.exists && onboardingClose.isHittable { onboardingClose.tap() }
        for identifier in ["photos_sectioned_layout", "PXAssetsSectionLayout-Group", "PXZoomablePhotosLayout-Group", "PXGZoomLayout-Group", "PXGDecoratingLayout-Group"] {
            for parent in app.otherElements.matching(identifier: identifier).allElementsBoundByIndex {
                print("PHOTO_ANCESTOR \(identifier) hittable=\(parent.isHittable)")
            }
        }
        let tiles = app.images.matching(NSPredicate(format: "identifier == %@ AND label BEGINSWITH %@", "PXGGridLayout-Info", "照片,"))
        let parents = app.otherElements.matching(identifier: "PXGGridLayout-Group").containing(.image, identifier: "PXGGridLayout-Info")
        for parent in parents.allElementsBoundByIndex { print("PHOTO_PARENT hittable=\(parent.isHittable) \(parent.debugDescription)") }
        // iOS 26 的图块自身没有命中点；使用树中已证实可操作的分区父节点。
        // 由 XCTest 决定节点命中点，不构造坐标；后续必须真实出现选中和导入结果。
        let section = app.otherElements["photos_sectioned_layout"]
        let visibleTile = tiles.allElementsBoundByIndex.first { $0.isHittable }
            ?? (section.exists && section.isHittable ? section : nil)
        XCTAssertNotNil(visibleTile, "必须使用真实可点击的照片节点")
        guard let visibleTile else { return }
        visibleTile.tap()
        let add = app.buttons.matching(NSPredicate(format: "label IN %@", ["添加", "Add", "完成", "Done"])).firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5)); add.tap()
        XCTAssertTrue(app.buttons["tracker.form.image.preview.0"].waitForExistence(timeout: 10))
    }

    @MainActor
    private func scrollTo(_ app: XCUIApplication, element: XCUIElement) {
        for _ in 0..<14 where !element.isHittable { app.swipeUp() }
        XCTAssertTrue(element.isHittable)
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
        app.tabBars.buttons.element(boundBy: app.tabBars.buttons.count - 1).tap()
        let library = app.buttons["tracker.profile.resumes"]
        for _ in 0..<6 where !library.isHittable { app.swipeUp() }
        XCTAssertTrue(library.isHittable)
        library.tap()
        XCTAssertTrue(app.navigationBars["简历管理"].waitForExistence(timeout: 5))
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
        app.tabBars.buttons.element(boundBy: app.tabBars.buttons.count - 1).tap()
        let appearance = app.buttons["tracker.profile.appearance"]
        for _ in 0..<6 where !appearance.isHittable { app.swipeUp() }
        appearance.tap()
        app.buttons["tracker.appearance.dark"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let library = app.buttons["tracker.profile.resumes"]
        for _ in 0..<6 where !library.isHittable { app.swipeDown() }
        library.tap()
        XCTAssertTrue(app.navigationBars["简历管理"].waitForExistence(timeout: 5))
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
        app.tabBars.buttons.element(boundBy: app.tabBars.buttons.count - 1).tap()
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

        app.tabBars.buttons.element(boundBy: 0).tap()
        app.buttons["tracker.add"].tap()
        app.textFields["tracker.form.company"].tap()
        app.textFields["tracker.form.company"].typeText(name)
        app.textFields["tracker.form.position"].tap()
        app.textFields["tracker.form.position"].typeText("设计师")
        app.buttons["tracker.form.save"].tap()
        searchForRecord(app, name: name)
        app.staticTexts[name].firstMatch.tap()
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
        app.tabBars.buttons.element(boundBy: 0).tap()
        searchForRecord(app, name: name)
        app.staticTexts[name].firstMatch.tap()
        for _ in 0..<8 where !preview.isHittable { app.swipeUp() }
        XCTAssertTrue(preview.isHittable, "重启后职位仍关联替换后的文件")
        capture(app, name: "resume-association-after-relaunch")
        select.tap()
        app.buttons["tracker.resume.unlink"].tap()
        XCTAssertTrue(select.waitForExistence(timeout: 5))
        XCTAssertFalse(preview.exists)
        app.tabBars.buttons.element(boundBy: app.tabBars.buttons.count - 1).tap()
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
        let tabs = app.tabBars["DOC.browsingModeTabBar"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        let browse = tabs.buttons["浏览"]
        if !browse.isSelected { browse.tap() }
        let local = app.cells["DOC.sidebar.item.我的iPhone"]
        // 文件面板会保留上次滚动位置；回到“浏览”根目录后明确进入本机位置。
        if !local.waitForExistence(timeout: 2) { browse.tap() }
        XCTAssertTrue(local.waitForExistence(timeout: 5))
        local.tap()
        // 系统“文件”隐藏扩展名；匹配实际文件格的名称和类型组合。
        let stem = (filename as NSString).deletingPathExtension
        let file = app.cells.matching(NSPredicate(format: "label BEGINSWITH %@", stem + ",")).firstMatch
        if !file.waitForExistence(timeout: 10) { capture(app, name: "resume-file-picker-state"); print(app.debugDescription) }
        XCTAssertTrue(file.exists)
        for _ in 0..<4 {
            let iconY = file.frame.minY + file.frame.height * 0.22
            if file.isHittable && iconY < tabs.frame.minY - 12 { break }
            app.swipeUp()
        }
        XCTAssertTrue(file.isHittable)
        XCTAssertLessThan(file.frame.minY + file.frame.height * 0.22, tabs.frame.minY - 12)
        capture(app, name: "resume-file-choice-" + stem)
        file.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.22)).tap()
        if multiple {
            let open = app.buttons.matching(NSPredicate(format: "label IN %@", ["打开", "Open"])).firstMatch
            if open.waitForExistence(timeout: 3) { open.tap() }
        }
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", selectedPrefix)).firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    private func tapInnermostButton(_ app: XCUIApplication, identifier: String) {
        let matches = app.buttons.matching(identifier: identifier)
        XCTAssertTrue(matches.firstMatch.waitForExistence(timeout: 5))
        matches.element(boundBy: matches.count - 1).tap()
    }

    @MainActor
    private func searchForRecord(_ app: XCUIApplication, name: String) {
        let search = app.textFields["tracker.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertTrue(search.isHittable, "搜索栏必须在可见区域，不能误点底部标签")
        search.tap()
        search.typeText(name + "\n")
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
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 8))
        return app
    }

    @MainActor
    private func capture(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
