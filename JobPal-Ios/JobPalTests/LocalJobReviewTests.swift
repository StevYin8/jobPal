import XCTest
@testable import JobPal

final class LocalJobReviewTests: XCTestCase {
    func testTrendUsesEventDatesWhileConversionUsesApplicationCohort() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let today = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 24, hour: 12)))
        let yesterday = try XCTUnwrap(calendar.date(byAdding: .day, value: -1, to: today))
        let prior = try XCTUnwrap(calendar.date(byAdding: .day, value: -8, to: today))
        var older = Job(companyName: "Older", position: "Engineer", status: .applied, applicationDate: prior, salary: "")
        var recent = Job(companyName: "Recent", position: "Designer", status: .offer, applicationDate: yesterday, salary: "")
        let archived = Job(companyName: "Archived", position: "Designer", status: .applied, applicationDate: today,
                           salary: "", isArchived: true)
        let reply = ApplicationEvent(applicationID: recent.id, eventType: .recruiterScreen, occurredAt: yesterday,
                                     sourceType: .confirmedMail, createdAt: yesterday)
        recent.applicationEvents = [
            reply,
            ApplicationEvent(applicationID: recent.id, eventType: .note, occurredAt: today,
                             sourceType: .manual, reversesEventID: reply.id, createdAt: today),
            ApplicationEvent(applicationID: recent.id, eventType: .offer, occurredAt: today, sourceType: .manual)
        ]
        older.applicationEvents = [
            ApplicationEvent(applicationID: older.id, eventType: .interview, occurredAt: yesterday, sourceType: .confirmedMail),
            ApplicationEvent(applicationID: older.id, eventType: .finalRound, occurredAt: today, sourceType: .confirmedMail)
        ]
        let first = Interview(jobId: recent.id, companyName: recent.companyName, jobTitle: recent.position, date: today,
                              startTime: "11:00", endTime: "11:30", location: "", type: .video, customTypeName: "", notes: "")
        var second = first
        second.id = UUID()
        second.status = .rescheduled
        var canceled = first
        canceled.id = UUID()
        canceled.status = .canceled
        let snapshot = LocalAnalyticsSnapshot(jobs: [older, recent, archived], interviews: [first, second, canceled], now: today, calendar: calendar)
        let report = LocalJobReview(snapshot: snapshot, allInterviews: [first, second, canceled], days: 7)

        XCTAssertEqual(report.activity(.applied).map(\.job.id), [recent.id])
        XCTAssertEqual(report.activity(.reply).map(\.job.id), [older.id])
        XCTAssertEqual(report.bins(for: .reply).map(\.activities.count).reduce(0, +), 1)
        XCTAssertEqual(report.activity(.interview).count, 2)
        XCTAssertEqual(report.canceledInterviews(in: report.range), 1)
        XCTAssertEqual(report.conversion(.interview, for: report.cohort).map(\.job.id), [recent.id])
        XCTAssertEqual(report.conversion(.offer, for: report.cohort).map(\.job.id), [recent.id])
        XCTAssertTrue(report.conversion(.reply, for: report.cohort).isEmpty)
    }

    func testAvatarPersistsLocallyAndCanBeRemoved() throws {
        let suite = "JobPal.ProfileAvatar." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let profile = UserProfileManager(defaults: defaults)
        let data = Data([1, 2, 3])
        profile.setLocalAvatar(data)
        XCTAssertEqual(UserProfileManager(defaults: defaults).avatarData, data)
        profile.setLocalAvatar(nil)
        XCTAssertNil(UserProfileManager(defaults: defaults).avatarData)
    }
}
