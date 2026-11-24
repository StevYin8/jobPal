import XCTest
import StoreKitTest

@MainActor
final class NativeStoreEnvironmentTests: XCTestCase {
    func testNativeConfigurationReadbackBeforeAnyProductOrPurchase() throws {
        let session = try SKTestSession(configurationFileNamed: "Configuration")
        guard session.allTransactions().isEmpty else {
            XCTFail("The new isolated host must have no prior transactions"); return
        }
        session.resetToDefaultState()
        defer { session.resetToDefaultState() }
        session.disableDialogs = false
        let dialogsOff = session.disableDialogs
        XCTAssertFalse(dialogsOff)
        session.disableDialogs = true
        session.storefront = "CHN"
        session.locale = Locale(identifier: "zh_CN")
        let values: [String: String] = [
            "disableDialogsFirstRead": String(dialogsOff),
            "disableDialogs": String(session.disableDialogs),
            "storefront": session.storefront,
            "locale": session.locale.identifier,
            "transactionCount": String(session.allTransactions().count)
        ]
        let evidence = XCTAttachment(data: try JSONSerialization.data(withJSONObject: values, options: [.sortedKeys]), uniformTypeIdentifier: "public.json")
        evidence.name = "native-store-configuration-readback"; evidence.lifetime = .keepAlways; add(evidence)
        XCTAssertTrue(session.disableDialogs, "The real test server must read back its dialog override")
        XCTAssertEqual(session.storefront, "CHN")
        XCTAssertEqual(session.locale.identifier, "zh_CN")
        XCTAssertTrue(session.allTransactions().isEmpty)
        // No Product lookup, purchase, account, Pro state, or network fixture.
    }
}
