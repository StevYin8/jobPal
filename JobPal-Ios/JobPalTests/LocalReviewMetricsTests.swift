import XCTest
@testable import JobPal

final class LocalReviewMetricsTests: XCTestCase {
    func testDailyActivityUsesRealDatesAndSameRecords() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = Date(timeIntervalSince1970: 86400 * 30)
        var job = Job(companyName: "同公司", position: "岗位", salary: "", isArchived: true)
        job.applicationDate = start
        job.applicationEvents = [ApplicationEvent(applicationID: job.id, eventType: .offer, occurredAt: start.addingTimeInterval(86400), sourceType: .manual)]
        let days = LocalReviewMetrics.applicationDays([job, job], from: start, through: start.addingTimeInterval(86400 * 2), calendar: calendar)
        XCTAssertEqual(days.count, 1)
        XCTAssertEqual(days.first?.date, start)
        XCTAssertEqual(days.first?.jobs.map(\.id), [job.id])
        XCTAssertTrue(LocalReviewMetrics.applicationDays([job], from: start.addingTimeInterval(1), through: start.addingTimeInterval(86400 * 2), calendar: calendar).isEmpty)
    }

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
    func testSavedOnlyAndTerminalStatusesNeverInventApplications() {
        let saved = (0..<3).map { Job(companyName: "同公司", position: "收藏\($0)", salary: "") }
        XCTAssertTrue(LocalReviewMetrics.applications([], from: .distantPast, through: .distantFuture).isEmpty)
        XCTAssertTrue(LocalReviewMetrics.applications(saved, from: .distantPast, through: .distantFuture).isEmpty)
        XCTAssertTrue(LocalReviewMetrics.interviewDays(saved, from: .distantPast, through: .distantFuture).isEmpty)
        for stage in [ApplicationStage.offer, .rejected, .withdrawn] {
            var job = saved[0]; job.applicationEvents = []
            job.detailedStage = stage
            XCTAssertTrue(LocalReviewMetrics.applications([job], from: .distantPast, through: .distantFuture).isEmpty)
        }
    }

    func testInterviewDaysDeduplicateRoundsKeepDistinctJobsAndArchivedHistory() {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let firstDay = calendar.date(from: DateComponents(year: 2026, month: 10, day: 31))!
        let secondDay = firstDay.addingTimeInterval(86400)
        var first = Job(companyName: "Same company", position: "iOS", salary: "", isArchived: true)
        first.applicationEvents = [
            ApplicationEvent(applicationID: first.id, eventType: .interview, occurredAt: firstDay, sourceType: .manual),
            ApplicationEvent(applicationID: first.id, eventType: .interview, occurredAt: firstDay.addingTimeInterval(120), sourceType: .manual),
            ApplicationEvent(applicationID: first.id, eventType: .interview, occurredAt: secondDay, sourceType: .manual),
            ApplicationEvent(applicationID: first.id, eventType: .interviewRescheduled, occurredAt: secondDay.addingTimeInterval(86400), sourceType: .manual)]
        var second = Job(companyName: "Same company", position: "Design", salary: "")
        second.applicationEvents = [ApplicationEvent(applicationID: second.id, eventType: .interview, occurredAt: firstDay, sourceType: .manual)]
        let days = LocalReviewMetrics.interviewDays([first, first, second], from: firstDay, through: secondDay.addingTimeInterval(86400), calendar: calendar)
        XCTAssertEqual(days.map(\.date), [firstDay, secondDay])
        XCTAssertEqual(Set(days[0].jobs.map(\.id)), Set([first.id, second.id]))
        XCTAssertEqual(days[1].jobs.map(\.id), [first.id])
        XCTAssertEqual(LocalReviewMetrics.jobs([first, second], entering: LocalReviewMetrics.interviewStages, from: firstDay, through: secondDay).count, 2)
        XCTAssertEqual(LocalReviewMetrics.interviewDays([first, second], from: secondDay, through: secondDay, calendar: calendar).first?.jobs.map(\.id), [first.id])
    }

    func testApplicationDayDoesNotDropActivityInLastMillisecond() {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = Date(timeIntervalSince1970: 86400 * 30)
        let midnight = start.addingTimeInterval(86400)
        var last = Job(companyName: "最后半毫秒", position: "岗位", salary: "")
        last.applicationDate = midnight.addingTimeInterval(-0.0005)
        var next = Job(companyName: "下日零点", position: "岗位", salary: "")
        next.applicationDate = midnight
        let days = LocalReviewMetrics.applicationDays([last, next], from: start, through: midnight, calendar: calendar)
        XCTAssertEqual(days.map(\.date), [start, midnight])
        XCTAssertEqual(days[0].jobs.map(\.id), [last.id])
        XCTAssertEqual(days[1].jobs.map(\.id), [next.id])
    }

    func testPendingJobsIncludeRescheduledAndOverdueButNotCanceledArchivedOrDistant() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let live = Job(companyName: "Same", position: "Live", salary: "")
        let canceled = Job(companyName: "Same", position: "Canceled", salary: "")
        let distant = Job(companyName: "Same", position: "Distant", salary: "")
        var archived = live; archived.isArchived = true
        func interview(_ job: Job, _ status: InterviewStatus, _ offset: Double) -> Interview {
            Interview(jobId: job.id, companyName: job.companyName, jobTitle: job.position,
                      date: now.addingTimeInterval(offset), startTime: "09:00", endTime: "10:00", location: "",
                      type: .video, status: status, customTypeName: "", notes: "")
        }
        let records = [interview(live, .rescheduled, -86400), interview(canceled, .canceled, 0), interview(distant, .scheduled, 9 * 86400)]
        XCTAssertEqual(LocalReviewMetrics.pendingJobs([live, live, canceled, distant], interviews: records, now: now).map(\.id), [live.id])
        XCTAssertTrue(LocalReviewMetrics.pendingJobs([archived], interviews: records, now: now).isEmpty)
    }

}
