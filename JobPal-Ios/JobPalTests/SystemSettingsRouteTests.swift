import XCTest
import UIKit
@testable import JobPal

final class SystemSettingsRouteTests: XCTestCase {
    @MainActor
    func testSettingsURLUsesTheSystemRoute() throws {
        // A preview extension once shadowed this SDK constant and recursively
        // called itself, crashing before a denied-permission link could render.
        let url = try XCTUnwrap(URL(string: UIApplication.openSettingsURLString))
        XCTAssertEqual(url.scheme, "app-settings")
    }

    @MainActor
    func testNotificationSettingsUseTheDedicatedSystemRoute() throws {
        let url = try XCTUnwrap(URL(string: UIApplication.openNotificationSettingsURLString))
        XCTAssertEqual(url.scheme, "app-settings")
        XCTAssertNotEqual(url.absoluteString, UIApplication.openSettingsURLString)
    }
}
