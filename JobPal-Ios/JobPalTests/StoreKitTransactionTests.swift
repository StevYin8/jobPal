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
        session.locale = Locale(identifier: "zh_CN")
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
        guard session.disableDialogs, session.storefront == "CHN",
              product.price == 28, product.displayName == "JobPal Pro 月度订阅" else {
            XCTFail("The SDK must use the bundled local fixture before any transaction is exercised")
            return
        }
        try await session.setSimulatedError(.generic(.userCancelled), forAPI: .purchase)
        guard await session.simulatedError(forAPI: .purchase) == .generic(.userCancelled) else {
            XCTFail("The local test server must confirm its purchase override before any purchase call")
            return
        }
        let cancelled = await manager.purchase(product)
        XCTAssertFalse(cancelled)
        XCTAssertEqual(manager.purchaseOutcome, .cancelled)
        XCTAssertFalse(manager.hasAnyProSubscription)
        try await session.setSimulatedError(nil, forAPI: .purchase)
        session.askToBuyEnabled = true
        guard session.askToBuyEnabled,
              await session.simulatedError(forAPI: .purchase) == nil else {
            XCTFail("The local test server must confirm Ask to Buy before exercising it")
            return
        }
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
