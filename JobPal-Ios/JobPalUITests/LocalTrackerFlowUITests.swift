import XCTest
import StoreKit
import StoreKitTest

/// 通过真实表单保存并重启 App，验证本地记录不依赖登录与测试数据注入。
final class LocalTrackerFlowUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testCreateRecordWithoutAccountPersistsAfterRelaunch() {
        let app = launchLocalApp()
        selectTab(app, identifier: "house.fill")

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
        searchForRecord(app, name: name)
        XCTAssertTrue(record.waitForExistence(timeout: 5), "重启后记录应仍然存在")
    }

    @MainActor
    func testLocalProfileCanBeSavedWithoutAccount() {
        let app = launchLocalApp()
        selectTab(app, identifier: "person.fill")
        app.buttons["tracker.profile.edit"].tap()
        let field = app.textFields["tracker.profile.name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let name = "本机同学-\(UUID().uuidString.prefix(4))"
        replaceInput(field, with: name)
        app.buttons["tracker.profile.save"].tap()
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5))
        capture(app, name: "profile-saved-locally")
        app.terminate()
        app.launch()
        selectTab(app, identifier: "person.fill")
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5))
    }

    @MainActor
    func testProgressNextActionAndInterviewPersistTogether() {
        let app = launchLocalApp()
        selectTab(app, identifier: "house.fill")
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
        let appliedNode = app.buttons["tracker.stage.node.applied"].firstMatch
        XCTAssertTrue(appliedNode.waitForExistence(timeout: 5))
        tapInnermostButton(app, identifier: "tracker.stage.node.applied")
        app.buttons["tracker.stage.save"].tap()
        XCTAssertTrue(app.buttons["tracker.stage.save"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["已投递"].firstMatch.waitForExistence(timeout: 5))

        app.buttons["tracker.detail.nextAction"].tap()
        let next = app.textFields["tracker.next.title"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        next.tap()
        next.typeText("准备项目介绍")
        app.buttons["tracker.next.save"].tap()
        XCTAssertTrue(app.staticTexts["准备项目介绍"].waitForExistence(timeout: 5))

        let addInterview = app.buttons["tracker.detail.addInterview"]
        scrollTo(app, element: addInterview, fromTop: true)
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
        XCTAssertTrue(app.buttons["tracker.interview.result.choice.success"].waitForExistence(timeout: 5))
        capture(app, name: "interview-result-choices")
        app.buttons["tracker.interview.result.cancel"].tap()
        XCTAssertTrue(app.buttons["tracker.interview.result.cancel"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["tracker.interview.result.value"].label, "无结果")
        recordResult.tap()
        tapInnermostButton(app, identifier: "tracker.interview.result.choice.success")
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
        goHome(app)
        let add = app.navigationBars.buttons["tracker.add"].firstMatch
        XCTAssertTrue(add.isHittable)
        add.tap()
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
        scrollTo(app, element: addInterview, fromTop: true)
        addInterview.tap()
        let saveInterview = app.buttons["tracker.interview.save"]
        saveInterview.tap()
        XCTAssertTrue(saveInterview.waitForNonExistence(timeout: 5))
        let interview = app.buttons["tracker.detail.interview.row"]
        scrollTo(app, element: interview, fromTop: true)
        interview.tap()

        let status = app.buttons["tracker.interview.status"]
        for _ in 0..<8 where !status.isHittable { app.swipeUp() }
        status.tap()
        tapInnermostButton(app, identifier: "已取消")
        let statusValue = app.staticTexts["tracker.interview.status.value"]
        for _ in 0..<6 where !statusValue.isHittable { app.swipeDown() }
        XCTAssertTrue(statusValue.label.hasSuffix("已取消"), statusValue.label)
        for _ in 0..<6 where !status.isHittable { app.swipeUp() }
        status.tap()
        tapInnermostButton(app, identifier: "已改期")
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
        selectTab(app, identifier: "person.fill")
        app.buttons["tracker.profile.archive"].tap()
        let archivedMore = app.buttons["更多操作，" + name]
        XCTAssertTrue(archivedMore.waitForExistence(timeout: 5))
        capture(app, name: "archive-native-list")
        archivedMore.tap()
        app.buttons["恢复"].tap()
        tapAlertButton(app, identifier: "tracker.record.confirm")
        XCTAssertFalse(archivedMore.exists)
        searchForRecord(app, name: name)
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        let restoredRecord = app.buttons[more.identifier.replacingOccurrences(of: "tracker.job.actions.", with: "tracker.job.open.")]
        scrollTo(app, element: restoredRecord, fromTop: true)
        restoredRecord.tap()
        XCTAssertTrue(app.navigationBars["职位详情"].waitForExistence(timeout: 5))
        scrollTo(app, element: interview, fromTop: true)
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
        selectTab(app, identifier: "person.fill")
        app.buttons["tracker.profile.intention"].tap()
        let position = app.textFields["tracker.intention.position"]
        XCTAssertTrue(position.waitForExistence(timeout: 5))
        let desired = "体验设计-\(UUID().uuidString.prefix(4))"
        position.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.95)).tap()
        let old = position.value as? String ?? ""
        let count = old == "如：高级前端工程师" ? 0 : old.count
        position.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: count) + "   ")
        XCTAssertEqual(position.value as? String, "   ")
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
        selectTab(app, identifier: "person.fill")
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
        selectTab(app, identifier: "house.fill")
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
        selectTab(app, identifier: "person.fill")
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
        selectTab(app, identifier: "person.fill")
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
        selectTab(app, identifier: "house.fill")
        app.buttons["tracker.add"].tap()
        let token = String(UUID().uuidString.prefix(6))
        let name = "备份往返-" + token
        app.textFields["tracker.form.company"].tap()
        app.textFields["tracker.form.company"].typeText(name)
        app.textFields["tracker.form.position"].tap()
        app.textFields["tracker.form.position"].typeText("产品设计师")
        app.buttons["tracker.form.save"].tap()
        selectTab(app, identifier: "person.fill")
        let backup = app.buttons["tracker.profile.backup"]
        for _ in 0..<6 where !backup.isHittable { app.swipeUp() }
        backup.tap()
        app.buttons["tracker.backup.export"].tap()
        let filename = app.textFields["DOCPicker.filenameTextField"]
        var filenameReady = filename.waitForExistence(timeout: 10)
        if !filenameReady {
            let picker = app.otherElements["Browse View (Picker)"]
            let navigation = app.navigationBars["FullDocumentManagerViewControllerNavigationBar"]
            let save = navigation.buttons.matching(NSPredicate(format: "label IN %@", ["保存", "Save"])).firstMatch
            if picker.exists && save.isHittable {
                // Files places the filename in a separate bottom overlay on iOS 26.
                capture(app, name: "backup-native-filename-bottom-bar")
                let window = app.windows.firstMatch
                let nameArea = CGVector(dx: window.frame.width * 0.42, dy: window.frame.height - 54)
                window.coordinate(withNormalizedOffset: .zero).withOffset(nameArea).tap()
            }
            let hierarchy = XCTAttachment(string: app.debugDescription)
            hierarchy.name = "backup-exporter-before-name-control"
            hierarchy.lifetime = .keepAlways
            add(hierarchy)
            filenameReady = filename.waitForExistence(timeout: 20)
        }
        XCTAssertTrue(filenameReady, "The real system filename control must appear before editing or saving a backup")
        let uniqueFilename = "JobPal-QA-" + token
        filename.tap()
        let keyboard = app.keyboards.firstMatch
        if !keyboard.waitForExistence(timeout: 3) {
            filename.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
        }
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "文件名输入应取得键盘焦点")
        replaceInput(filename, with: uniqueFilename)
        let exactName = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@ OR value == %@", uniqueFilename, uniqueFilename + ".json"), object: filename)
        XCTAssertEqual(XCTWaiter.wait(for: [exactName], timeout: 5), .completed, "The complete native filename must match before saving")
        let saveFile = app.buttons.matching(NSPredicate(format: "label IN %@", ["保存", "Save"])).firstMatch
        XCTAssertTrue(saveFile.isEnabled)
        capture(app, name: "backup-export-before-save")
        saveFile.tap()
        let saved = app.staticTexts["备份已保存到你选择的位置。"]
        if !saved.waitForExistence(timeout: 10) { capture(app, name: "backup-export-state"); print(app.debugDescription) }
        XCTAssertTrue(saved.exists)
        tapAlertButton(app, identifier: "tracker.backup.alert.close")
        selectTab(app, identifier: "house.fill")
        searchForRecord(app, name: name)
        app.buttons["更多操作，" + name].tap()
        app.buttons["删除"].tap()
        tapAlertButton(app, identifier: "tracker.record.confirm")
        XCTAssertFalse(app.staticTexts[name].firstMatch.exists)
        selectTab(app, identifier: "person.fill")
        app.buttons["tracker.backup.import"].tap()
        chooseLocalFile(app, filename: uniqueFilename + ".json", selectedPrefix: "tracker.backup.restore", selectionTimeout: 10)
        let reviewNavigation = app.navigationBars["核对备份内容"]
        let restore = reviewNavigation.buttons["tracker.backup.restore"].firstMatch
        XCTAssertTrue(restore.waitForExistence(timeout: 10))
        capture(app, name: "backup-review-real-file")
        XCTAssertTrue(restore.isHittable)
        let restoreFrame = restore.frame
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: restoreFrame.midX, dy: restoreFrame.midY)).tap()
        let restored = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "恢复完成：")).firstMatch
        XCTAssertTrue(restored.waitForExistence(timeout: 10))
        tapAlertButton(app, identifier: "tracker.backup.alert.close")
        app.terminate()
        app.launch()
        selectTab(app, identifier: "house.fill")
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
        selectTab(app, identifier: "house.fill")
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
        selectTab(app, identifier: "house.fill")
        searchForRecord(app, name: name)
        app.staticTexts[name].firstMatch.tap()
        scrollTo(app, element: image)
        XCTAssertTrue(image.exists)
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
        selectTab(app, identifier: "house.fill")
        app.buttons["tracker.add"].tap()
        let photos = app.buttons["tracker.form.images.photos"]
        scrollTo(app, element: photos); photos.tap()
        let tile = app.images.matching(identifier: "PXGGridLayout-Info").firstMatch
        if !tile.waitForExistence(timeout: 8) { capture(app, name: "job-photos-picker-state"); print(app.debugDescription) }
        XCTAssertTrue(tile.exists)
        XCTAssertTrue(app.frame.intersects(tile.frame))
        tile.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let add = app.buttons.matching(NSPredicate(format: "label IN %@", ["添加", "Add", "完成", "Done"])).firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        XCTAssertTrue(app.buttons["tracker.form.image.preview.0"].waitForExistence(timeout: 10))
        capture(app, name: "job-photos-imported-draft")
        app.buttons["tracker.form.cancel"].tap()
        tapInnermostButton(app, identifier: "tracker.form.discard")
        XCTAssertTrue(app.buttons["tracker.add"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func scrollTo(_ app: XCUIApplication, element: XCUIElement, fromTop: Bool = false, fullyVisible: Bool = false) {
        let origin = app.coordinate(withNormalizedOffset: .zero)
        func bounds() -> (CGFloat, CGFloat) {
            let top = app.navigationBars.allElementsBoundByIndex.last(where: { $0.isHittable })?.frame.maxY ?? 64
            let tab = app.tabBars.allElementsBoundByIndex.first(where: { $0.isHittable })?.frame.minY ?? app.frame.maxY
            let keyboard = app.keyboards.firstMatch
            let keyboardTop = keyboard.exists && keyboard.frame.height > 0 ? keyboard.frame.minY : app.frame.maxY
            return (top, min(tab, keyboardTop))
        }
        func drag(down: Bool, distance: CGFloat = 100) {
            let (top, bottom) = bounds()
            let mid = (top + bottom) / 2
            let amount = min(distance, max(30, (bottom - top) / 3))
            origin.withOffset(CGVector(dx: app.frame.width - 8, dy: mid + (down ? -amount : amount)))
                .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: app.frame.width - 8, dy: mid + (down ? amount : -amount))))
        }
        if fromTop && !(element.exists && element.isHittable) {
            for _ in 0..<5 { drag(down: true, distance: 160) }
        }
        for _ in 0..<35 {
            let (top, bottom) = bounds()
            if element.exists && element.isHittable {
                let fits = fullyVisible && element.frame.height < bottom - top - 8
                    ? element.frame.minY >= top + 4 && element.frame.maxY <= bottom - 4
                    : element.frame.midY > top && element.frame.midY < bottom
                if fits { return }
            }
            drag(down: element.exists && element.frame.minY < top)
        }
        capture(app, name: "unreachable-" + element.identifier)
        XCTFail("Cannot scroll to visible row: " + element.identifier)
    }

    @MainActor
    private func resumeAddButton(_ app: XCUIApplication) -> XCUIElement {
        let toolbar = app.buttons.matching(identifier: "tracker.resumes.add.toolbar").firstMatch
        return toolbar.exists ? toolbar : app.buttons["添加新简历"]
    }

    @MainActor
    private func replaceInput(_ field: XCUIElement, with value: String) {
        let app = XCUIApplication()
        field.tap()
        let keyboard = app.keyboards.firstMatch
        if !keyboard.waitForExistence(timeout: 2) { field.tap() }
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        let previous = field.value as? String ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: previous.count) + value)
    }

    @MainActor
    func testResumeDraftCanBeDiscardedAtAccessibilityTextSize() {
        let app = launchLocalApp(contentSize: "UICTContentSizeCategoryAccessibilityXXXL")
        selectTab(app, identifier: "person.fill")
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
        } else { resumeAddButton(app).tap() }
        let field = app.textFields["tracker.resumes.form.name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        capture(app, name: "resume-form-accessibility-text")
        field.tap()
        field.typeText("未保存的简历草稿")
        app.buttons["tracker.resumes.form.cancel"].tap()
        tapInnermostButton(app, identifier: "tracker.resumes.form.discard")
        XCTAssertTrue(resumeAddButton(app).waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["未保存的简历草稿"].exists)
    }

    @MainActor
    func testResumeLibraryAndFormRemainUsableInDarkAppearance() {
        let app = launchLocalApp()
        selectTab(app, identifier: "person.fill")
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
        } else { resumeAddButton(app).tap() }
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
        selectTab(app, identifier: "person.fill")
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
        let addResume = resumeAddButton(app).exists ? resumeAddButton(app) : app.buttons["添加新简历"]
        scrollTo(app, element: addResume); addResume.tap()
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

        selectTab(app, identifier: "house.fill")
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
        selectTab(app, identifier: "house.fill")
        searchForRecord(app, name: name)
        app.staticTexts[name].firstMatch.tap()
        for _ in 0..<8 where !preview.isHittable { app.swipeUp() }
        XCTAssertTrue(preview.isHittable, "重启后职位仍关联替换后的文件")
        capture(app, name: "resume-association-after-relaunch")
        select.tap()
        app.buttons["tracker.resume.unlink"].tap()
        XCTAssertTrue(select.waitForExistence(timeout: 5))
        XCTAssertFalse(preview.exists)
        selectTab(app, identifier: "person.fill")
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
    private func chooseLocalFile(_ app: XCUIApplication, filename: String, selectedPrefix: String = "tracker.resumes.form.remove", multiple: Bool = false, selectionTimeout: TimeInterval = 5) {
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
        let stem = (filename as NSString).deletingPathExtension
        let file = app.cells.matching(NSPredicate(format: "label BEGINSWITH %@ OR label BEGINSWITH %@", stem + ",", filename + ",")).firstMatch
        for _ in 0..<8 where !file.exists { app.swipeUp() }
        XCTAssertTrue(file.waitForExistence(timeout: 10))
        let icon = file.images.firstMatch
        for _ in 0..<10 {
            let searchBottom = app.searchFields.firstMatch.exists ? app.searchFields.firstMatch.frame.maxY : 0
            let top = max(app.navigationBars["FullDocumentManagerViewControllerNavigationBar"].frame.maxY, searchBottom) + 8
            if icon.exists && icon.frame.midY > top && icon.frame.midY < tabs.frame.minY - 12 { break }
            let direction: CGFloat = icon.frame.midY < top ? 1 : -1
            let mid = (top + tabs.frame.minY) / 2
            let origin = app.coordinate(withNormalizedOffset: .zero)
            origin.withOffset(CGVector(dx: 8, dy: mid - direction * 55)).press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: 8, dy: mid + direction * 55)))
        }
        capture(app, name: "resume-file-choice-" + stem)
        XCTAssertTrue(file.isEnabled)
        XCTAssertTrue(file.isHittable)
        XCTAssertTrue(icon.exists)
        icon.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        if multiple {
            let open = app.buttons.matching(NSPredicate(format: "label IN %@", ["打开", "Open"])).firstMatch
            if open.waitForExistence(timeout: 3) { open.tap() }
        }
        let selected = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", selectedPrefix)).firstMatch
        if selectedPrefix == "tracker.mail.local.subject" { scrollTo(app, element: selected) }
        XCTAssertTrue(selected.waitForExistence(timeout: selectionTimeout))
    }

    @MainActor
    func testLocalMailPreviewCancelConfirmDuplicateAndDeletePreserveJob() {
        let app = launchLocalApp()
        let name = "JoJoQA-Mail-" + String(UUID().uuidString.prefix(6))
        let subject = name + " interview invitation"
        let raw = "From: Recruiter <recruiter@example.test>\nDate: Fri, 20 Nov 2026 09:30:00 +0800\nSubject: \(subject)\nMessage-ID: <\(name)@example.test>\nContent-Type: text/plain; charset=utf-8\n\nPlease attend the interview. This is a local email preview."
        selectTab(app, identifier: "envelope.fill")
        func preview() {
            let entry = app.buttons["tracker.mail.local.import"]
            scrollTo(app, element: entry, fromTop: true); entry.tap()
            let input = app.textViews["tracker.mail.local.raw"]
            scrollTo(app, element: input, fullyVisible: true)
            XCTAssertTrue(input.waitForExistence(timeout: 5)); input.tap(); input.typeText(raw)
            let button = app.buttons["tracker.mail.local.preview"]
            scrollTo(app, element: button); button.tap()
            scrollTo(app, element: app.staticTexts["tracker.mail.local.subject"])
            XCTAssertTrue(app.staticTexts["tracker.mail.local.subject"].waitForExistence(timeout: 5))
        }
        preview()
        capture(app, name: "mail-real-preview-before-cancel")
        app.buttons["tracker.mail.local.cancel"].tap()
        let discard = app.buttons["tracker.mail.local.discard"].firstMatch
        XCTAssertTrue(discard.waitForExistence(timeout: 5)); discard.tap()
        assertMailInboxVisible(app)
        XCTAssertFalse(app.staticTexts[subject].exists, "取消不能导入邮件")
        preview()
        app.buttons["tracker.mail.local.save"].tap()
        XCTAssertTrue(app.staticTexts["tracker.mail.local.result"].waitForExistence(timeout: 5))
        capture(app, name: "mail-imported-review-required")
        let pending = app.buttons["tracker.mail.pending"]
        scrollTo(app, element: pending); pending.tap()
        let subjectPrefix = "tracker.mail.candidate.subject."
        let summary = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label == %@", subjectPrefix, subject)).firstMatch
        scrollTo(app, element: summary)
        XCTAssertTrue(summary.exists)
        let messageID = String(summary.identifier.dropFirst(subjectPrefix.count))
        XCTAssertFalse(messageID.isEmpty, "The actual immutable message ID must be present")
        let accept = app.buttons["tracker.mail.candidate.accept." + messageID]
        scrollTo(app, element: accept); accept.tap()
        let company = app.textFields["tracker.mail.confirm.company"]
        scrollTo(app, element: company, fullyVisible: true)
        XCTAssertTrue(company.waitForExistence(timeout: 5)); replaceInput(company, with: name)
        scrollTo(app, element: app.textFields["tracker.mail.confirm.position"], fullyVisible: true)
        replaceInput(app.textFields["tracker.mail.confirm.position"], with: "iOS Engineer")
        capture(app, name: "mail-confirm-real-job")
        app.buttons["tracker.mail.confirm.save"].tap()
        XCTAssertTrue(app.buttons["tracker.mail.confirm.save"].waitForNonExistence(timeout: 5))
        app.terminate(); app.launch()
        searchForRecord(app, name: name)
        XCTAssertTrue(app.staticTexts[name].firstMatch.waitForExistence(timeout: 5))
        selectTab(app, identifier: "envelope.fill")
        let pendingBefore = app.buttons["tracker.mail.pending"]
        let pendingLabelBefore: String? = pendingBefore.exists ? pendingBefore.label : nil
        preview(); app.buttons["tracker.mail.local.save"].tap()
        let result = app.staticTexts["tracker.mail.local.result"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertTrue(result.label.contains("没有重复"))
        // Reimport must preserve the real pending count, including any other
        // messages already on this device.
        let pendingAfter = app.buttons["tracker.mail.pending"]
        if let pendingLabelBefore {
            scrollTo(app, element: pendingAfter)
            XCTAssertEqual(pendingAfter.label, pendingLabelBefore)
        } else {
            XCTAssertFalse(pendingAfter.exists)
        }
        let mail = app.staticTexts[subject].firstMatch
        scrollTo(app, element: mail); mail.tap()
        XCTAssertTrue(app.buttons["tracker.mail.local.delete"].waitForExistence(timeout: 5))
        capture(app, name: "mail-readable-after-relaunch")
        app.buttons["tracker.mail.local.delete"].tap()
        tapAlertButton(app, identifier: "tracker.mail.local.delete.confirm")
        assertMailInboxVisible(app)
        XCTAssertFalse(app.staticTexts[subject].exists)
        app.terminate(); app.launch()
        searchForRecord(app, name: name)
        XCTAssertTrue(app.staticTexts[name].firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts.matching(identifier: name).count, 1)
        capture(app, name: "mail-deleted-confirmed-job-retained")
    }

    @MainActor
    func testLocalMailInvalidDateErrorKeepsDraftAndFileCanBeCancelled() {
        let app = launchLocalApp()
        selectTab(app, identifier: "envelope.fill")
        app.buttons["tracker.mail.local.import"].tap()
        let fileButton = app.buttons["tracker.mail.local.file"]
        scrollTo(app, element: fileButton); fileButton.tap()
        XCTAssertTrue(app.tabBars["DOC.browsingModeTabBar"].waitForExistence(timeout: 10))
        let cancel = app.navigationBars["FullDocumentManagerViewControllerNavigationBar"].buttons.matching(NSPredicate(format: "label IN %@", ["取消", "Cancel"])).firstMatch
        XCTAssertTrue(cancel.exists); cancel.tap()
        let input = app.textViews["tracker.mail.local.raw"]
        XCTAssertTrue(app.tabBars["DOC.browsingModeTabBar"].waitForNonExistence(timeout: 5))
        scrollTo(app, element: input, fullyVisible: true)
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        let raw = "From: Person <person@example.test>\nSubject: Missing date\n\nA note."
        input.tap(); input.typeText(raw)
        let preview = app.buttons["tracker.mail.local.preview"]
        scrollTo(app, element: preview); preview.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        capture(app, name: "mail-invalid-date-error")
        app.alerts.buttons.firstMatch.tap()
        XCTAssertEqual(input.value as? String, raw)
        XCTAssertFalse(app.buttons["tracker.mail.local.save"].isEnabled)
        app.buttons["tracker.mail.local.cancel"].tap()
        app.buttons["tracker.mail.local.discard"].firstMatch.tap()
        assertMailInboxVisible(app)
    }

    @MainActor
    func testLocalMailImportsActualEMLFileThroughFiles() {
        let app = launchLocalApp()
        selectTab(app, identifier: "envelope.fill")
        app.buttons["tracker.mail.local.import"].tap()
        let fileButton = app.buttons["tracker.mail.local.file"]
        scrollTo(app, element: fileButton); fileButton.tap()
        chooseLocalFile(app, filename: "JoJoQA-LocalMail.eml", selectedPrefix: "tracker.mail.local.subject")
        XCTAssertEqual(app.staticTexts["tracker.mail.local.subject"].label, "JoJoQA-LocalMail interview invitation")
        capture(app, name: "mail-native-file-preview")
        app.buttons["tracker.mail.local.save"].tap()
        let mail = app.staticTexts["JoJoQA-LocalMail interview invitation"].firstMatch
        scrollTo(app, element: mail)
        XCTAssertTrue(mail.waitForExistence(timeout: 5)); mail.tap()
        app.buttons["tracker.mail.local.delete"].tap()
        tapAlertButton(app, identifier: "tracker.mail.local.delete.confirm")
        assertMailInboxVisible(app)
    }

    @MainActor
    private func assertMailInboxVisible(_ app: XCUIApplication) {
        let entry = app.buttons["tracker.mail.local.import"]
        for _ in 0..<20 {
            if entry.exists && entry.isHittable { break }
            app.swipeDown()
        }
        // Plain List starts its first row at the navigation boundary. It is
        // fully tappable there; a synthetic 4pt inset can never be satisfied.
        scrollTo(app, element: entry)
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        XCTAssertTrue(entry.isHittable)
    }

    @MainActor
    private func tapInnermostButton(_ app: XCUIApplication, identifier: String) {
        let editor = app.descendants(matching: .any).matching(identifier: "tracker.stage.editor").firstMatch
        let matches = identifier.hasPrefix("tracker.stage.node.") && editor.exists
            ? editor.buttons.matching(identifier: identifier) : app.buttons.matching(identifier: identifier)
        if identifier.hasPrefix("tracker.stage.node.") {
            let container = editor.exists ? editor : app.descendants(matching: .any).firstMatch
            let track = container.scrollViews.matching(identifier: "tracker.stage.track").firstMatch
            if track.exists {
                scrollTo(app, element: track)
                for _ in 0..<12 where !matches.firstMatch.isHittable {
                    if matches.firstMatch.exists && matches.firstMatch.frame.midX < track.frame.minX {
                        track.swipeRight()
                    } else { track.swipeLeft() }
                }
            } else { scrollTo(app, element: matches.firstMatch) }
        }
        XCTAssertTrue(matches.firstMatch.waitForExistence(timeout: 5))
        // Detail and editor deliberately share StageTrack. Only the foreground
        // sheet's live control may receive the tap, not a retained background row.
        for _ in 0..<10 {
            if let button = matches.allElementsBoundByIndex.last(where: { $0.isHittable }) {
                button.tap(); return
            }
            Thread.sleep(forTimeInterval: 0.2)
        }
        capture(app, name: "button-not-hittable-" + identifier)
        XCTFail("No foreground tappable button: " + identifier)
    }

    @MainActor
    private func selectTab(_ app: XCUIApplication, identifier: String) {
        let tab = app.trackerTab(identifier)
        XCTAssertTrue(tab.waitForExistence(timeout: 5))
        tab.tap()
        if !NSPredicate(format: "selected == true").evaluate(with: tab) {
            tab.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        XCTAssertTrue(tab.isSelected)
    }

    @MainActor
    private func searchForRecord(_ app: XCUIApplication, name: String) {
        goHome(app)
        let search = app.textFields["tracker.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        scrollTo(app, element: search, fullyVisible: true)
        let clear = app.buttons["tracker.search.clear"]
        if clear.exists {
            XCTAssertTrue(clear.isHittable, "The existing search clear control must be reachable")
            clear.tap()
            XCTAssertTrue(clear.waitForNonExistence(timeout: 5), "Clear the previous query before entering another company")
        }
        search.tap()
        let keyboard = app.keyboards.firstMatch
        if !keyboard.waitForExistence(timeout: 2) {
            search.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "Search must have keyboard focus before typing")
        search.typeText(name)
        XCTAssertEqual(search.value as? String, name, "Search must contain only the requested company")
        search.typeText("\n")
    }

    @MainActor
    private func tapAlertButton(_ app: XCUIApplication, identifier: String) {
        let matches = app.alerts.buttons.matching(identifier: identifier)
        guard matches.firstMatch.waitForExistence(timeout: 5) else {
            capture(app, name: "missing-confirmation-" + identifier)
            let hierarchy = XCTAttachment(string: app.debugDescription)
            hierarchy.name = "missing-confirmation-hierarchy-" + identifier
            hierarchy.lifetime = .keepAlways
            add(hierarchy)
            XCTFail("Expected native confirmation: " + identifier)
            return
        }
        // iOS 26 将 SwiftUI 警告操作暴露为嵌套按钮；点击内层实际操作。
        matches.element(boundBy: matches.count - 1).tap()
        XCTAssertTrue(matches.firstMatch.waitForNonExistence(timeout: 5), "The previous confirmation must close before another action starts")
    }

    @MainActor
    func testMembershipCatalogDefaultTextCanRetryAndCloseWithoutPurchase() {
        membershipCatalog(large: false)
    }

    @MainActor
    private func localStoreSession() throws -> SKTestSession {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Configuration", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: url)
        session.resetToDefaultState()
        // Never erase another test's transactions or fall through to a real storefront.
        guard session.allTransactions().isEmpty else {
            XCTFail("The dedicated local StoreKit environment must start without transactions")
            throw NSError(domain: "MembershipTest", code: 1)
        }
        session.storefront = "CHN"
        session.locale = Locale(identifier: "zh_CN")
        session.disableDialogs = true
        guard session.storefront == "CHN", session.disableDialogs else {
            XCTFail("StoreKitTest could not activate the bundled environment; no purchase may be attempted")
            throw NSError(domain: "MembershipTest", code: 3)
        }
        return session
    }

    @MainActor
    private func finishLocalStoreSession(_ session: SKTestSession, app: XCUIApplication) {
        app.terminate()
        for transaction in session.allTransactions() {
            try? session.deleteTransaction(identifier: transaction.identifier)
        }
        session.resetToDefaultState()
    }

    @MainActor
    private func openFreeMembership(_ app: XCUIApplication) {
        selectTab(app, identifier: "person.fill")
        let workflow = app.buttons["自定义求职流程"]
        scrollTo(app, element: workflow, fromTop: true); workflow.tap()
        let add = app.buttons["tracker.workflow.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5)); add.tap()
        XCTAssertTrue(app.buttons["tracker.billing.close"].waitForExistence(timeout: 10))
    }

    @MainActor
    private func localMonthlyOffer(_ app: XCUIApplication) throws -> XCUIElement {
        let row = app.buttons["tracker.billing.plan.com.jobpal.monthly.pro"]
        scrollTo(app, element: row)
        let price = app.staticTexts["tracker.billing.price.com.jobpal.monthly.pro"]
        let ready = NSPredicate(format: "enabled == true")
        expectation(for: ready, evaluatedWith: row)
        waitForExpectations(timeout: 30)
        guard price.label.contains("28.00"), row.label.contains("月度订阅") else {
            XCTFail("Only the bundled local StoreKit fixture may be purchased")
            throw NSError(domain: "MembershipTest", code: 2)
        }
        return row
    }

    @MainActor
    func testLocalStoreKitCatalogFailureRetryPurchaseFailureAndPending() async throws {
        let session = try localStoreSession()
        try await session.setSimulatedError(.generic(.networkError(URLError(.notConnectedToInternet))), forAPI: .loadProducts)
        let app = launchLocalApp()
        defer { finishLocalStoreSession(session, app: app) }
        openFreeMembership(app)
        let retry = app.buttons["tracker.billing.retry"]
        scrollTo(app, element: retry)
        XCTAssertTrue(retry.waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["tracker.billing.purchase"].isEnabled)
        capture(app, name: "membership-local-catalog-error")
        try await session.setSimulatedError(nil, forAPI: .loadProducts)
        retry.tap()
        try localMonthlyOffer(app).tap()
        let purchase = app.buttons["tracker.billing.purchase"]
        scrollTo(app, element: purchase)
        try await session.setSimulatedError(.generic(.networkError(URLError(.notConnectedToInternet))), forAPI: .purchase)
        purchase.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 20))
        capture(app, name: "membership-local-purchase-error")
        app.alerts.buttons["确定"].tap()
        XCTAssertTrue(purchase.isEnabled, "A purchase error must leave a retryable offer")
        try await session.setSimulatedError(nil, forAPI: .purchase)
        session.askToBuyEnabled = true
        purchase.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(app.alerts.firstMatch.label.contains("等待") || app.alerts.firstMatch.staticTexts.allElementsBoundByIndex.contains { $0.label.contains("等待") })
        capture(app, name: "membership-local-pending")
        app.alerts.buttons["确定"].tap()
        XCTAssertFalse(session.allTransactions().isEmpty)
        for transaction in session.allTransactions() { try session.declineAskToBuyTransaction(identifier: transaction.identifier) }
        app.buttons["tracker.billing.close"].tap()
        app.buttons["tracker.workflow.add"].tap()
        XCTAssertTrue(app.buttons["tracker.billing.close"].waitForExistence(timeout: 10), "Pending approval must not unlock paid features")
    }

    @MainActor
    func testLocalStoreKitNativePurchaseCanBeCancelled() throws {
        let session = try localStoreSession()
        session.disableDialogs = false
        let app = launchLocalApp()
        defer { finishLocalStoreSession(session, app: app) }
        openFreeMembership(app)
        try localMonthlyOffer(app).tap()
        let purchase = app.buttons["tracker.billing.purchase"]
        scrollTo(app, element: purchase); purchase.tap()
        let cancel = app.buttons["取消"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 15))
        capture(app, name: "membership-native-purchase-sheet")
        cancel.tap()
        XCTAssertTrue(purchase.waitForExistence(timeout: 10))
        XCTAssertTrue(purchase.isEnabled)
        XCTAssertFalse(app.alerts.firstMatch.exists, "A user cancellation should return quietly to the offer")
        XCTAssertTrue(session.allTransactions().isEmpty)
        app.buttons["tracker.billing.close"].tap()
    }

    @MainActor
    func testLocalStoreKitMonthlyPurchaseRestoreAndWorkflowDraft() throws {
        let session = try localStoreSession()
        let app = launchLocalApp()
        defer { finishLocalStoreSession(session, app: app) }
        openFreeMembership(app)
        try localMonthlyOffer(app).tap()
        let purchase = app.buttons["tracker.billing.purchase"]
        scrollTo(app, element: purchase); purchase.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 20))
        capture(app, name: "membership-local-monthly-confirmed")
        XCTAssertTrue(app.alerts.firstMatch.staticTexts.allElementsBoundByIndex.contains { $0.label.contains("确认") })
        app.alerts.buttons["确定"].tap()
        XCTAssertFalse(purchase.isEnabled)
        XCTAssertTrue(session.allTransactions().contains { $0.productIdentifier == "com.jobpal.monthly.pro" })
        let restore = app.buttons["tracker.billing.restore"]
        scrollTo(app, element: restore); restore.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(app.alerts.firstMatch.staticTexts.allElementsBoundByIndex.contains { $0.label.contains("Pro") })
        capture(app, name: "membership-local-monthly-restored")
        app.alerts.buttons["确定"].tap()
        app.buttons["tracker.billing.close"].tap()
        let add = app.buttons["tracker.workflow.add"]
        add.tap()
        let name = app.textFields["tracker.workflow.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10), "Only a verified StoreKit entitlement may unlock the editor")
        let value = "QA-Workflow-" + String(UUID().uuidString.prefix(6))
        name.tap(); name.typeText(value)
        app.buttons["tracker.workflow.cancel"].tap()
        XCTAssertTrue(app.buttons["放弃修改"].waitForExistence(timeout: 5))
        app.buttons["取消"].firstMatch.tap()
        XCTAssertEqual(name.value as? String, value, "Cancelling discard retains the draft")
        capture(app, name: "membership-paid-workflow-draft")
        app.buttons["tracker.workflow.save"].tap()
        XCTAssertTrue(app.staticTexts[value].waitForExistence(timeout: 5))
        app.terminate(); app.launch()
        selectTab(app, identifier: "person.fill")
        let entry = app.buttons["自定义求职流程"]
        scrollTo(app, element: entry, fromTop: true); entry.tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "tracker.workflow.row.", value)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "A saved custom workflow survives relaunch")
        row.tap(); XCTAssertEqual(name.value as? String, value)
        name.tap(); name.typeText("-draft")
        app.buttons["tracker.workflow.cancel"].tap()
        app.buttons["放弃修改"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.swipeLeft()
        app.buttons["删除"].firstMatch.tap()
        XCTAssertTrue(app.buttons["取消"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["取消"].firstMatch.tap()
        XCTAssertTrue(row.exists, "Cancelling deletion preserves the workflow")
        row.swipeLeft(); app.buttons["删除"].firstMatch.tap()
        app.buttons["删除"].firstMatch.tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testMembershipCatalogMaximumTextCanRetryAndCloseWithoutPurchase() {
        membershipCatalog(large: true)
    }

    @MainActor
    private func membershipCatalog(large: Bool) {
        let app = launchLocalApp(contentSize: large ? "UICTContentSizeCategoryAccessibilityXXXL" : nil)
        selectTab(app, identifier: "person.fill")
        let workflow = app.buttons["自定义求职流程"]
        scrollTo(app, element: workflow, fromTop: true); workflow.tap()
        let add = app.buttons["tracker.workflow.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5)); add.tap()
        let close = app.buttons["tracker.billing.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 10), "Use the actual free-account upgrade entry; do not inject membership")
        let loading = app.descendants(matching: .any).matching(identifier: "tracker.billing.loading").firstMatch
        let end = Date().addingTimeInterval(30)
        while loading.exists && Date() < end { Thread.sleep(forTimeInterval: 0.5) }
        XCTAssertFalse(loading.exists, "Product loading needs a bounded failure state")
        let ids = ["monthly", "quarterly", "yearly", "lifetime"].map { "com.jobpal." + $0 + ".pro" }
        var available = 0
        for id in ids {
            let row = app.buttons["tracker.billing.plan." + id]
            scrollTo(app, element: row)
            let price = app.staticTexts["tracker.billing.price." + id]
            XCTAssertFalse(price.label.isEmpty)
            if price.label == "暂不可购买" { XCTAssertFalse(row.isEnabled) }
            else {
                XCTAssertTrue(row.isEnabled)
                available += 1
                row.tap()
            }
        }
        let purchase = app.buttons["tracker.billing.purchase"]
        scrollTo(app, element: purchase)
        if available == 0 { XCTAssertFalse(purchase.isEnabled) }
        capture(app, name: "membership-" + (large ? "maximum" : "default") + "-catalog")
        let retry = app.buttons["tracker.billing.retry"]
        if retry.exists {
            scrollTo(app, element: retry); retry.tap()
            let deadline = Date().addingTimeInterval(30)
            while loading.exists && Date() < deadline { Thread.sleep(forTimeInterval: 0.5) }
            XCTAssertFalse(loading.exists)
        }
        scrollTo(app, element: app.buttons["tracker.billing.manage"])
        XCTAssertTrue(app.buttons["tracker.billing.restore"].exists)
        capture(app, name: "membership-" + (large ? "maximum" : "default") + "-actions")
        XCTAssertTrue(close.isHittable); close.tap()
        XCTAssertTrue(add.waitForExistence(timeout: 5))
    }

    @MainActor
    func testReviewPeriodsDrillThroughRealDatedAndArchivedRecords() {
        reviewPeriodsDrillThrough(large: false)
    }

    @MainActor
    func testReviewPeriodsDrillThroughAtMaximumText() {
        reviewPeriodsDrillThrough(large: true)
    }

    @MainActor
    private func reviewPeriodsDrillThrough(large: Bool) {
        let app = launchLocalApp(contentSize: large ? "UICTContentSizeCategoryAccessibilityXXXL" : nil)
        clearReviewQAArchive(app)
        clearOwnedQARecords(app)
        clearPendingReviewQAMail(app)
        let key = "review-" + (large ? "maximum" : "default")
        let token = String(UUID().uuidString.prefix(5))
        let names = ["Recent", "TwentyDays", "OlderArchived"].map { "JoJoQA-Review-" + token + "-" + $0 }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE, d MMM yyyy HH:mm:ss Z"
        func enterField(_ field: XCUIElement, value: String) {
            scrollTo(app, element: field, fullyVisible: true)
            replaceInput(field, with: value)
            XCTAssertEqual(field.value as? String, value)
        }
        for (index, age) in [2, 20, 45].enumerated() {
            let name = names[index]
            let date = Calendar.current.date(byAdding: .day, value: -age, to: Date())!
            let subject = name + " application received"
            let raw = "From: Recruiter <\(token)-\(index)@example.test>\nDate: \(formatter.string(from: date))\nSubject: \(subject)\nMessage-ID: <\(name)@example.test>\nContent-Type: text/plain; charset=utf-8\n\nThank you for applying. Local QA record with a real historical date."
            selectTab(app, identifier: "envelope.fill")
            let entry = app.buttons["tracker.mail.local.import"]
            for _ in 0..<3 {
                let back = app.navigationBars.buttons["BackButton"]
                if !back.exists { break }
                back.tap()
            }
            assertMailInboxVisible(app); entry.tap()
            let input = app.textViews["tracker.mail.local.raw"]
            scrollTo(app, element: input, fullyVisible: true); input.tap(); input.typeText(raw)
            let preview = app.buttons["tracker.mail.local.preview"]
            scrollTo(app, element: preview); preview.tap()
            XCTAssertTrue(app.staticTexts["tracker.mail.local.subject"].waitForExistence(timeout: 5))
            app.buttons["tracker.mail.local.save"].tap()
            XCTAssertTrue(app.staticTexts["tracker.mail.local.result"].waitForExistence(timeout: 5))
            let pending = app.buttons["tracker.mail.pending"]
            scrollTo(app, element: pending); pending.tap()
            let summaryPrefix = "tracker.mail.candidate.subject."
            let summary = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", summaryPrefix, name)).firstMatch
            scrollTo(app, element: summary)
            let messageID = String(summary.identifier.dropFirst(summaryPrefix.count))
            let accept = app.buttons["tracker.mail.candidate.accept." + messageID]
            scrollTo(app, element: accept); accept.tap()
            let received = app.staticTexts["tracker.mail.confirm.received"]
            scrollTo(app, element: received, fullyVisible: true)
            XCTAssertFalse(received.label.isEmpty)
            XCTAssertGreaterThanOrEqual(received.frame.minX, app.frame.minX)
            XCTAssertLessThanOrEqual(received.frame.maxX, app.frame.maxX)
            capture(app, name: key + "-received-" + String(age))
            let application = app.buttons["tracker.mail.confirm.application"]
            scrollTo(app, element: application, fullyVisible: true); application.tap()
            tapInnermostButton(app, identifier: "创建新职位")
            let company = app.textFields["tracker.mail.confirm.company"]
            scrollTo(app, element: company, fullyVisible: true)
            XCTAssertTrue(company.waitForExistence(timeout: 5), "Distinct QA messages must create distinct jobs")
            enterField(company, value: name)
            let position = app.textFields["tracker.mail.confirm.position"]
            enterField(position, value: "Review role " + String(index))
            app.buttons["tracker.mail.confirm.save"].tap()
            XCTAssertTrue(app.buttons["tracker.mail.confirm.save"].waitForNonExistence(timeout: 5))
        }
        for (index, stage) in [(1, "interview"), (2, "offer")] {
            searchForRecord(app, name: names[index])
            let record = app.staticTexts[names[index]].firstMatch
            scrollTo(app, element: record); record.tap()
            let edit = app.buttons["tracker.detail.stage"]
            scrollTo(app, element: edit, fromTop: true); edit.tap()
            tapInnermostButton(app, identifier: "tracker.stage.node." + stage)
            app.buttons["tracker.stage.save"].tap()
            XCTAssertTrue(app.buttons["tracker.stage.save"].waitForNonExistence(timeout: 5))
        }
        searchForRecord(app, name: names[2])
        app.buttons["更多操作，" + names[2]].tap(); app.buttons["归档"].tap()
        tapAlertButton(app, identifier: "tracker.record.confirm")
        XCTAssertTrue(app.buttons["更多操作，" + names[2]].waitForNonExistence(timeout: 5))

        let periodPicker = large ? app.buttons["tracker.review.period"] : app.segmentedControls["tracker.review.period"]
        func selectPeriod(_ period: String) {
            if large {
                periodPicker.tap()
                tapInnermostButton(app, identifier: period)
                if !periodPicker.isHittable {
                    app.navigationBars.buttons["BackButton"].firstMatch.tap()
                }
                XCTAssertTrue(periodPicker.waitForExistence(timeout: 5))
                XCTAssertTrue(periodPicker.label.contains(period) || (periodPicker.value as? String) == period)
            } else {
                let option = periodPicker.buttons[period]
                option.tap()
                XCTAssertTrue(option.isSelected)
            }
        }
        func root() {
            selectTab(app, identifier: "chart.pie.fill")
            for _ in 0..<4 {
                let back = app.navigationBars.buttons["BackButton"]
                if !back.exists { break }
                back.tap()
            }
            for _ in 0..<12 where !periodPicker.isHittable { app.swipeDown() }
            scrollTo(app, element: periodPicker, fromTop: true)
        }
        func drill(_ id: String, expected: [String], archived: Bool = false, detail: Bool = false) {
            let row = app.buttons["tracker.review." + id]
            scrollTo(app, element: row, fromTop: true)
            XCTAssertEqual(row.value as? String, "\(expected.count) 条记录")
            row.tap()
            let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "tracker.review.job."))
            XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
            if expected.count > 1 { capture(app, name: key + "-" + id + "-top") }
            // A large-text List loads rows lazily. Enumerate actual visible
            // links while scrolling, retaining IDs to detect duplicates/extras.
            var observed: [String: String] = [:]
            var previousVisible = Set<String>()
            var unchanged = 0
            for _ in 0..<12 {
                let visible = rows.allElementsBoundByIndex.filter { $0.isHittable }
                let identifiers = Set(visible.map(\.identifier))
                for link in visible { observed[link.identifier] = link.label }
                unchanged = identifiers == previousVisible ? unchanged + 1 : 0
                if unchanged >= 2 { break }
                previousVisible = identifiers
                app.swipeUp()
            }
            XCTAssertEqual(observed.count, expected.count)
            for name in names {
                XCTAssertEqual(observed.values.filter { $0.contains(name) }.count, expected.contains(name) ? 1 : 0)
            }
            if archived { XCTAssertTrue(observed.values.contains { $0.contains("已归档") }) }
            capture(app, name: key + "-" + id + "-" + String(expected.count))
            if detail {
                rows.firstMatch.tap()
                XCTAssertTrue(app.navigationBars["职位详情"].waitForExistence(timeout: 5))
                let company = app.staticTexts[expected[0]].firstMatch
                scrollTo(app, element: company, fromTop: true)
                XCTAssertTrue(company.exists)
                capture(app, name: key + "-record-detail")
                let stage = app.buttons["tracker.detail.stage"]
                scrollTo(app, element: stage)
                XCTAssertTrue(stage.isHittable)
            }
            root()
        }
        root()
        for (period, expected) in [("近7天", [names[0]]), ("近30天", Array(names[0...1])), ("全部", names)] {
            selectPeriod(period)
            capture(app, name: key + "-" + period)
            drill("activity.applied", expected: expected, detail: period == "近7天")
        }
        drill("activity.interview", expected: [names[1]])
        drill("activity.offer", expected: [names[2]], archived: true)
        drill("distribution.applied", expected: [names[0]])
        drill("distribution.interview", expected: [names[1]])
        XCTAssertFalse(app.buttons["tracker.review.distribution.offer"].exists, "Archived offers are history, not current opportunity distribution")
        app.terminate(); app.launch(); root()
        selectPeriod("全部")
        drill("activity.applied", expected: names)
        drill("activity.offer", expected: [names[2]], archived: true)
        clearReviewQAArchive(app)
        clearOwnedQARecords(app)
    }

    @MainActor
    private func clearPendingReviewQAMail(_ app: XCUIApplication) {
        selectTab(app, identifier: "envelope.fill")
        for _ in 0..<3 {
            let back = app.navigationBars.buttons["BackButton"]
            if !back.exists { break }
            back.tap()
        }
        assertMailInboxVisible(app)
        let pending = app.buttons["tracker.mail.pending"]
        if !pending.waitForExistence(timeout: 2) { return }
        scrollTo(app, element: pending); pending.tap()
        for _ in 0..<60 {
            let summaryPrefix = "tracker.mail.candidate.subject."
            let owned = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@", summaryPrefix, "JoJoQA-Review-")).firstMatch
            if !owned.waitForExistence(timeout: 1) { return }
            let messageID = String(owned.identifier.dropFirst(summaryPrefix.count))
            let ignore = app.buttons["tracker.mail.candidate.ignore." + messageID]
            scrollTo(app, element: ignore)
            let identifier = ignore.identifier
            ignore.tap()
            XCTAssertTrue(app.buttons[identifier].waitForNonExistence(timeout: 5))
        }
        XCTFail("Owned review mail cleanup exceeded its bound; other messages were preserved")
    }

    @MainActor
    private func clearReviewQAArchive(_ app: XCUIApplication) {
        selectTab(app, identifier: "person.fill")
        let archive = app.buttons["tracker.profile.archive"]
        for _ in 0..<4 {
            let back = app.navigationBars.buttons["BackButton"]
            if !back.exists { break }
            back.tap()
        }
        scrollTo(app, element: archive, fromTop: true); archive.tap()
        for _ in 0..<10 {
            let owned = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "更多操作，JoJoQA-Review-")).firstMatch
            if !owned.exists { break }
            scrollTo(app, element: owned); owned.tap(); app.buttons["删除"].tap()
            tapAlertButton(app, identifier: "tracker.record.confirm")
        }
    }

    @MainActor
    func testVisualMatrixLightDefault() { visualMatrix(style: "light", large: false) }
    @MainActor
    func testVisualMatrixDarkDefault() { visualMatrix(style: "dark", large: false) }
    @MainActor
    func testVisualMatrixLightMaximumText() { visualMatrix(style: "light", large: true) }
    @MainActor
    func testVisualMatrixDarkMaximumText() { visualMatrix(style: "dark", large: true) }

    @MainActor
    func testEmptyHomePrimaryActionDefaultText() { emptyHomePrimaryAction(large: false) }

    @MainActor
    func testEmptyHomePrimaryActionMaximumText() { emptyHomePrimaryAction(large: true) }

    @MainActor
    func testOnlyArchivedJobsShowEmptyHomeAndCanBeRestored() {
        let app = launchLocalApp()
        clearOwnedQARecords(app)
        app.buttons["tracker.add"].tap()
        let company = app.textFields["tracker.form.company"]
        let name = "JoJoQA-Archived-" + String(UUID().uuidString.prefix(8))
        XCTAssertTrue(company.waitForExistence(timeout: 5))
        company.tap()
        company.typeText(name)
        let position = app.textFields["tracker.form.position"]
        position.tap()
        position.typeText("Archive QA")
        let save = app.buttons["tracker.form.save"]
        save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))
        searchForRecord(app, name: name)
        let more = app.buttons["更多操作，" + name]
        scrollTo(app, element: more)
        more.tap()
        app.buttons["归档"].tap()
        tapAlertButton(app, identifier: "tracker.record.confirm")

        let empty = app.buttons["tracker.empty.add"]
        scrollTo(app, element: empty)
        XCTAssertTrue(app.staticTexts["暂无进行中的求职记录"].exists)
        capture(app, name: "home-with-archived-records")
        empty.tap()
        XCTAssertTrue(company.waitForExistence(timeout: 5))
        app.buttons["tracker.form.cancel"].tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))

        selectTab(app, identifier: "person.fill")
        let archive = app.buttons["tracker.profile.archive"]
        scrollTo(app, element: archive)
        archive.tap()
        let archivedRecord = app.staticTexts[name].firstMatch
        scrollTo(app, element: archivedRecord)
        XCTAssertTrue(archivedRecord.exists)
        scrollTo(app, element: more)
        more.tap()
        app.buttons["恢复"].tap()
        tapAlertButton(app, identifier: "tracker.record.confirm")
        searchForRecord(app, name: name)
        XCTAssertTrue(app.staticTexts[name].firstMatch.waitForExistence(timeout: 5))
        more.tap()
        app.buttons["删除"].tap()
        tapAlertButton(app, identifier: "tracker.record.confirm")
    }

    @MainActor
    func testEmptyHomeCleanupIgnoresOnlyActualPendingQAMail() {
        let app = launchLocalApp()
        for index in 1...3 {
            app.buttons["tracker.add"].tap()
            let company = app.textFields["tracker.form.company"]
            XCTAssertTrue(company.waitForExistence(timeout: 5))
            company.tap(); company.typeText("JoJoQA-Cleanup-row-\(index)-" + String(UUID().uuidString.prefix(6)))
            let position = app.textFields["tracker.form.position"]
            position.tap(); position.typeText("Cleanup QA")
            app.buttons["tracker.form.save"].tap()
            XCTAssertTrue(app.buttons["tracker.add"].waitForExistence(timeout: 5))
        }
        selectTab(app, identifier: "envelope.fill")
        assertMailInboxVisible(app)
        let entry = app.buttons["tracker.mail.local.import"]
        scrollTo(app, element: entry, fromTop: true); entry.tap()
        let subject = "JoJoQA-Cleanup-" + String(UUID().uuidString.prefix(8)) + " interview invitation"
        let raw = "From: Recruiter <cleanup@example.test>\nDate: Fri, 20 Nov 2026 09:30:00 +0800\nSubject: \(subject)\nMessage-ID: <\(UUID().uuidString)@example.test>\nContent-Type: text/plain; charset=utf-8\n\nPlease attend the interview. This is a local QA message."
        let input = app.textViews["tracker.mail.local.raw"]
        scrollTo(app, element: input, fullyVisible: true); replaceInput(input, with: raw)
        let preview = app.buttons["tracker.mail.local.preview"]
        scrollTo(app, element: preview); preview.tap()
        let summary = app.staticTexts["tracker.mail.local.subject"]
        scrollTo(app, element: summary)
        XCTAssertEqual(summary.label, subject)
        let save = app.buttons["tracker.mail.local.save"]
        XCTAssertTrue(save.isHittable); save.tap()
        XCTAssertTrue(app.staticTexts["tracker.mail.local.result"].waitForExistence(timeout: 5))
        let pending = app.buttons["tracker.mail.pending"]
        scrollTo(app, element: pending); pending.tap()
        let owned = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label == %@", "tracker.mail.candidate.subject.", subject)).firstMatch
        scrollTo(app, element: owned)
        XCTAssertTrue(owned.waitForExistence(timeout: 5), "The cleanup regression must create a real pending message")
        capture(app, name: "mail-owned-cleanup-before")
        emptyHomePrimaryAction(large: false)
        selectTab(app, identifier: "envelope.fill")
        if pending.waitForExistence(timeout: 2) { scrollTo(app, element: pending); pending.tap() }
        XCTAssertFalse(owned.exists, "The owned pending update should disappear after ignoring it")
        capture(app, name: "mail-owned-cleanup-after")
    }

    @MainActor
    func testAboutEmailUsesSystemHandlerOrShowsActionableFallback() {
        let app = launchLocalApp()
        selectTab(app, identifier: "person.fill")
        let about = app.buttons["tracker.profile.about"].exists ? app.buttons["tracker.profile.about"] : app.staticTexts["关于我们"]
        scrollTo(app, element: about); about.tap()
        let email = app.buttons["tracker.about.contact.email"]
        scrollTo(app, element: email); email.tap()
        if app.alerts.firstMatch.waitForExistence(timeout: 3) {
            XCTAssertTrue(app.alerts.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "contact@stevyin.com")).firstMatch.exists)
            capture(app, name: "about-email-native-unavailable-fallback")
            app.alerts.buttons.firstMatch.tap()
            XCTAssertTrue(email.exists)
        } else {
            XCTAssertNotEqual(app.state, .runningForeground, "The real system email handler must have opened")
            app.activate()
            XCTAssertTrue(email.waitForExistence(timeout: 5))
            capture(app, name: "about-email-return-from-system-handler")
        }
    }

    @MainActor
    private func emptyHomePrimaryAction(large: Bool) {
        let app = launchLocalApp(contentSize: large ? "UICTContentSizeCategoryAccessibilityXXXL" : nil)
        clearOwnedQARecords(app)
        // Ignore only synthetic QA mail already left by these tests. Preserve
        // all real mailbox data and refuse to remove an unrecognized record.
        selectTab(app, identifier: "envelope.fill")
        let pending = app.buttons["tracker.mail.pending"]
        if pending.waitForExistence(timeout: 2) {
            scrollTo(app, element: pending); pending.tap()
            XCTAssertTrue(app.navigationBars["待确认更新"].waitForExistence(timeout: 5))
            let empty = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "没有待确认更新")).firstMatch
            for _ in 0..<20 {
                // The conditional pending-updates link disappears after its
                // last item is ignored, and UIKit may return to the inbox.
                let inbox = app.navigationBars["邮件"]
                if empty.exists || (inbox.exists && inbox.isHittable) { break }
                let subjectPrefix = "tracker.mail.candidate.subject."
                let owned = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@", subjectPrefix, "JoJoQA-")).firstMatch
                scrollTo(app, element: owned)
                XCTAssertTrue(owned.label.hasPrefix("JoJoQA-"), "Only explicitly owned QA mail may be ignored")
                let messageID = String(owned.identifier.dropFirst(subjectPrefix.count))
                XCTAssertFalse(messageID.isEmpty, "The actual immutable message ID must be present")
                let ignore = app.buttons["tracker.mail.candidate.ignore." + messageID]
                scrollTo(app, element: ignore)
                let ignoreID = ignore.identifier
                ignore.tap()
                XCTAssertTrue(app.buttons[ignoreID].waitForNonExistence(timeout: 5))
                if empty.waitForExistence(timeout: 1) || (inbox.exists && inbox.isHittable) { break }
            }
        }
        for style in ["light", "dark"] {
            selectTab(app, identifier: "person.fill")
            let appearance = app.buttons["tracker.profile.appearance"]
            scrollTo(app, element: appearance); appearance.tap()
            app.buttons["tracker.appearance." + style].tap()
            XCTAssertTrue(app.buttons["tracker.appearance." + style].isSelected)
            app.navigationBars.buttons["BackButton"].tap()
            app.terminate(); app.launch()
            goHome(app)
            let button = app.buttons["tracker.empty.add"]
            XCTAssertTrue(button.waitForExistence(timeout: 5))
            if large { scrollTo(app, element: button, fullyVisible: true) }
            let tab = app.tabBars.firstMatch
            XCTAssertGreaterThanOrEqual(button.frame.width, 44)
            XCTAssertGreaterThanOrEqual(button.frame.height, 44)
            XCTAssertLessThanOrEqual(button.frame.maxY, tab.frame.minY - 4,
                                     "The empty-state action must be fully above the floating Tab")
            XCTAssertTrue(button.isHittable)
            capture(app, name: "empty-action-" + style + (large ? "-maximum" : "-default"))
            button.tap()
            XCTAssertTrue(app.textFields["tracker.form.company"].waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["tracker.form.save"].isEnabled)
            app.buttons["tracker.form.cancel"].tap()
            if app.buttons["tracker.form.discard"].waitForExistence(timeout: 1) {
                tapInnermostButton(app, identifier: "tracker.form.discard")
            }
            XCTAssertTrue(app.buttons["tracker.form.save"].waitForNonExistence(timeout: 5))
        }
        selectTab(app, identifier: "person.fill")
        let appearance = app.buttons["tracker.profile.appearance"]
        scrollTo(app, element: appearance); appearance.tap()
        app.buttons["tracker.appearance.system"].tap()
    }

    @MainActor
    private func clearOwnedQARecords(_ app: XCUIApplication) {
        goHome(app)
        let prefixes = ["MatrixQA-", "本地闭环验证-", "面试流程-", "归档闭环-", "备份往返-", "JD闭环-", "JoJoQA-"]
        let search = app.textFields["tracker.search"]
        scrollTo(app, element: search, fromTop: true)
        let clear = app.buttons["tracker.search.clear"]
        if clear.exists {
            scrollTo(app, element: clear)
            clear.tap()
            XCTAssertTrue(clear.waitForNonExistence(timeout: 5))
        }
        let empty = app.buttons["tracker.empty.add"]
        let more = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "更多操作，")).firstMatch
        for _ in 0..<20 {
            if empty.exists { return }
            // After the final removal, the first visible row and the empty view
            // are updated on different layout passes.
            if !more.exists, empty.waitForExistence(timeout: 2) { return }
            scrollTo(app, element: more, fromTop: true)
            if empty.exists { return }
            guard more.exists else {
                XCTFail("Expected a remaining QA row or the empty state")
                return
            }
            let name = String(more.label.dropFirst("更多操作，".count))
            guard prefixes.contains(where: { name.hasPrefix($0) }) else {
                XCTFail("Refusing to delete a row not owned by QA: " + name); return
            }
            let removedIdentifier = more.identifier
            more.tap()
            if app.navigationBars["选择操作"].exists {
                scrollTo(app, element: app.buttons["删除"].firstMatch)
            }
            tapInnermostButton(app, identifier: "删除")
            tapAlertButton(app, identifier: "tracker.record.confirm")
            XCTAssertTrue(app.buttons[removedIdentifier].waitForNonExistence(timeout: 5), "The confirmed QA row must disappear before deleting the next row")
        }
        XCTFail("Owned QA cleanup did not reach the empty state")
    }

    @MainActor
    private func visualMatrix(style: String, large: Bool) {
        let app = launchLocalApp(contentSize: large ? "UICTContentSizeCategoryAccessibilityXXXL" : nil)
        let key = "matrix-" + style + (large ? "-maximum" : "-default")
        selectTab(app, identifier: "person.fill")
        let appearance = app.buttons["tracker.profile.appearance"]
        scrollTo(app, element: appearance); appearance.tap()
        app.buttons["tracker.appearance." + style].tap()
        XCTAssertTrue(app.buttons["tracker.appearance." + style].isSelected)
        app.navigationBars.buttons["BackButton"].tap()
        capture(app, name: key + "-profile")
        goHome(app)
        // Only remove explicitly owned QA rows on these dedicated simulators.
        let prefixes = ["MatrixQA-", "本地闭环验证-", "面试流程-", "归档闭环-", "备份往返-", "JD闭环-", "JoJoQA-"]
        let search = app.textFields["tracker.search"]
        scrollTo(app, element: search, fromTop: true); replaceInput(search, with: ""); search.typeText("\n")
        for _ in 0..<20 {
            if app.buttons["tracker.empty.add"].exists { break }
            let more = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "更多操作，")).firstMatch
            scrollTo(app, element: more, fromTop: true)
            let name = String(more.label.dropFirst("更多操作，".count))
            guard prefixes.contains(where: { name.hasPrefix($0) }) else {
                XCTFail("Refusing to delete a row not owned by QA: " + name); return
            }
            more.tap()
            if large { scrollTo(app, element: app.buttons["删除"].firstMatch) }
            tapInnermostButton(app, identifier: "删除")
            tapAlertButton(app, identifier: "tracker.record.confirm")
        }
        XCTAssertTrue(app.buttons["tracker.empty.add"].exists)
        capture(app, name: key + "-home-empty")
        selectTab(app, identifier: "chart.pie.fill")
        XCTAssertTrue(app.staticTexts["第一份记录，从这里开始"].waitForExistence(timeout: 5))
        capture(app, name: key + "-review-empty")
        goHome(app)
        let names = (1...3).map { "MatrixQA-\($0)-长公司名称 International Opportunity" }
        for name in names {
            app.buttons["tracker.add"].tap()
            let company = app.textFields["tracker.form.company"]
            XCTAssertTrue(company.waitForExistence(timeout: 5)); company.tap(); company.typeText(name)
            let done = app.buttons["tracker.form.keyboard.done"]
            if done.exists { done.tap() }
            if name == names[0] {
                capture(app, name: key + "-record-editor")
                let progressHeading = app.staticTexts["求职进度"].firstMatch
                scrollTo(app, element: progressHeading, fullyVisible: true)
                capture(app, name: key + "-record-progress")
            }
            let position = app.textFields["tracker.form.position"]
            scrollTo(app, element: position); position.tap()
            position.typeText("产品设计与 iOS Engineering · Long role title")
            if done.exists { done.tap() }
            app.buttons["tracker.form.save"].tap()
            XCTAssertTrue(app.buttons["tracker.add"].waitForExistence(timeout: 5))
        }
        capture(app, name: key + "-three-saved-home")
        selectTab(app, identifier: "chart.pie.fill")
        capture(app, name: key + "-three-saved-review")
        goHome(app); searchForRecord(app, name: names[0])
        let record = app.staticTexts[names[0]].firstMatch
        scrollTo(app, element: record); record.tap()
        capture(app, name: key + "-detail")
        let stage = app.buttons["tracker.detail.stage"]
        scrollTo(app, element: stage, fromTop: true); stage.tap()
        tapInnermostButton(app, identifier: "tracker.stage.node.applied")
        guard let selectedNode = app.buttons.matching(identifier: "tracker.stage.node.applied").allElementsBoundByIndex.last(where: { $0.isHittable }) else {
            XCTFail("Selected stage must remain hittable"); return
        }
        XCTAssertGreaterThanOrEqual(selectedNode.frame.width, 44)
        XCTAssertGreaterThanOrEqual(selectedNode.frame.height, 44)
        XCTAssertTrue(selectedNode.isSelected)
        XCTAssertFalse(selectedNode.label.isEmpty, "VoiceOver needs a stage label")
        capture(app, name: key + "-stage-draft")
        app.buttons["tracker.stage.cancel"].tap()
        XCTAssertTrue(app.buttons["tracker.stage.cancel"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["tracker.stage.node.saved"].isSelected, "取消不能改变当前阶段")
        stage.tap(); tapInnermostButton(app, identifier: "tracker.stage.node.applied")
        app.buttons["tracker.stage.save"].tap()
        XCTAssertTrue(app.buttons["tracker.stage.save"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["tracker.stage.node.applied"].isSelected)
        let interview = app.buttons["tracker.detail.addInterview"]
        scrollTo(app, element: interview, fromTop: true); interview.tap()
        XCTAssertTrue(app.buttons["tracker.interview.save"].waitForExistence(timeout: 5))
        capture(app, name: key + "-interview-editor")
        for suffix in (large ? ["day", "start", "end"] : ["day"]) {
            let control = app.descendants(matching: .any).matching(identifier: "tracker.interview." + suffix).firstMatch
            scrollTo(app, element: control, fullyVisible: true)
            XCTAssertGreaterThanOrEqual(control.frame.minX, app.frame.minX - 1)
            XCTAssertLessThanOrEqual(control.frame.maxX, app.frame.maxX + 1)
            capture(app, name: key + "-interview-" + suffix)
        }
        app.navigationBars.buttons["取消"].tap()
        XCTAssertTrue(app.buttons["tracker.interview.save"].waitForNonExistence(timeout: 5))
        for _ in 0..<2 {
            app.terminate(); app.launch(); goHome(app)
            searchForRecord(app, name: names[0])
            let row = app.staticTexts[names[0]].firstMatch
            scrollTo(app, element: row); row.tap()
            let persistedStage = app.buttons["tracker.stage.node.applied"]
            scrollTo(app, element: persistedStage)
            XCTAssertTrue(persistedStage.isSelected, "保存后两次重启保持阶段")
        }
        scrollTo(app, element: interview, fromTop: true); interview.tap()
        app.buttons["tracker.interview.save"].tap()
        XCTAssertTrue(app.buttons["tracker.interview.save"].waitForNonExistence(timeout: 5))
        let savedInterview = app.staticTexts["视频面试"].firstMatch
        scrollTo(app, element: savedInterview); savedInterview.tap()
        let result = app.buttons["tracker.interview.result"]
        scrollTo(app, element: result); result.tap()
        for choice in ["pending", "success", "failure", "none"] {
            let button = app.buttons["tracker.interview.result.choice." + choice]
            scrollTo(app, element: button, fullyVisible: true)
            XCTAssertTrue(button.isHittable)
            XCTAssertGreaterThanOrEqual(button.frame.height, 44)
            XCTAssertGreaterThanOrEqual(button.frame.minX, app.frame.minX - 1)
            XCTAssertLessThanOrEqual(button.frame.maxX, app.frame.maxX + 1)
            if choice == "success" || (large && choice == "none") {
                capture(app, name: key + "-result-choices-" + choice)
            }
        }
        let resultNavigation = app.navigationBars["确认更新面试结果？"]
        let cancelResult = resultNavigation.buttons["tracker.interview.result.cancel"].firstMatch
        XCTAssertTrue(cancelResult.isHittable)
        let cancelFrame = cancelResult.frame
        let origin = app.coordinate(withNormalizedOffset: .zero)
        origin.withOffset(CGVector(dx: cancelFrame.midX, dy: cancelFrame.midY)).tap()
        XCTAssertTrue(resultNavigation.waitForNonExistence(timeout: 5))
        let unchangedResult = app.staticTexts["tracker.interview.result.value"]
        scrollTo(app, element: unchangedResult)
        XCTAssertEqual(unchangedResult.label, "无结果", "取消不能写入面试结果")
        selectTab(app, identifier: "chart.pie.fill")
        capture(app, name: key + "-review-after-two-relaunches")
        selectTab(app, identifier: "person.fill")
        let intention = app.buttons["tracker.profile.intention"]
        scrollTo(app, element: intention, fromTop: true); intention.tap()
        capture(app, name: key + "-intention")
        scrollTo(app, element: app.textFields["tracker.intention.salary.max"], fullyVisible: true)
        capture(app, name: key + "-intention-salary")
        app.buttons["tracker.intention.cancel"].tap()
        let library = app.buttons["tracker.profile.resumes"]
        scrollTo(app, element: library); library.tap()
        capture(app, name: key + "-resumes")
        app.navigationBars.buttons["BackButton"].tap()
        let about = app.buttons["tracker.profile.about"].exists ? app.buttons["tracker.profile.about"] : app.staticTexts["关于我们"]
        scrollTo(app, element: about); about.tap()
        XCTAssertTrue(app.images["JobPal · JoJo信笺伙伴"].waitForExistence(timeout: 5))
        capture(app, name: key + "-approved-envelope-logo")
        app.navigationBars.buttons["BackButton"].tap()
        scrollTo(app, element: appearance); appearance.tap()
        app.buttons["tracker.appearance.system"].tap()
    }

    @MainActor
    private func goHome(_ app: XCUIApplication) {
        selectTab(app, identifier: "house.fill")
        for _ in 0..<4 where !app.buttons["tracker.add"].isHittable {
            let back = app.navigationBars.buttons["BackButton"].firstMatch
            if back.exists { back.tap() } else { break }
        }
        XCTAssertTrue(app.buttons["tracker.add"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testSystemCalendarGrantCancelSaveAndDuplicateCopyWarning() {
        let app = launchLocalApp()
        let name = createCalendarQAInterview(app)
        let calendar = app.buttons["tracker.interview.calendar"]
        scrollTo(app, element: calendar, fromTop: true); calendar.tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let permission = springboard.alerts.firstMatch
        if permission.waitForExistence(timeout: 3) {
            capture(springboard, name: "calendar-native-permission-before-grant")
            XCTAssertTrue(permission.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@ OR label CONTAINS[c] %@", "日历", "calendar")).firstMatch.exists)
            let choices = permission.buttons.matching(NSPredicate(format: "label IN %@ OR label CONTAINS %@ OR label CONTAINS %@", ["允许", "Allow"], "添加", "Add"))
            XCTAssertTrue(choices.firstMatch.exists, "Only the native add-only permission can be granted")
            choices.firstMatch.tap()
        }
        let cancel = app.navigationBars.buttons["取消"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 8), "A real system calendar editor is required; an app error does not prove authorization")
        capture(app, name: "calendar-native-editor-before-cancel")
        cancel.tap()
        let discard = app.sheets.buttons["放弃更改"].firstMatch
        if discard.waitForExistence(timeout: 3) { discard.tap() }
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 8), "Native Calendar cancellation must finish before re-opening the editor")
        XCTAssertTrue(calendar.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["已保存到系统日历。"].exists)
        calendar.tap()
        XCTAssertTrue(cancel.waitForExistence(timeout: 8), "Cancel must not mark the interview as already copied")
        capture(app, name: "calendar-native-editor-before-save")
        let calendarTree = XCTAttachment(string: app.debugDescription)
        calendarTree.name = "calendar-native-save-controls"; calendarTree.lifetime = .keepAlways; add(calendarTree)
        let save = app.navigationBars.buttons.matching(NSPredicate(format: "label IN %@ OR identifier IN %@", ["添加", "完成", "保存", "Add", "Done", "Save"], ["add-button", "done-button", "save-button"])).firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5)); XCTAssertTrue(save.isEnabled)
        save.tap()
        XCTAssertTrue(app.alerts.staticTexts["已保存到系统日历。"].waitForExistence(timeout: 8))
        app.alerts.buttons.firstMatch.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 5))
        let heading = app.staticTexts["面试时间"].firstMatch
        XCTAssertTrue(heading.exists)
        let outside = CGVector(dx: heading.frame.minX, dy: heading.frame.midY)
        calendar.tap()
        XCTAssertTrue(app.buttons["另外添加一份"].waitForExistence(timeout: 5))
        capture(app, name: "calendar-duplicate-copy-warning")
        dismissCalendarCopyWarning(app, outside: outside)
        app.terminate(); app.launch()
        searchForRecord(app, name: name); app.staticTexts[name].firstMatch.tap()
        let interview = app.staticTexts["视频面试"].firstMatch
        scrollTo(app, element: interview); interview.tap()
        scrollTo(app, element: calendar, fromTop: true)
        XCTAssertTrue(heading.exists)
        let restoredOutside = CGVector(dx: heading.frame.minX, dy: heading.frame.midY)
        calendar.tap()
        XCTAssertTrue(app.buttons["另外添加一份"].waitForExistence(timeout: 5), "The saved copy warning must persist after relaunch")
        dismissCalendarCopyWarning(app, outside: restoredOutside)
        let calendarApp = XCUIApplication(bundleIdentifier: "com.apple.mobilecal")
        calendarApp.launch()
        capture(calendarApp, name: "calendar-native-app-saved-copy-review")
        let nativeTree = XCTAttachment(string: calendarApp.debugDescription)
        nativeTree.name = "calendar-native-app-controls"; nativeTree.lifetime = .keepAlways; add(nativeTree)
        XCTAssertTrue(calendarApp.wait(for: .runningForeground, timeout: 8))
        let priorNames = (ProcessInfo.processInfo.environment["JOJO_CALENDAR_QA_CLEANUP"] ?? "")
            .split(separator: ",").map(String.init)
        for ownedName in [name] + priorNames {
            XCTAssertNotNil(ownedName.range(of: "^JoJoQA-Calendar-[0-9A-F]{8}$", options: .regularExpression))
            removeOwnedCalendarCopy(calendarApp, name: ownedName)
        }
        app.activate()
        XCTAssertTrue(app.buttons["tracker.interview.edit"].waitForExistence(timeout: 5), "Removing a system copy must leave the local interview available")
    }

    @MainActor
    private func removeOwnedCalendarCopy(_ calendar: XCUIApplication, name: String) {
        let title = name + " · Calendar QA"
        let event = calendar.buttons["event-shown:" + title]
        XCTAssertTrue(event.waitForExistence(timeout: 8), "Only this exact generated QA event may be opened for cleanup")
        event.tap()
        capture(calendar, name: "calendar-native-owned-copy-detail")
        let detail = XCTAttachment(string: calendar.debugDescription)
        detail.name = "calendar-native-owned-copy-delete-controls"; detail.lifetime = .keepAlways; add(detail)
        let exactTitle = calendar.descendants(matching: .any).matching(NSPredicate(format: "label == %@", title)).firstMatch
        XCTAssertTrue(exactTitle.waitForExistence(timeout: 5), "Require the exact owned event title before a destructive system action")
        let delete = calendar.buttons.matching(NSPredicate(format: "label IN %@", ["删除日程", "删除事件", "Delete Event"])).firstMatch
        scrollTo(calendar, element: delete)
        XCTAssertTrue(delete.isHittable); delete.tap()
        let confirmation = calendar.sheets.buttons.matching(NSPredicate(format: "label IN %@", ["删除日程", "删除事件", "Delete Event"])).firstMatch
        let confirmTree = XCTAttachment(string: calendar.debugDescription)
        confirmTree.name = "calendar-native-owned-copy-delete-confirmation"; confirmTree.lifetime = .keepAlways; add(confirmTree)
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        capture(calendar, name: "calendar-native-owned-copy-delete-confirmation")
        confirmation.tap()
        XCTAssertTrue(confirmation.waitForNonExistence(timeout: 5))
        XCTAssertTrue(event.waitForNonExistence(timeout: 8), "The exact system copy must disappear after confirmed deletion")
        capture(calendar, name: "calendar-native-owned-copy-removed")
    }

    @MainActor
    private func dismissCalendarCopyWarning(_ app: XCUIApplication, outside: CGVector) {
        // iOS 26 can adapt the confirmation dialog to a popover without a
        // separate Cancel row. Its native cancellation is an outside tap.
        let cancel = app.buttons.matching(identifier: "取消").allElementsBoundByIndex.last(where: { $0.isHittable })
        if let cancel { cancel.tap() }
        else {
            // Resolve the visible heading's left edge before presenting the
            // modal popover, which hides background elements from AX queries.
            app.coordinate(withNormalizedOffset: .zero).withOffset(outside).tap()
        }
        XCTAssertTrue(app.buttons["另外添加一份"].waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testRescheduledInterviewKeepsNewDateAfterRelaunch() throws {
        let app = launchLocalApp(contentSize: "UICTContentSizeCategoryAccessibilityXXXL")
        let name = createCalendarQAInterview(app)
        let status = app.buttons["tracker.interview.status"]
        scrollTo(app, element: status)
        status.tap()
        tapInnermostButton(app, identifier: "已改期")

        let day = app.datePickers["tracker.interview.day"]
        scrollTo(app, element: day)
        let year = day.pickerWheels.element(boundBy: 0)
        let original = try XCTUnwrap(year.value as? String)
        let digits = try XCTUnwrap(original.range(of: "[0-9]+", options: .regularExpression))
        let value = try XCTUnwrap(Int(original[digits]))
        let nextYear = original.replacingCharacters(in: digits, with: String(value + 1))
        year.adjust(toPickerWheelValue: nextYear)
        XCTAssertEqual(year.value as? String, nextYear)
        capture(app, name: "interview-actual-reschedule-date")
        let save = app.buttons["tracker.interview.save"]
        XCTAssertTrue(save.isEnabled)
        save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))

        app.terminate()
        app.launch()
        searchForRecord(app, name: name)
        app.staticTexts[name].firstMatch.tap()
        let interview = app.buttons["tracker.detail.interview.row"].firstMatch
        scrollTo(app, element: interview)
        interview.tap()
        let savedStatus = app.staticTexts["tracker.interview.status.value"]
        scrollTo(app, element: savedStatus)
        XCTAssertTrue(savedStatus.label.hasSuffix("已改期"))
        app.buttons["tracker.interview.edit"].tap()
        scrollTo(app, element: day)
        XCTAssertEqual(year.value as? String, nextYear)
        capture(app, name: "interview-reschedule-date-after-relaunch")
        app.buttons["tracker.interview.cancel"].tap()
    }

    @MainActor
    func testSystemCalendarDenialKeepsInterviewAndCanRetry() {
        let app = launchLocalApp()
        let name = createCalendarQAInterview(app)
        let calendar = app.buttons["tracker.interview.calendar"]
        scrollTo(app, element: calendar, fromTop: true); calendar.tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let permission = springboard.alerts.firstMatch
        if permission.waitForExistence(timeout: 3) {
            capture(springboard, name: "calendar-native-permission-before-denial")
            let deny = permission.buttons.matching(NSPredicate(format: "label == %@ OR label == %@", "不允许", "Don’t Allow")).firstMatch
            XCTAssertTrue(deny.exists); deny.tap()
        }
        let denied = app.alerts.staticTexts["未获得日历权限。你仍可在 JobPal 查看安排，或在系统设置中允许添加日历。"]
        XCTAssertTrue(denied.waitForExistence(timeout: 8), "This case requires an actual denied native permission; it must not accept a successful editor")
        capture(app, name: "calendar-native-denial-feedback")
        app.alerts.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts[name].exists)
        calendar.tap()
        XCTAssertTrue(denied.waitForExistence(timeout: 5))
        app.alerts.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["tracker.interview.edit"].isHittable)
    }

    @MainActor
    private func createCalendarQAInterview(_ app: XCUIApplication) -> String {
        selectTab(app, identifier: "house.fill")
        app.buttons["tracker.add"].tap()
        let name = "JoJoQA-Calendar-" + String(UUID().uuidString.prefix(8))
        let company = app.textFields["tracker.form.company"]
        XCTAssertTrue(company.waitForExistence(timeout: 5))
        replaceInput(company, with: name)
        let keyboardDone = app.buttons["tracker.form.keyboard.done"]
        if keyboardDone.exists { keyboardDone.tap() }
        let position = app.textFields["tracker.form.position"]
        scrollTo(app, element: position, fullyVisible: true)
        replaceInput(position, with: "Calendar QA")
        if keyboardDone.exists { keyboardDone.tap() }
        app.buttons["tracker.form.save"].tap()
        searchForRecord(app, name: name); app.staticTexts[name].firstMatch.tap()
        let add = app.buttons["tracker.detail.addInterview"]
        scrollTo(app, element: add, fromTop: true); add.tap()
        let save = app.buttons["tracker.interview.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertTrue(save.isEnabled)
        save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))
        let interview = app.buttons["tracker.detail.interview.row"].firstMatch
        scrollTo(app, element: interview); interview.tap()
        XCTAssertTrue(app.buttons["tracker.interview.edit"].waitForExistence(timeout: 5))
        return name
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
        selectTab(app, identifier: "house.fill")
        return app
    }

    @MainActor
    private func capture(_ app: XCUIApplication, name: String) {
        // Native modal animations can finish after their controls enter the AX tree.
        Thread.sleep(forTimeInterval: 0.5)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
