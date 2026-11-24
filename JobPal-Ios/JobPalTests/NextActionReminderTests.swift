import XCTest
import UserNotifications
@testable import JobPal

@MainActor
final class NextActionReminderTests: XCTestCase {
    private final class Client: NextActionNotificationClient {
        var granted = true
        var authorizationError = false
        var authorizations = 0
        var pending: [String: UNNotificationRequest] = [:]
        var attempts = 0
        var failZeroOffset = false
        var holdFirstAdd = false
        var heldAdd: CheckedContinuation<Void, Error>?
        var removed: [String] = []
        func authorize() async throws -> Bool {
            authorizations += 1
            if authorizationError { throw CocoaError(.fileReadNoPermission) }
            return granted
        }
        func add(_ request: UNNotificationRequest) async throws {
            attempts += 1
            if holdFirstAdd && attempts == 1 { try await withCheckedThrowingContinuation { heldAdd = $0 } }
            if failZeroOffset && request.identifier.hasSuffix(".0") { throw CocoaError(.fileWriteUnknown) }
            pending[request.identifier] = request
        }
        func remove(_ identifiers: [String]) {
            removed += identifiers
            for id in identifiers { pending.removeValue(forKey: id) }
        }
    }
    private func action() -> NextAction {
        NextAction(applicationID: UUID(), title: "准备面试", dueAt: Date().addingTimeInterval(86_400),
                   timeZoneIdentifier: "Asia/Shanghai", reminderOffsetsSeconds: [0, 3_600])
    }
    func testOnlyAcceptedRequestsAreReturnedAndFailureIsVisible() async {
        let client = Client(); client.failZeroOffset = true
        let scheduler = NextActionNotificationScheduler(client: client)
        let complete = expectation(description: "schedule result")
        scheduler.schedule(action(), company: "公司", position: "职位") { result in
            XCTAssertEqual(result.identifiers.count, 1)
            XCTAssertEqual(Set(result.identifiers), Set(client.pending.keys))
            XCTAssertEqual(result.warningKey, "jojo.next.reminder.failed")
            complete.fulfill()
        }
        await fulfillment(of: [complete], timeout: 3)
    }
    func testPermissionDeniedAndAuthorizationErrorAreNotSuccessfulReminders() async {
        for denied in [true, false] {
            let client = Client(); client.granted = !denied; client.authorizationError = !denied
            let scheduler = NextActionNotificationScheduler(client: client)
            let complete = expectation(description: "permission result")
            scheduler.schedule(action(), company: "", position: "") { result in
                XCTAssertTrue(result.identifiers.isEmpty)
                XCTAssertEqual(result.warningKey, denied ? "jojo.next.reminder.denied" : "jojo.next.reminder.failed")
                XCTAssertEqual(client.attempts, 0)
                complete.fulfill()
            }
            await fulfillment(of: [complete], timeout: 3)
        }
    }
    func testLateAddCannotResurrectDeletedAction() async {
        let client = Client(); client.holdFirstAdd = true
        let scheduler = NextActionNotificationScheduler(client: client)
        let value = action()
        var called = false
        scheduler.schedule(value, company: "", position: "") { _ in called = true }
        for _ in 0..<1_000 { if client.heldAdd != nil { break }; await Task.yield() }
        XCTAssertNotNil(client.heldAdd)
        scheduler.cancel(value)
        client.heldAdd?.resume(); client.heldAdd = nil
        for _ in 0..<100 { await Task.yield() }
        XCTAssertTrue(client.pending.isEmpty)
        XCTAssertFalse(called)
    }
    func testLateOldEditCannotOverwriteOrCancelNewReminder() async {
        let client = Client(); client.holdFirstAdd = true
        let scheduler = NextActionNotificationScheduler(client: client)
        var value = action(); value.reminderOffsetsSeconds = [0]
        var oldCalled = false
        scheduler.schedule(value, company: "", position: "") { _ in oldCalled = true }
        for _ in 0..<1_000 { if client.heldAdd != nil { break }; await Task.yield() }
        XCTAssertNotNil(client.heldAdd)
        value.title = "新的行动"
        let complete = expectation(description: "new schedule")
        var accepted: [String] = []
        scheduler.schedule(value, company: "", position: "") { result in
            accepted = result.identifiers
            XCTAssertEqual(accepted.count, 1)
            complete.fulfill()
        }
        await fulfillment(of: [complete], timeout: 3)
        client.heldAdd?.resume(); client.heldAdd = nil
        for _ in 0..<100 { await Task.yield() }
        XCTAssertFalse(oldCalled)
        XCTAssertEqual(Set(client.pending.keys), Set(accepted))
        XCTAssertEqual(client.pending.values.first?.content.body, "新的行动")
    }
    func testCompletedAndPastActionsCancelOldRemindersWithoutRequestingPermission() async {
        let client = Client(), complete = expectation(description: "completion")
        complete.expectedFulfillmentCount = 2
        let scheduler = NextActionNotificationScheduler(client: client)
        var value = action(); value.notificationIDs = ["previous"]
        value.isCompleted = true
        scheduler.schedule(value, company: "", position: "") { result in
            XCTAssertTrue(result.identifiers.isEmpty); XCTAssertNil(result.warningKey); complete.fulfill()
        }
        value.isCompleted = false; value.dueAt = Date().addingTimeInterval(-10)
        scheduler.schedule(value, company: "", position: "") { result in
            XCTAssertTrue(result.identifiers.isEmpty)
            XCTAssertEqual(result.warningKey, "jojo.next.reminder.past"); complete.fulfill()
        }
        await fulfillment(of: [complete], timeout: 3)
        XCTAssertEqual(client.authorizations, 0)
        XCTAssertEqual(client.removed, ["previous", "previous"])
    }

    func testDeleteBeforeCallerPersistsAcceptedIDsStillCancelsAcceptedRequests() async {
        let client = Client(), complete = expectation(description: "accepted")
        let scheduler = NextActionNotificationScheduler(client: client)
        let value = action()
        scheduler.schedule(value, company: "", position: "") { result in
            XCTAssertEqual(result.identifiers.count, 2)
            complete.fulfill()
        }
        await fulfillment(of: [complete], timeout: 3)
        XCTAssertTrue(value.notificationIDs.isEmpty)
        scheduler.cancel(value)
        XCTAssertTrue(client.pending.isEmpty)
    }
}
