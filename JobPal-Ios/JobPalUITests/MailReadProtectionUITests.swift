import XCTest

final class MailReadProtectionUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        guard ProcessInfo.processInfo.environment["LOCAL_FIXTURE_CONFIRMED"] == "OWNED_DEVICE" else {
            throw NSError(domain: "LocalFixture", code: 1)
        }
    }

    @MainActor
    func testPrepareOwnedLocalMailThroughActualImport() throws {
        let subject = try ownedSubject()
        let app = launch()
        let mail = app.trackerTab("envelope.fill")
        XCTAssertTrue(mail.waitForExistence(timeout: 8)); mail.tap()
        XCTAssertFalse(app.buttons["tracker.mail.storage.retry"].exists)
        try prepareDraft(app, subject: subject)
        let save = app.buttons["tracker.mail.local.save"]
        XCTAssertTrue(save.isEnabled); save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 8))
        let row = app.staticTexts[subject].firstMatch
        reveal(app, row); XCTAssertTrue(row.exists)
        capture(app, "mail-read-owned-original-imported")
        app.terminate(); app.launch(); mail.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 8))
        capture(app, "mail-read-owned-original-after-relaunch")
    }

    @MainActor
    func testUnreadableMailBlocksWritesAndRetriesAfterOriginalFileReturns() throws {
        let subject = try ownedSubject()
        let app = launch()
        let mail = app.trackerTab("envelope.fill")
        XCTAssertTrue(mail.waitForExistence(timeout: 8)); mail.tap()
        let retry = app.buttons["tracker.mail.storage.retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 8)); XCTAssertTrue(retry.isEnabled)
        XCTAssertFalse(app.staticTexts["暂无邮件"].exists)
        capture(app, "mail-read-unreadable-preserved-inbox")
        retry.tap()
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        try prepareDraft(app, subject: subject + " blocked draft")
        XCTAssertFalse(app.buttons["tracker.mail.local.save"].isEnabled, "A valid preview must remain unsavable while the real mail store is unreadable")
        capture(app, "mail-read-valid-preview-save-disabled")
        app.buttons["tracker.mail.local.cancel"].tap()
        let discard = app.buttons.matching(identifier: "tracker.mail.local.discard")
        XCTAssertTrue(discard.firstMatch.waitForExistence(timeout: 5))
        try XCTUnwrap(discard.allElementsBoundByIndex.last(where: { $0.isHittable })).tap()
        XCTAssertTrue(app.buttons["tracker.mail.local.save"].waitForNonExistence(timeout: 8))
        let profile = app.trackerTab("person.fill")
        profile.tap()
        let connections = app.buttons["邮箱连接"]
        reveal(app, connections); connections.tap()
        if app.alerts.firstMatch.waitForExistence(timeout: 2) {
            XCTAssertTrue(app.alerts.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "本机邮件数据未能读取")).firstMatch.exists)
            app.alerts.buttons["确定"].firstMatch.tap()
        }
        let provider = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Gmail")).firstMatch
        reveal(app, provider, allowDisabled: true)
        XCTAssertFalse(provider.isEnabled)
        capture(app, "mail-read-connection-controls-disabled")
        mail.tap()
        XCTAssertTrue(retry.waitForExistence(timeout: 8))
        capture(app, "mail-read-awaiting-original-file")
        // The host returns only the exact preserved original input after the
        // preceding assertions. Product state is changed solely by this real
        // retry button, never by a UI success flag or an injected account.
        let deadline = Date().addingTimeInterval(300)
        while retry.exists && Date() < deadline {
            reveal(app, retry); retry.tap()
            if retry.waitForNonExistence(timeout: 1) { break }
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTAssertFalse(retry.exists, "The actual retry must reload the returned readable file")
        let original = app.staticTexts[subject].firstMatch
        reveal(app, original); XCTAssertTrue(original.exists)
        XCTAssertFalse(app.staticTexts[subject + " blocked draft"].exists)
        capture(app, "mail-read-original-recovered-through-retry")
        try prepareDraft(app, subject: subject + " after recovery")
        let save = app.buttons["tracker.mail.local.save"]
        XCTAssertTrue(save.isEnabled); save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 8))
        app.terminate(); app.launch(); mail.tap()
        XCTAssertFalse(retry.exists)
        XCTAssertTrue(original.waitForExistence(timeout: 8))
        let added = app.staticTexts[subject + " after recovery"].firstMatch
        reveal(app, added); XCTAssertTrue(added.exists)
        capture(app, "mail-read-recovered-save-and-relaunch")
    }

    private func ownedSubject() throws -> String {
        let value = try XCTUnwrap(ProcessInfo.processInfo.environment["MAIL_READ_SUBJECT"])
        XCTAssertTrue(value.hasPrefix("JoJoQA-MailRead-"))
        return value
    }

    @MainActor
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        return app
    }

    @MainActor
    private func prepareDraft(_ app: XCUIApplication, subject: String) throws {
        let entry = app.buttons["tracker.mail.local.import"]
        reveal(app, entry); entry.tap()
        let input = app.textViews["tracker.mail.local.raw"]
        reveal(app, input); input.tap()
        let raw = "From: Recruiter <mail-read@example.test>\nDate: Fri, 20 Nov 2026 09:30:00 +0800\nSubject: " + subject + "\nMessage-ID: <" + UUID().uuidString + "@example.test>\nContent-Type: text/plain; charset=utf-8\n\nPlease attend the interview. This is an owned local QA message."
        input.typeText(raw)
        let preview = app.buttons["tracker.mail.local.preview"]
        reveal(app, preview); preview.tap()
        let heading = app.staticTexts["tracker.mail.local.subject"]
        reveal(app, heading); XCTAssertEqual(heading.label, subject)
    }

    @MainActor
    private func reveal(_ app: XCUIApplication, _ element: XCUIElement, allowDisabled: Bool = false) {
        let origin = app.coordinate(withNormalizedOffset: .zero)
        for _ in 0..<35 {
            let top = app.navigationBars.allElementsBoundByIndex.last(where: { $0.isHittable })?.frame.maxY ?? 64
            let tab = app.tabBars.allElementsBoundByIndex.first(where: { $0.isHittable })?.frame.minY ?? app.frame.maxY
            let keyboard = app.keyboards.firstMatch
            let bottom = min(tab, keyboard.exists && keyboard.frame.height > 0 ? keyboard.frame.minY : app.frame.maxY)
            if element.exists && (allowDisabled || element.isHittable) && element.frame.midY > top && element.frame.midY < bottom { return }
            let mid = (top + bottom) / 2
            let distance = min(120, max(30, (bottom - top) / 3))
            let down = element.exists && element.frame.minY < top
            origin.withOffset(CGVector(dx: app.frame.width - 8, dy: mid + (down ? -distance : distance)))
                .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: app.frame.width - 8, dy: mid + (down ? distance : -distance))))
        }
        capture(app, "mail-read-unreachable-control")
        XCTFail("The actual control must be reachable inside the foreground viewport")
    }

    @MainActor
    private func capture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = name; shot.lifetime = .keepAlways; add(shot)
        let tree = XCTAttachment(string: app.debugDescription); tree.name = name + "-hierarchy"; tree.lifetime = .keepAlways; add(tree)
    }
}
