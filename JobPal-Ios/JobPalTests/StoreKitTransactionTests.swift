import XCTest
import StoreKit
import StoreKitTest
@testable import JobPal

@MainActor
final class StoreKitTransactionTests: XCTestCase {
    func testLocalSDKPurchaseCancellationPendingApprovalRestoreAndRevocation() async throws {
        let session = try SKTestSession(configurationFileNamed: "Configuration")
        session.resetToDefaultState()
        guard session.allTransactions().isEmpty, !AuthService.shared.isLoggedIn else {
            XCTFail("Run only in the dedicated local StoreKit environment without an account or prior transactions")
            return
        }
        session.disableDialogs = true
        session.storefront = "CHN"
        defer {
            for transaction in session.allTransactions() { try? session.deleteTransaction(identifier: transaction.identifier) }
            session.resetToDefaultState()
        }
        let manager = StoreKitManager()
        for _ in 0..<100 {
            if !manager.products.isEmpty { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        let product = try XCTUnwrap(manager.monthlyProProduct)
        guard product.price == 28 else {
            XCTFail("The SDK must use the bundled local fixture before any transaction is exercised")
            return
        }
        try await session.setSimulatedError(.generic(.userCancelled), forAPI: .purchase)
        let cancelled = await manager.purchase(product)
        XCTAssertFalse(cancelled)
        XCTAssertEqual(manager.purchaseOutcome, .cancelled)
        XCTAssertFalse(manager.hasAnyProSubscription)
        try await session.setSimulatedError(nil, forAPI: .purchase)
        session.askToBuyEnabled = true
        let pending = await manager.purchase(product)
        XCTAssertFalse(pending)
        XCTAssertEqual(manager.purchaseOutcome, .pending)
        XCTAssertFalse(manager.hasAnyProSubscription)
        let transaction = try XCTUnwrap(session.allTransactions().first)
        try session.approveAskToBuyTransaction(identifier: transaction.identifier)
        for _ in 0..<100 {
            if manager.hasAnyProSubscription { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertTrue(manager.hasMonthlyPro)
        let restored = await manager.restorePurchases()
        XCTAssertTrue(restored)
        XCTAssertTrue(manager.hasMonthlyPro)
        try session.expireSubscription(productIdentifier: product.id)
        _ = await manager.updatePurchasedProducts()
        XCTAssertFalse(manager.hasAnyProSubscription)
    }
}
