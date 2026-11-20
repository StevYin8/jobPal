import XCTest

final class ExternalLinksUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        guard ProcessInfo.processInfo.environment["LOCAL_FIXTURE_CONFIRMED"] == "OWNED_DEVICE" else {
            throw NSError(domain: "LocalFixture", code: 1)
        }
    }

    @MainActor
    func testLegalDocumentsOpenActualPagesAndReturnToUpgrade() throws {
        try legalDocuments(large: false)
    }

    @MainActor
    func testLegalDocumentsAtMaximumTextOpenActualPagesAndReturn() throws {
        try legalDocuments(large: true)
    }

    @MainActor
    func testAboutContactOpensExpectedNativeBrowserAddressAndReturns() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        let profile = app.trackerTab("person.fill")
        XCTAssertTrue(profile.waitForExistence(timeout: 8)); profile.tap()
        let about = app.buttons["关于我们"]
        reveal(app, about); about.tap()
        let contact = app.buttons["tracker.about.contact.web"]
        reveal(app, contact); XCTAssertTrue(contact.isEnabled); contact.tap()
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 10))
        capture(safari, "external-contact-native-browser-opened")
        let address = safari.textFields["TabBarItemTitle"]
        XCTAssertTrue(address.waitForExistence(timeout: 10)); address.tap()
        let deadline = Date().addingTimeInterval(10)
        var actual: URL?
        repeat {
            actual = safari.textFields.allElementsBoundByIndex.compactMap { $0.value as? String }
                .compactMap(URL.init(string:)).first { $0.host?.hasSuffix("xiaohongshu.com") == true }
            if actual == nil { Thread.sleep(forTimeInterval: 0.25) }
        } while actual == nil && Date() < deadline
        let url = try XCTUnwrap(actual, "The actual native address must expose the intended contact host")
        XCTAssertTrue(["www.xiaohongshu.com", "xiaohongshu.com"].contains(url.host ?? ""))
        XCTAssertEqual(url.path, "/user/profile/5f128dcf00000000010053d8")
        app.activate()
        XCTAssertTrue(contact.waitForExistence(timeout: 8)); XCTAssertFalse(app.alerts.firstMatch.exists)
        capture(app, "external-contact-returned-to-about")
    }

    @MainActor
    private func legalDocuments(large: Bool) throws {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        let profile = app.trackerTab("person.fill")
        XCTAssertTrue(profile.waitForExistence(timeout: 8)); profile.tap()
        let workflow = app.buttons["自定义求职流程"]
        reveal(app, workflow); workflow.tap()
        let add = app.buttons["tracker.workflow.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5)); add.tap()
        let close = app.buttons["tracker.billing.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        let loading = app.descendants(matching: .any).matching(identifier: "tracker.billing.loading").firstMatch
        XCTAssertTrue(loading.waitForNonExistence(timeout: 35))
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        let prefix = large ? "external-maximum-legal-" : "external-legal-"
        for (label, heading, key) in [
            ("续费协议", "订阅服务协议", "subscription"),
            ("用户协议", "用户服务协议", "terms"),
            ("隐私政策", "隐私政策", "privacy")
        ] {
            let link = app.buttons[label]
            reveal(app, link); XCTAssertTrue(link.isEnabled); link.tap()
            XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 10))
            capture(safari, prefix + key + "-opened")
            let title = safari.webViews.descendants(matching: .any).matching(NSPredicate(format: "label == %@", heading)).firstMatch
            XCTAssertTrue(title.waitForExistence(timeout: 25), "Actual expected document content must load in native Safari")
            capture(safari, prefix + key + "-actual-content")
            app.activate()
            XCTAssertTrue(close.waitForExistence(timeout: 8))
            XCTAssertTrue(link.exists)
        }
        XCTAssertTrue(close.isHittable); close.tap()
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        capture(app, prefix + "returned-and-upgrade-closed")
    }

    @MainActor
    private func reveal(_ app: XCUIApplication, _ element: XCUIElement) {
        let origin = app.coordinate(withNormalizedOffset: .zero)
        for _ in 0..<30 {
            let close = app.buttons["tracker.billing.close"]
            let navBottom = app.navigationBars.allElementsBoundByIndex.last(where: { $0.isHittable })?.frame.maxY ?? 64
            let top = close.exists && close.isHittable ? max(navBottom, close.frame.maxY) : navBottom
            let bottom = app.tabBars.allElementsBoundByIndex.first(where: { $0.isHittable })?.frame.minY ?? app.frame.maxY - 12
            if element.exists && element.isHittable && element.frame.midY > top && element.frame.midY < bottom { return }
            let mid = (top + bottom) / 2
            let distance = min(120, max(30, (bottom - top) / 3))
            let down = element.exists && element.frame.minY < top
            origin.withOffset(CGVector(dx: app.frame.width - 8, dy: mid + (down ? -distance : distance)))
                .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: app.frame.width - 8, dy: mid + (down ? distance : -distance))))
        }
        capture(app, "external-link-unreachable")
        XCTFail("The actual external-link control must be visible and hittable")
    }

    @MainActor
    private func capture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = name; shot.lifetime = .keepAlways; add(shot)
        let tree = XCTAttachment(string: app.debugDescription); tree.name = name + "-hierarchy"; tree.lifetime = .keepAlways; add(tree)
    }
}
