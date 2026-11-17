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
        searchForRecord(app, name: name)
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
        searchForRecord(app, name: name)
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
