import XCTest
import UIKit
@testable import JobPal

@MainActor
final class LocalJobEditorTests: XCTestCase {
    private var cleanup: [() -> Void] = []
    override func tearDown() {
        cleanup.reversed().forEach { $0() }
        cleanup.removeAll()
        super.tearDown()
    }
    private func store() throws -> (DataManager, CustomWorkflowManager) {
        let name = "JobPal.job.editor.test.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        cleanup.append { defaults.removePersistentDomain(forName: name); try? FileManager.default.removeItem(at: root) }
        return (DataManager(defaults: defaults, startServices: false, documentsDirectory: root), CustomWorkflowManager(defaults: defaults))
    }
    private func image(_ color: UIColor = .systemBlue) throws -> LocalJDImage {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 160)).image { context in
            color.setFill(); context.fill(CGRect(x: 0, y: 0, width: 100, height: 160))
        }
        return try LocalJDImage.selected(XCTUnwrap(image.pngData()))
    }
    private func draft() -> LocalJobDraft {
        var value = LocalJobDraft()
        value.company = "  本地公司  "; value.position = "设计师"
        value.description = "岗位描述"; value.jobURL = "careers.example.com/jobs/1"
        return value
    }
    private func editor(_ store: (DataManager, CustomWorkflowManager)) -> LocalJobEditor { LocalJobEditor(manager: store.0, workflows: store.1) }

    func testRealImagesTextLinksResumeAndMetadataPersistAfterReloadWithoutInventingDate() throws {
        let store = try store()
        let resume = Resume(name: "简历", lastUpdated: Date(), fileType: "TXT", fileSize: "3 B")
        store.0.addResume(resume)
        var draft = draft(); draft.stage = .assessment; draft.images = [try image(), try image(.systemPink)]
        draft.notes = "准备作品集"; draft.salary = " 15K "; draft.location = "杭州"
        draft.resumeID = resume.id; draft.contactPerson = "联系人"; draft.contactEmail = "qa@example.com"
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: store.0.localDocumentsDirectory.path).isEmpty)
        let job = try editor(store).save(draft)
        XCTAssertEqual(job.companyName, "本地公司"); XCTAssertEqual(job.salary, "15K")
        XCTAssertEqual(job.detailedStage, .assessment); XCTAssertEqual(job.status, .applied)
        XCTAssertEqual(job.jobUrl, "https://careers.example.com/jobs/1")
        XCTAssertEqual(job.sourceURL, job.jobUrl); XCTAssertNil(job.applicationDate)
        XCTAssertEqual(job.selectedResumeId, resume.id); XCTAssertEqual(job.resumeVersionID, resume.id)
        XCTAssertEqual(job.applicationEvents.count, 1); XCTAssertEqual(job.applicationEvents.first?.stage, .assessment)
        let reloaded = DataManager(defaults: store.0.localDefaults, startServices: false, documentsDirectory: store.0.localDocumentsDirectory)
        let saved = try XCTUnwrap(reloaded.getJob(byId: job.id))
        XCTAssertEqual(saved.notes, draft.notes); XCTAssertEqual(saved.description, draft.description)
        XCTAssertEqual(saved.contactPerson, draft.contactPerson); XCTAssertEqual(saved.contactEmail, draft.contactEmail)
        XCTAssertEqual(saved.jobDescriptionSnapshot, draft.description); XCTAssertNotNil(saved.snapshotCapturedAt)
        XCTAssertEqual(saved.descriptionImagePaths?.count, 2)
        for (item, path) in zip(draft.images, saved.descriptionImagePaths ?? []) {
            guard case .pending(_, let bytes) = item else { return XCTFail("预期为新选图片") }
            XCTAssertEqual(try Data(contentsOf: editor(store).imageDirectory.appendingPathComponent(path)), bytes)
            XCTAssertNotNil(editor(store).thumbnail(.stored(path)))
        }
    }

    func testEditingOldDraftPreservesConcurrentStageNotesInterviewsNextActionAndOriginURL() throws {
        let store = try store()
        var original = try editor(store).save(draft())
        original.sourceURL = "https://source.example.com/original"
        store.0.updateJob(original)
        original = try XCTUnwrap(store.0.getJob(byId: original.id))
        let interview = Interview(jobId: original.id, companyName: original.companyName, jobTitle: original.position, date: Date(), startTime: "10:00", endTime: "11:00", location: "线上", type: .video, status: .scheduled, customTypeName: "", notes: "")
        store.0.addInterview(interview)
        store.0.setStage(.offer, for: original.id)
        var current = try XCTUnwrap(store.0.getJob(byId: original.id))
        current.notes = "最新沟通信息"
        current.nextAction = NextAction(applicationID: current.id, title: "确认入职", dueAt: nil, timeZoneIdentifier: nil, reminderOffsetsSeconds: [])
        store.0.updateJob(current)
        let eventCount = try XCTUnwrap(store.0.getJob(byId: original.id)).applicationEvents.count
        var edited = LocalJobDraft(job: original); edited.company = "新公司名称"; edited.location = "上海"
        edited.jobURL = "https://careers.example.com/jobs/2"
        let saved = try editor(store).save(edited, original: original)
        XCTAssertEqual(saved.companyName, edited.company); XCTAssertEqual(saved.location, edited.location)
        XCTAssertEqual(saved.detailedStage, .offer); XCTAssertEqual(saved.notes, "最新沟通信息")
        XCTAssertEqual(saved.interviews.count, 1); XCTAssertEqual(saved.nextAction?.title, "确认入职")
        XCTAssertEqual(saved.applicationEvents.count, eventCount, "未改变进度的编辑不能追加阶段事件")
        XCTAssertEqual(saved.sourceURL, original.sourceURL, "独立来源链接不能被职位链接覆盖")
    }

    func testDeletingSnapshotIsRespectedByNoteAndDescriptionEdits() throws {
        let store = try store(); let original = try editor(store).save(draft())
        store.0.deleteJobDescriptionSnapshot(for: original.id)
        var changed = LocalJobDraft(job: original); changed.notes = "只改笔记"
        let saved = try editor(store).save(changed, original: original)
        XCTAssertNil(saved.jobDescriptionSnapshot); XCTAssertNil(saved.snapshotCapturedAt)
        var changedText = LocalJobDraft(job: saved); changedText.description = "更新后的 JD"
        let result = try editor(store).save(changedText, original: saved)
        XCTAssertEqual(result.description, changedText.description); XCTAssertNil(result.jobDescriptionSnapshot)
    }

    func testAttachmentFailureRollsBackEveryNewFileAndLeavesOldRecordAndImageUntouched() throws {
        let store = try store()
        var first = draft(); first.images = [try image()]
        let original = try editor(store).save(first)
        let oldPath = try XCTUnwrap(original.descriptionImagePaths?.first)
        let bytes = try Data(contentsOf: editor(store).imageDirectory.appendingPathComponent(oldPath))
        let before = store.0.localDefaults.data(forKey: "savedJobs")
        var changed = LocalJobDraft(job: original)
        changed.images += [try image(.systemGreen), try image(.systemPink)]
        changed.notes = "不应保存"
        var calls = 0
        let failing = LocalJobEditor(manager: store.0, workflows: store.1, writeImage: { data, url in
            calls += 1; try data.write(to: url)
            if calls == 2 { throw CocoaError(.fileWriteOutOfSpace) }
        })
        XCTAssertThrowsError(try failing.save(changed, original: original))
        XCTAssertEqual(calls, 2); XCTAssertEqual(store.0.localDefaults.data(forKey: "savedJobs"), before)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: failing.imageDirectory.path), [oldPath])
        XCTAssertEqual(try Data(contentsOf: failing.imageDirectory.appendingPathComponent(oldPath)), bytes)
    }

    func testReorderRemoveAndTextPriorityPreserveOtherContentAndSharedAttachments() throws {
        let store = try store()
        var first = draft(); first.images = [try image(), try image(.systemPink), try image(.systemGreen)]
        let job = try editor(store).save(first)
        let paths = try XCTUnwrap(job.descriptionImagePaths)
        var edited = LocalJobDraft(job: job)
        edited.images = [.stored(paths[2]), .stored(paths[0])]; edited.descriptionType = .text
        let saved = try editor(store).save(edited, original: job)
        XCTAssertEqual(saved.descriptionImagePaths, [paths[2], paths[0]])
        XCTAssertEqual(saved.description, first.description)
        XCTAssertFalse(FileManager.default.fileExists(atPath: editor(store).imageDirectory.appendingPathComponent(paths[1]).path))
        let other = Job(companyName: "另一条记录", position: "岗位", salary: "", descriptionImagePaths: [paths[0]])
        store.0.addJob(other)
        store.0.deleteJob(withId: saved.id)
        XCTAssertTrue(FileManager.default.fileExists(atPath: editor(store).imageDirectory.appendingPathComponent(paths[0]).path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: editor(store).imageDirectory.appendingPathComponent(paths[2]).path))
        store.0.deleteJob(at: IndexSet(integer: 0))
        XCTAssertFalse(FileManager.default.fileExists(atPath: editor(store).imageDirectory.appendingPathComponent(paths[0]).path))
    }

    func testInvalidInputsAreRejectedBeforeAnyFilesOrRecordsAreWritten() throws {
        let store = try store()
        var input = draft(); input.company = "  "
        XCTAssertThrowsError(try editor(store).save(input))
        for url in ["javascript:alert(1)", "file:///tmp/test", "ftp://example.com/a", "https://user:password@example.com", "https://", "https://bad host.example.com"] {
            input = draft(); input.jobURL = url
            XCTAssertThrowsError(try editor(store).save(input), url)
        }
        input = draft(); input.images = try (0..<6).map { _ in try image() }
        XCTAssertThrowsError(try editor(store).save(input))
        input = draft(); input.images = [.stored("../outside.png")]
        XCTAssertThrowsError(try editor(store).save(input))
        input = draft(); input.resumeID = UUID()
        XCTAssertThrowsError(try editor(store).save(input))
        XCTAssertThrowsError(try LocalJDImage.selected(Data("not an image".utf8)))
        XCTAssertTrue(store.0.jobs.isEmpty)
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: store.0.localDocumentsDirectory.path).isEmpty)
    }

    func testArchivedDeletedAndCorruptRecordsCannotBeOverwritten() throws {
        let store = try store(); let original = try editor(store).save(draft())
        var edited = LocalJobDraft(job: original); edited.company = "不可覆盖"
        store.0.archiveJob(original)
        XCTAssertThrowsError(try editor(store).save(edited, original: original))
        store.0.deleteJob(withId: original.id)
        XCTAssertThrowsError(try editor(store).save(edited, original: original))
        let bad = Data("bad json".utf8); store.0.localDefaults.set(bad, forKey: "savedJobs")
        let corrupt = DataManager(defaults: store.0.localDefaults, startServices: false, documentsDirectory: store.0.localDocumentsDirectory)
        XCTAssertThrowsError(try LocalJobEditor(manager: corrupt, workflows: store.1).save(draft()))
        XCTAssertEqual(store.0.localDefaults.data(forKey: "savedJobs"), bad)
    }

    func testCustomStageValidationExpiredMembershipAndSwitchBackToBuiltin() throws {
        let store = try store()
        let stage = CustomWorkflowStage(name: "作品集面试", mappedEventTypes: [.interview], legacyStatus: .interviewing, order: 0)
        let workflow = CustomWorkflow(name: "设计流程", stages: [stage]); store.1.save(workflow)
        var input = draft(); input.customWorkflowID = workflow.id; input.customStageID = stage.id
        XCTAssertThrowsError(try editor(store).save(input), "未订阅不能选择新自定义流程")
        store.0.isSubscriptionActive = true
        input.customStageID = UUID(); XCTAssertThrowsError(try editor(store).save(input))
        input.customStageID = stage.id
        let job = try editor(store).save(input)
        XCTAssertEqual(job.detailedStage, .interview); XCTAssertEqual(job.applicationEvents.last?.summary, stage.name)
        store.0.isSubscriptionActive = false
        var edited = LocalJobDraft(job: job); edited.notes = "过期后仍可维护原记录"
        let preserved = try editor(store).save(edited, original: job)
        XCTAssertEqual(preserved.customWorkflowID, workflow.id)
        store.1.delete(workflow)
        XCTAssertThrowsError(try editor(store).save(LocalJobDraft(job: preserved), original: preserved))
        edited = LocalJobDraft(job: preserved); edited.customWorkflowID = nil; edited.customStageID = nil; edited.stage = .applied
        let builtin = try editor(store).save(edited, original: preserved)
        XCTAssertNil(builtin.customWorkflowID); XCTAssertEqual(builtin.detailedStage, .applied)
    }

    func testQuotaStillAllowsEditsAndArchivingReleasesCapacity() throws {
        let store = try store()
        for index in 0..<5 {
            XCTAssertTrue(store.0.addJob(Job(companyName: "公司\(index)", position: "岗位", salary: "")))
        }
        XCTAssertFalse(store.0.addJob(Job(companyName: "第六家公司", position: "岗位", salary: "")))
        XCTAssertThrowsError(try editor(store).save(draft()))
        let original = store.0.jobs[0]
        var edited = LocalJobDraft(job: original); edited.notes = "满额时仍可编辑"
        XCTAssertNoThrow(try editor(store).save(edited, original: original))
        store.0.archiveJob(original)
        XCTAssertNoThrow(try editor(store).save(draft()))
        store.0.unarchiveJob(original)
        XCTAssertEqual(store.0.jobs.filter { !$0.isArchived }.count, 5)
        XCTAssertEqual(store.0.getJob(byId: original.id)?.isArchived, true)
        store.0.isSubscriptionActive = true
        store.0.unarchiveJob(original)
        XCTAssertEqual(store.0.jobs.filter { !$0.isArchived }.count, 6)
        store.0.isSubscriptionActive = false
        XCTAssertEqual(store.0.jobs.count, 6)
        XCTAssertThrowsError(try editor(store).save(draft()))
    }
}
