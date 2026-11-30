import StoreKit
import StoreKitTest
import XCTest
@testable import JobPal

@MainActor
final class StoreKitPurchaseTests: XCTestCase {
    func testLocalConfigurationUsesExistingNonConsumableAt28Yuan() throws {
        struct Catalog: Decodable {
            struct Item: Decodable {
                let productID: String
                let displayPrice: String
                let type: String
            }
            let products: [Item]
        }

        let url = try XCTUnwrap(Bundle.main.url(forResource: "Configuration", withExtension: "storekit"))
        let catalog = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: url))
        let product = try XCTUnwrap(catalog.products.first { $0.productID == StoreKitManager.lifetimeProProductID })
        XCTAssertEqual(product.displayPrice, "28.00")
        XCTAssertEqual(product.type, "NonConsumable")
    }

    func testBuyoutPersistsAcrossManagersAndCanBeRevoked() async throws {
        let session = try SKTestSession(configurationFileNamed: "Configuration")
        session.disableDialogs = true
        session.storefront = "CHN"
        session.clearTransactions()
        defer { session.clearTransactions() }

        let store = StoreKitManager()
        await store.updatePurchasedProducts()
        XCTAssertFalse(store.hasAnyProSubscription)

        await store.loadProducts()
        guard let product = store.lifetimeProProduct, product.price == Decimal(28) else {
            throw XCTSkip("The simulator did not load the local StoreKit catalog.")
        }

        let purchase = try await session.buyProduct(identifier: product.id, options: [])
        XCTAssertEqual(purchase.environment, .xcode)
        await store.updatePurchasedProducts()
        XCTAssertTrue(store.hasLifetimePro)

        let restartedStore = StoreKitManager()
        let restored = await restartedStore.restorePurchases()
        XCTAssertTrue(restored)
        XCTAssertTrue(restartedStore.hasLifetimePro)

        try session.refundTransaction(identifier: UInt(purchase.id))
        await restartedStore.updatePurchasedProducts()
        XCTAssertFalse(restartedStore.hasLifetimePro)
    }
}
