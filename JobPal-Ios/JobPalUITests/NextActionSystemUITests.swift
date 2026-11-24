import XCTest

final class NextActionSystemUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor
    func testDeniedReminderKeepsActionAndOpensSettings() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        if app.buttons["onboarding.skip"].waitForExistence(timeout: 3) { app.buttons["onboarding.skip"].tap() }
        let home = app.trackerTab("house.fill")
        XCTAssertTrue(home.waitForExistence(timeout: 8)); home.tap()
        app.buttons["tracker.add"].tap()
        let company = app.textFields["tracker.form.company"]
        XCTAssertTrue(company.waitForExistence(timeout: 5))
        let name = "JoJoQA-Notification-" + String(UUID().uuidString.prefix(8))
        company.tap(); company.typeText(name)
        app.textFields["tracker.form.position"].tap()
        app.textFields["tracker.form.position"].typeText("Reminder QA")
        app.buttons["tracker.form.save"].tap()
        XCTAssertTrue(app.buttons["tracker.form.save"].waitForNonExistence(timeout: 5))
        let row = app.staticTexts[name].firstMatch
        scroll(app, to: row); row.tap()
        XCTAssertTrue(app.navigationBars["职位详情"].waitForExistence(timeout: 5))
        let edit = app.buttons["tracker.detail.nextAction"]
        scroll(app, to: edit); edit.tap()
        let due = app.switches["tracker.next.hasDue"]
        XCTAssertTrue(due.waitForExistence(timeout: 5))
        due.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        XCTAssertEqual(due.value as? String, "1")
        chooseReminder(app, title: "提前 1 小时")
        capture(app, name: "notification-editor-future-deadline")
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "notification-native-deadline-controls"
        hierarchy.lifetime = .keepAlways; add(hierarchy)
        let title = "JoJoQA reminder " + String(UUID().uuidString.prefix(6))
        let input = app.textFields["tracker.next.title"]
        scroll(app, to: input); input.tap(); input.typeText(title)
        app.buttons["tracker.next.save"].tap()

        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let permission = springboard.alerts.firstMatch
        if permission.waitForExistence(timeout: 3) {
            XCTAssertTrue(permission.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@ OR label CONTAINS[c] %@", "通知", "notification")).firstMatch.exists)
            capture(springboard, name: "notification-native-permission-before-denial")
            let deny = permission.buttons.matching(NSPredicate(format: "label IN %@", ["不允许", "Don't Allow", "Don’t Allow"])).firstMatch
            XCTAssertTrue(deny.exists); deny.tap()
        }
        let warning = app.descendants(matching: .any).matching(identifier: "tracker.next.reminder.warning").firstMatch
        XCTAssertTrue(warning.waitForExistence(timeout: 10), "Actual notification denial must preserve the action and explain the missing reminder")
        XCTAssertTrue(app.staticTexts[title].exists)
        capture(app, name: "notification-denial-action-retained")
        scroll(app, to: edit, fromTop: true); edit.tap()
        let settingsPath = app.staticTexts["tracker.next.settings.path"]
        scroll(app, to: settingsPath)
        XCTAssertTrue(settingsPath.label.contains("设置 → App → JobPal → 通知"))
        capture(app, name: "notification-manual-settings-path")
        let settings = app.buttons["tracker.next.settings"]
        scroll(app, to: settings); settings.tap()
        let preferences = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        XCTAssertTrue(preferences.wait(for: .runningForeground, timeout: 8))
        let authorization = preferences.switches.matching(NSPredicate(format: "label CONTAINS %@ OR label CONTAINS[c] %@", "允许通知", "Allow Notifications")).firstMatch
        let openedNotificationSettings = authorization.waitForExistence(timeout: 15)
        if openedNotificationSettings {
            XCTAssertEqual(authorization.value as? String, "0")
        }
        capture(preferences, name: openedNotificationSettings ? "notification-real-settings-opened" : "notification-settings-fallback")
        app.activate()
        XCTAssertTrue(app.buttons["tracker.next.save"].waitForExistence(timeout: 5))
        chooseReminder(app, title: "不提醒")
        app.buttons["tracker.next.save"].tap()
        XCTAssertTrue(warning.waitForNonExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts[title].exists, "Turning off a reminder must retain the saved action")
        capture(app, name: "notification-off-action-retained")
        XCTAssertTrue(openedNotificationSettings, "The deep link must reach the notification permission switch directly")
    }

    @MainActor
    func testDeadlineControlsCanBeCancelledWithoutSavingAnAction() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        if app.buttons["onboarding.skip"].waitForExistence(timeout: 3) { app.buttons["onboarding.skip"].tap() }
        let home = app.trackerTab("house.fill")
        XCTAssertTrue(home.waitForExistence(timeout: 8)); home.tap()
        app.buttons["tracker.add"].tap()
        let company = app.textFields["tracker.form.company"]
        XCTAssertTrue(company.waitForExistence(timeout: 5))
        let name = "JoJoQA-Deadline-" + String(UUID().uuidString.prefix(8))
        company.tap(); company.typeText(name)
        app.textFields["tracker.form.position"].tap(); app.textFields["tracker.form.position"].typeText("Deadline QA")
        app.buttons["tracker.form.save"].tap()
        XCTAssertTrue(app.buttons["tracker.form.save"].waitForNonExistence(timeout: 5))
        let row = app.staticTexts[name].firstMatch
        scroll(app, to: row); row.tap()
        XCTAssertTrue(app.navigationBars["职位详情"].waitForExistence(timeout: 5))
        let edit = app.buttons["tracker.detail.nextAction"]
        scroll(app, to: edit); edit.tap()
        let due = app.switches["tracker.next.hasDue"]
        XCTAssertTrue(due.waitForExistence(timeout: 5)); due.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        XCTAssertEqual(due.value as? String, "1")
        let nav = app.navigationBars["下一步"]
        XCTAssertTrue(nav.exists)
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let outside = origin.withOffset(CGVector(dx: nav.frame.midX, dy: nav.frame.midY))
        let chooser = app.datePickers.firstMatch.buttons.firstMatch
        XCTAssertTrue(chooser.exists)
        chooser.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5)).tap()
        capture(app, name: "notification-native-calendar-controls")
        let calendar = XCTAttachment(string: app.debugDescription)
        calendar.name = "notification-native-calendar-hierarchy"; calendar.lifetime = .keepAlways; add(calendar)
        outside.tap()
        chooser.coordinate(withNormalizedOffset: CGVector(dx: 0.90, dy: 0.5)).tap()
        capture(app, name: "notification-native-time-controls")
        let time = XCTAttachment(string: app.debugDescription)
        time.name = "notification-native-time-hierarchy"; time.lifetime = .keepAlways; add(time)
        outside.tap()
        app.buttons["tracker.next.cancel"].tap()
        let confirm = app.buttons.matching(identifier: "tracker.next.confirm")
        XCTAssertTrue(confirm.firstMatch.waitForExistence(timeout: 5)); confirm.element(boundBy: confirm.count - 1).tap()
        XCTAssertTrue(app.buttons["tracker.next.save"].waitForNonExistence(timeout: 5))
        scroll(app, to: edit, fromTop: true); edit.tap()
        XCTAssertEqual(app.switches["tracker.next.hasDue"].value as? String, "0", "Cancelled date controls must not create a saved action")
        XCTAssertFalse(app.buttons["tracker.next.save"].isEnabled)
        app.buttons["tracker.next.cancel"].tap()
        XCTAssertTrue(app.buttons["tracker.next.save"].waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testAuthorizedReminderIsDeliveredByTheSystemAndCanBeTurnedOff() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        if app.buttons["onboarding.skip"].waitForExistence(timeout: 3) { app.buttons["onboarding.skip"].tap() }
        let home = app.trackerTab("house.fill")
        XCTAssertTrue(home.waitForExistence(timeout: 8)); home.tap()
        app.buttons["tracker.add"].tap()
        let company = app.textFields["tracker.form.company"]
        XCTAssertTrue(company.waitForExistence(timeout: 5))
        let name = "JoJoQA-Delivery-" + String(UUID().uuidString.prefix(8))
        company.tap(); company.typeText(name)
        app.textFields["tracker.form.position"].tap(); app.textFields["tracker.form.position"].typeText("Reminder QA")
        app.buttons["tracker.form.save"].tap()
        XCTAssertTrue(app.buttons["tracker.form.save"].waitForNonExistence(timeout: 5))
        let row = app.staticTexts[name].firstMatch
        scroll(app, to: row); row.tap()
        XCTAssertTrue(app.navigationBars["职位详情"].waitForExistence(timeout: 5))
        let edit = app.buttons["tracker.detail.nextAction"]
        scroll(app, to: edit); edit.tap()
        let due = app.switches["tracker.next.hasDue"]
        XCTAssertTrue(due.waitForExistence(timeout: 5)); due.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        let target = Date().addingTimeInterval(3_600 + 240)
        let components = Calendar.current.dateComponents([.month, .day, .hour, .minute], from: target)
        let chooser = app.datePickers.firstMatch.buttons.firstMatch
        XCTAssertTrue(chooser.exists)
        let nav = app.navigationBars["下一步"]
        let outside = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: nav.frame.midX, dy: nav.frame.midY))
        chooser.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5)).tap()
        let day = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "\(components.month!)月\(components.day!)日 ")).firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: 5)); day.tap()
        outside.tap()
        chooser.coordinate(withNormalizedOffset: CGVector(dx: 0.90, dy: 0.5)).tap()
        XCTAssertEqual(app.pickerWheels.count, 2)
        app.pickerWheels.element(boundBy: 0).adjust(toPickerWheelValue: String(format: "%02d", components.hour!))
        app.pickerWheels.element(boundBy: 1).adjust(toPickerWheelValue: String(format: "%02d", components.minute!))
        outside.tap()
        chooseReminder(app, title: "提前 1 小时")
        let title = "JoJoQA delivery " + String(UUID().uuidString.prefix(6))
        let input = app.textFields["tracker.next.title"]
        scroll(app, to: input); input.tap(); input.typeText(title)
        capture(app, name: "notification-real-future-time-before-save")
        app.buttons["tracker.next.save"].tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let permission = springboard.alerts.firstMatch
        if permission.waitForExistence(timeout: 3) {
            XCTAssertTrue(permission.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@ OR label CONTAINS[c] %@", "通知", "notification")).firstMatch.exists)
            capture(springboard, name: "notification-native-permission-before-allow")
            let allow = permission.buttons.matching(NSPredicate(format: "label IN %@", ["允许", "Allow"])).firstMatch
            XCTAssertTrue(allow.exists); allow.tap()
        }
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 10))
        let warning = app.descendants(matching: .any).matching(identifier: "tracker.next.reminder.warning").firstMatch
        XCTAssertFalse(warning.exists, "Native authorization must schedule the actual action without a denial or scheduling error")
        XCUIDevice.shared.press(.home)
        let delivered = springboard.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        let remaining = max(1, target.addingTimeInterval(-3_600).timeIntervalSinceNow + 45)
        let appeared = delivered.waitForExistence(timeout: remaining)
        capture(springboard, name: "notification-native-delivery-result")
        XCTAssertTrue(appeared, "Only the actual SpringBoard notification body proves delivery; a stored request identifier is insufficient")
        app.activate()
        scroll(app, to: edit, fromTop: true); edit.tap()
        chooseReminder(app, title: "不提醒")
        app.buttons["tracker.next.save"].tap()
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5))
        XCTAssertFalse(warning.exists)
        capture(app, name: "notification-delivered-action-retained-after-off")
    }

    @MainActor
    private func chooseReminder(_ app: XCUIApplication, title: String) {
        let picker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "提醒")).firstMatch
        scroll(app, to: picker); picker.tap()
        let choices = app.buttons.matching(NSPredicate(format: "label == %@", title))
        XCTAssertTrue(choices.firstMatch.waitForExistence(timeout: 5))
        guard let choice = choices.allElementsBoundByIndex.last(where: { $0.isHittable }) else {
            XCTFail("The actual reminder option must be hittable"); return
        }
        choice.tap()
    }

    @MainActor
    private func scroll(_ app: XCUIApplication, to element: XCUIElement, fromTop: Bool = false) {
        let origin = app.coordinate(withNormalizedOffset: .zero)
        func bounds() -> (CGFloat, CGFloat) {
            let top = app.navigationBars.allElementsBoundByIndex.last(where: { $0.isHittable })?.frame.maxY ?? 64
            let bottom = app.tabBars.allElementsBoundByIndex.first(where: { $0.isHittable })?.frame.minY ?? app.frame.maxY
            return (top, bottom)
        }
        func drag(down: Bool, distance: CGFloat = 100) {
            let (top, bottom) = bounds()
            let mid = (top + bottom) / 2
            let amount = min(distance, max(30, (bottom - top) / 3))
            origin.withOffset(CGVector(dx: app.frame.width - 8, dy: mid + (down ? -amount : amount)))
                .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: app.frame.width - 8, dy: mid + (down ? amount : -amount))))
        }
        if fromTop && !(element.exists && element.isHittable) {
            for _ in 0..<12 { drag(down: true, distance: 160) }
        }
        for _ in 0..<35 {
            let (top, bottom) = bounds()
            if element.exists && element.isHittable && element.frame.midY > top && element.frame.midY < bottom { return }
            drag(down: element.exists && element.frame.minY < top)
        }
        capture(app, name: "notification-unreachable-control")
        let tree = XCTAttachment(string: app.debugDescription)
        tree.lifetime = .keepAlways; add(tree)
        XCTFail("Cannot reach the expected native control; see the captured hierarchy")
    }

    @MainActor
    private func capture(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
}
