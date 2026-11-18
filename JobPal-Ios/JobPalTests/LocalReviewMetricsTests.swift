import XCTest
@testable import JobPal

final class LocalReviewMetricsTests: XCTestCase {
    func testNoInventedActivityFromCurrentStatusOrCreatedDate() {
        let job = Job(companyName: "同公司", position: "岗位A", status: .offer, salary: "")
        XCTAssertTrue(LocalReviewMetrics.jobs([job], entering: [.offer], from: .distantPast, through: .distantFuture).isEmpty)
        XCTAssertTrue(LocalReviewMetrics.applications([job], from: .distantPast, through: .distantFuture).isEmpty)
    }
    func testBoundariesDeduplicationAndArchivedHistory() {
        let start = Date(timeIntervalSince1970: 100), end = Date(timeIntervalSince1970: 200)
        var job = Job(companyName: "同公司", position: "岗位A", salary: "", isArchived: true)
        job.applicationDate = start
        job.applicationEvents = [ApplicationEvent(applicationID: job.id, eventType: .offer, occurredAt: end, sourceType: .manual)]
        XCTAssertEqual(LocalReviewMetrics.applications([job, job], from: start, through: end).count, 1)
        XCTAssertEqual(LocalReviewMetrics.jobs([job, job], entering: [.offer], from: start, through: end).count, 1)
        XCTAssertTrue(LocalReviewMetrics.jobs([job], entering: [.offer], from: start, through: end.addingTimeInterval(-1)).isEmpty)
    }
    func testReschedulingIsNotEnteringInterview() {
        var job = Job(companyName: "同公司", position: "岗位C", salary: "")
        job.applicationEvents = [ApplicationEvent(applicationID: job.id, eventType: .interviewRescheduled, occurredAt: Date(), sourceType: .manual)]
        XCTAssertTrue(LocalReviewMetrics.jobs([job], entering: [.interview], from: .distantPast, through: .distantFuture).isEmpty)
    }
    func testReversalMigrationAndWrongJobAreNotActivity() {
        var job = Job(companyName: "同公司", position: "岗位B", salary: "")
        let event = ApplicationEvent(applicationID: job.id, eventType: .offer, occurredAt: Date(), sourceType: .manual)
        job.applicationEvents = [event,
            ApplicationEvent(applicationID: job.id, eventType: .note, occurredAt: Date(), sourceType: .manual, reversesEventID: event.id),
            ApplicationEvent(applicationID: job.id, eventType: .offer, occurredAt: Date(), sourceType: .migration),
            ApplicationEvent(applicationID: UUID(), eventType: .offer, occurredAt: Date(), sourceType: .manual)]
        XCTAssertTrue(LocalReviewMetrics.jobs([job], entering: [.offer], from: .distantPast, through: .distantFuture).isEmpty)
    }
}
