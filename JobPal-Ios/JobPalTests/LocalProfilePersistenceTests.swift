import XCTest
@testable import JobPal

final class LocalProfilePersistenceTests: XCTestCase {
    func testInitializingProfileDoesNotClearSavedIntention() throws {
        let suite = "JobPal.profile.test.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let original = JobIntention(workCities: ["杭州"], position: "产品设计师", salaryRange: SalaryRange(min: 10, max: 15))
        let first = UserProfileManager(defaults: defaults)
        first.setJobIntention(original, syncToServer: false)
        let saved = try XCTUnwrap(defaults.data(forKey: "user_job_intention_v2"))
        let reloaded = UserProfileManager(defaults: defaults)
        XCTAssertEqual(reloaded.jobIntention, original)
        XCTAssertEqual(defaults.data(forKey: "user_job_intention_v2"), saved)
        reloaded.updateProfile(name: "本地同学", title: "正在出发")
        XCTAssertEqual(UserProfileManager(defaults: defaults).jobIntention, original)
        XCTAssertEqual(UserProfileManager(defaults: defaults).userName, "本地同学")
    }
    @MainActor
    func testRapidNextActionUpdatesDoNotOverwriteCompletedOrDeletedState() async throws {
        let manager = DataManager()
        let job = Job(companyName: "下一步一致性测试", position: "产品设计师", salary: "")
        manager.addJob(job)
        defer { manager.deleteJob(withId: job.id) }
        var action = NextAction(applicationID: job.id, title: "准备材料", dueAt: Date().addingTimeInterval(86_400), timeZoneIdentifier: TimeZone.current.identifier, reminderOffsetsSeconds: [])
        manager.setNextAction(action, for: job.id)
        manager.revalidateNextActionNotifications()
        action.title = "准备作品集"
        manager.setNextAction(action, for: job.id)
        action.isCompleted = true
        action.completedAt = Date()
        manager.setNextAction(action, for: job.id)
        for _ in 0..<4 { await Task.yield() }
        XCTAssertEqual(manager.getJob(byId: job.id)?.nextAction?.title, "准备作品集")
        XCTAssertEqual(manager.getJob(byId: job.id)?.nextAction?.isCompleted, true)
        XCTAssertEqual(DataManager().getJob(byId: job.id)?.nextAction?.isCompleted, true)
        manager.setNextAction(nil, for: job.id)
        for _ in 0..<4 { await Task.yield() }
        XCTAssertNil(manager.getJob(byId: job.id)?.nextAction)
        XCTAssertNil(DataManager().getJob(byId: job.id)?.nextAction)
        let latest = try XCTUnwrap(manager.getJob(byId: job.id)?.applicationEvents.last)
        XCTAssertEqual(latest.eventType, .note, "删除不能记录成创建下一步")
    }

}
