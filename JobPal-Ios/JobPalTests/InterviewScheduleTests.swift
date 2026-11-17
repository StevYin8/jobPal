import XCTest
@testable import JobPal

final class InterviewScheduleTests: XCTestCase {
    func testSelectedDayAndTimeAreCombinedForReminders() throws {
        let day = try XCTUnwrap(InterviewSchedule.time("00:00", on: Date(timeIntervalSince1970: 1_800_000_000)))
        let start = try XCTUnwrap(InterviewSchedule.time("09:05", on: Date()))
        let end = try XCTUnwrap(InterviewSchedule.time("10:10", on: Date()))
        let result = try XCTUnwrap(InterviewSchedule.interval(on: day, start: start, end: end))
        XCTAssertTrue(Calendar.current.isDate(result.start, inSameDayAs: day))
        XCTAssertEqual(InterviewSchedule.string(result.start), "09:05")
        XCTAssertEqual(InterviewSchedule.string(result.end), "10:10")
    }

    func testEqualAndReversedTimesAreRejected() throws {
        let start = try XCTUnwrap(InterviewSchedule.time("10:00", on: Date()))
        let earlier = try XCTUnwrap(InterviewSchedule.time("09:00", on: Date()))
        XCTAssertNil(InterviewSchedule.interval(on: Date(), start: start, end: start))
        XCTAssertNil(InterviewSchedule.interval(on: Date(), start: start, end: earlier))
        XCTAssertNil(InterviewSchedule.time("25:00", on: Date()))
        XCTAssertNil(InterviewSchedule.time("09:90", on: Date()))
        XCTAssertNil(InterviewSchedule.time("invalid:09:30", on: Date()))
        XCTAssertNil(InterviewSchedule.time("09:", on: Date()))
    }

    @MainActor
    func testAddingInterviewKeepsOneCopyAndAdvancesDetailedStage() throws {
        let manager = DataManager()
        let job = Job(companyName: "面试一致性测试", position: "产品经理", salary: "")
        manager.addJob(job)
        defer { manager.deleteJob(withId: job.id) }
        let interview = Interview(
            id: UUID(), jobId: job.id, companyName: job.companyName, jobTitle: job.position,
            date: Date(), startTime: "14:00", endTime: "15:00", location: "", type: .video,
            status: .scheduled, customTypeName: "", notes: "", result: .none, feedback: ""
        )
        manager.addInterview(interview)
        manager.addInterview(interview)
        let updated = try XCTUnwrap(manager.getJob(byId: job.id))
        XCTAssertEqual(manager.interviews.filter { $0.jobId == job.id }.count, 1)
        XCTAssertEqual(updated.interviews.count, 1)
        XCTAssertEqual(updated.detailedStage, .interview)
        XCTAssertEqual(updated.status, .interviewing)
        XCTAssertTrue(updated.applicationEvents.contains { $0.stage == .interview })
        manager.recordInterviewResult(.failure, for: interview.id)
        XCTAssertEqual(manager.getJob(byId: job.id)?.detailedStage, .rejected)
        XCTAssertEqual(manager.getInterview(byId: interview.id)?.status, .completed)
        manager.recordInterviewResult(.none, for: interview.id)
        XCTAssertEqual(manager.getInterview(byId: interview.id)?.result, InterviewResult.none)
        XCTAssertEqual(manager.getInterview(byId: interview.id)?.status, .completed)
        manager.setStage(.withdrawn, for: job.id)
        manager.recordInterviewResult(.failure, for: interview.id)
        XCTAssertEqual(manager.getJob(byId: job.id)?.detailedStage, .withdrawn)
    }
    @MainActor
    func testArchiveRestoreAndDeletionPreserveThenRemoveRelatedData() throws {
        let manager = DataManager()
        let job = Job(companyName: "归档一致性测试", position: "设计师", salary: "", notes: "保留的笔记")
        manager.addJob(job)
        defer { manager.deleteJob(withId: job.id) }
        let interview = Interview(jobId: job.id, companyName: job.companyName, jobTitle: job.position,
                                  date: Date(), startTime: "14:00", endTime: "15:00", location: "线上",
                                  type: .video, customTypeName: "", notes: "准备材料")
        manager.addInterview(interview)
        manager.recordInterviewResult(.success, for: interview.id)
        manager.setInterviewStatus(.canceled, for: interview.id)
        XCTAssertEqual(manager.getInterview(byId: interview.id)?.result, InterviewResult.none)
        XCTAssertEqual(manager.getJob(byId: job.id)?.interviews.first?.status, .canceled)
        manager.setInterviewStatus(.rescheduled, for: interview.id)
        manager.archiveJob(try XCTUnwrap(manager.getJob(byId: job.id)))
        let archived = try XCTUnwrap(DataManager().getJob(byId: job.id))
        XCTAssertTrue(archived.isArchived)
        XCTAssertEqual(archived.notes, "保留的笔记")
        XCTAssertEqual(archived.interviews.count, 1)
        XCTAssertEqual(archived.detailedStage, .interview)
        manager.unarchiveJob(archived)
        let restored = try XCTUnwrap(DataManager().getJob(byId: job.id))
        XCTAssertFalse(restored.isArchived)
        XCTAssertEqual(restored.interviews.first?.status, .rescheduled)
        manager.deleteJob(withId: job.id)
        let reloaded = DataManager()
        XCTAssertNil(reloaded.getJob(byId: job.id))
        XCTAssertNil(reloaded.getInterview(byId: interview.id))
    }

}
