import XCTest
import UIKit
import PDFKit
@testable import JobPal

@MainActor
final class LocalBackupTests: XCTestCase {
    private var cleanup: [() -> Void] = []

    override func tearDown() {
        cleanup.reversed().forEach { $0() }
        cleanup = []
        super.tearDown()
    }

    private func store() throws -> (DataManager, UserProfileManager, CustomWorkflowManager, URL) {
        let name = "JobPal.backup.test.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        cleanup.append { defaults.removePersistentDomain(forName: name); try? FileManager.default.removeItem(at: directory) }
        return (DataManager(defaults: defaults, startServices: false, documentsDirectory: directory),
                UserProfileManager(defaults: defaults), CustomWorkflowManager(defaults: defaults), directory)
    }

    private func service(_ store: (DataManager, UserProfileManager, CustomWorkflowManager, URL)) -> LocalBackupService {
        LocalBackupService(manager: store.0, profile: store.1, workflows: store.2)
    }

    private func fixture(in store: (DataManager, UserProfileManager, CustomWorkflowManager, URL)) throws -> (Job, Resume, Data, Data) {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 12, height: 8)).image { context in
            UIColor.systemBlue.setFill(); context.fill(CGRect(x: 0, y: 0, width: 12, height: 8))
        }
        let imageData = try XCTUnwrap(image.pngData())
        let imageDirectory = store.3.appendingPathComponent("JobDescriptionImages", isDirectory: true)
        try FileManager.default.createDirectory(at: imageDirectory, withIntermediateDirectories: true)
        try imageData.write(to: imageDirectory.appendingPathComponent("role.png"))
        let pdf = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 320, height: 480)).pdfData { context in
            context.beginPage(); ("Local resume fixture" as NSString).draw(at: CGPoint(x: 20, y: 20), withAttributes: [.font: UIFont.systemFont(ofSize: 14)])
        }
        let pdfURL = store.3.appendingPathComponent("resume.pdf")
        try pdf.write(to: pdfURL)
        let resume = Resume(name: "产品设计简历", lastUpdated: Date(), fileType: "PDF", fileSize: "1 KB", fileURL: pdfURL)
        store.0.addResume(resume)
        let stage = CustomWorkflowStage(name: "作品集面试", mappedEventTypes: [.interview], legacyStatus: .interviewing, order: 0)
        let workflow = CustomWorkflow(name: "设计岗位", stages: [stage])
        store.2.save(workflow)
        var job = Job(companyName: "本地测试公司", position: "产品设计师", status: .interviewing, salary: "15K", notes: "保留笔记",
                      selectedResumeId: resume.id, descriptionType: .images, descriptionImagePaths: ["role.png"],
                      customWorkflowID: workflow.id, customStageID: stage.id, detailedStage: .finalRound, resumeVersionID: resume.id)
        let interview = Interview(jobId: job.id, companyName: job.companyName, jobTitle: job.position, date: Date(), startTime: "10:00", endTime: "11:00", location: "会议室", type: .video, status: .completed, customTypeName: "", notes: "准备事项", result: .success, feedback: "保留反馈")
        job.interviews = [interview]
        store.0.addJob(job)
        store.0.addInterview(interview)
        store.1.updateProfile(name: "本地同学", title: "正在出发")
        store.1.setJobIntention(JobIntention(workCities: ["杭州"], position: "产品设计师"), syncToServer: false)
        return (try XCTUnwrap(store.0.getJob(byId: job.id)), resume, imageData, pdf)
    }

    func testFullBackupRestoresAttachmentsProfileWorkflowAndHistoryAfterReload() throws {
        let source = try store(), target = try store()
        let fixture = try fixture(in: source)
        XCTAssertEqual(fixture.0.interviews.count, 1, "预置副本与独立面试写入不能重复")
        let exported = try service(source).exportData()
        let preview = try service(target).preview(exported, filename: "backup.json")
        let report = try service(target).restore(preview.archive, mode: .replace, restoreProfile: true)
        XCTAssertEqual(report.jobs, 1); XCTAssertEqual(report.interviews, 1); XCTAssertEqual(report.resumes, 1)
        let reloaded = DataManager(defaults: target.0.localDefaults, startServices: false, documentsDirectory: target.3)
        let job = try XCTUnwrap(reloaded.getJob(byId: fixture.0.id))
        XCTAssertEqual(job.detailedStage, .finalRound)
        XCTAssertEqual(job.applicationEvents.count, fixture.0.applicationEvents.count, "恢复不能追加人工进度或面试事件")
        XCTAssertEqual(job.interviews.count, 1)
        XCTAssertEqual(job.interviews.first?.feedback, "保留反馈")
        XCTAssertEqual(job.selectedResumeId, fixture.1.id)
        let path = try XCTUnwrap(job.descriptionImagePaths?.first)
        XCTAssertEqual(try Data(contentsOf: target.3.appendingPathComponent("JobDescriptionImages").appendingPathComponent(path)), fixture.2)
        let resume = try XCTUnwrap(reloaded.getResume(byId: fixture.1.id))
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(resume.fileURL)), fixture.3)
        XCTAssertEqual(UserProfileManager(defaults: target.0.localDefaults).jobIntention?.position, "产品设计师")
        XCTAssertEqual(CustomWorkflowManager(defaults: target.0.localDefaults).workflows.first?.name, "设计岗位")
    }

    func testMergeIsIdempotentAndKeepsLocalEditsAndFilePaths() throws {
        let source = try store(), target = try store()
        let fixture = try fixture(in: source)
        let preview = try service(target).preview(service(source).exportData(), filename: "backup.json")
        _ = try service(target).restore(preview.archive, mode: .merge, restoreProfile: false)
        var edited = try XCTUnwrap(target.0.getJob(byId: fixture.0.id))
        edited.notes = "本机较新的笔记"; target.0.updateJob(edited)
        let originalPath = target.0.resumes.first?.fileURL
        let report = try service(target).restore(preview.archive, mode: .merge, restoreProfile: false)
        XCTAssertEqual(report.jobs + report.interviews + report.resumes, 0)
        XCTAssertEqual(report.skipped, 3)
        XCTAssertEqual(target.0.getJob(byId: fixture.0.id)?.notes, "本机较新的笔记")
        XCTAssertEqual(target.0.resumes.first?.fileURL, originalPath)
        XCTAssertEqual(target.0.jobs.first?.interviews.count, 1)
    }

    func testInvalidArchivesAreRejectedBeforeRecordsOrFilesChange() throws {
        let source = try store(), target = try store()
        _ = try fixture(in: source)
        let archive = try service(target).preview(service(source).exportData(), filename: "backup.json").archive
        let retained = Job(companyName: "不能被覆盖", position: "工程师", salary: "")
        target.0.addJob(retained)
        let bytes = target.0.localDefaults.data(forKey: "savedJobs")
        var bad = archive
        bad.jobs.append(bad.jobs[0])
        XCTAssertThrowsError(try service(target).restore(bad, mode: .replace, restoreProfile: true))
        bad = archive; bad.jobs[0].descriptionImagesData = [Data("not an image".utf8).base64EncodedString()]
        XCTAssertThrowsError(try service(target).restore(bad, mode: .replace, restoreProfile: true))
        bad = archive; bad.resumes[0].fileData = Data("not a PDF".utf8).base64EncodedString()
        XCTAssertThrowsError(try service(target).restore(bad, mode: .replace, restoreProfile: true))
        bad = archive; bad.resumes[0].originalFileName = "../outside.pdf"
        XCTAssertThrowsError(try service(target).restore(bad, mode: .replace, restoreProfile: true))
        bad = archive; bad.version = "99.0"
        XCTAssertThrowsError(try service(target).restore(bad, mode: .replace, restoreProfile: true))
        bad = archive; bad.jobs = []
        XCTAssertThrowsError(try service(target).restore(bad, mode: .replace, restoreProfile: true))
        XCTAssertThrowsError(try service(target).preview(Data("broken JSON".utf8), filename: "broken.json"))
        XCTAssertEqual(target.0.localDefaults.data(forKey: "savedJobs"), bytes)
        XCTAssertEqual(target.0.jobs.map(\.id), [retained.id])
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: target.3.path).isEmpty)
    }

    func testMissingSourceAttachmentPreventsFalseSuccessfulExport() throws {
        let source = try store()
        let resume = Resume(name: "文件缺失", lastUpdated: Date(), fileType: "PDF", fileSize: "0 KB", fileURL: source.3.appendingPathComponent("missing.pdf"))
        source.0.addResume(resume)
        XCTAssertThrowsError(try service(source).exportData())
    }

    func testCorruptLocalDataIsNotOverwrittenAndReplacementPreservesRawCopy() throws {
        let target = try store()
        let broken = Data("broken saved jobs".utf8)
        target.0.localDefaults.set(broken, forKey: "savedJobs")
        let manager = DataManager(defaults: target.0.localDefaults, startServices: false, documentsDirectory: target.3)
        XCTAssertEqual(manager.localReadErrors, ["savedJobs"])
        XCTAssertFalse(manager.retryLocalRead())
        XCTAssertEqual(manager.localReadErrors, ["savedJobs"])
        manager.addJob(Job(companyName: "不应写入", position: "不应写入", salary: ""))
        XCTAssertEqual(manager.localDefaults.data(forKey: "savedJobs"), broken)
        let recovery = LocalBackupService(manager: manager, profile: target.1, workflows: target.2)
        XCTAssertThrowsError(try recovery.exportData())
        let archive = CompleteExportData(jobs: [ExportableJob(job: Job(companyName: "恢复成功", position: "设计师", salary: ""), descriptionImagesData: nil)], interviews: [], resumes: [])
        XCTAssertThrowsError(try recovery.restore(archive, mode: .merge, restoreProfile: false))
        _ = try recovery.restore(archive, mode: .replace, restoreProfile: false)
        XCTAssertTrue(manager.localReadErrors.isEmpty)
        XCTAssertEqual(DataManager(defaults: manager.localDefaults, startServices: false).jobs.first?.companyName, "恢复成功")
        let raw = try JSONDecoder().decode([String: [String: Data]].self, from: recovery.rawRecoveryData())
        XCTAssertTrue(raw.filter { $0.key != "current" }.contains { $0.value["savedJobs"] == broken })
    }

    func testRetryLocalReadLoadsRepairedRecords() throws {
        let target = try store()
        let defaults = target.0.localDefaults
        defaults.set(Data("broken saved jobs".utf8), forKey: "savedJobs")
        let manager = DataManager(defaults: defaults, startServices: false, documentsDirectory: target.3)
        let repaired = Job(companyName: "已修复", position: "设计师", salary: "")
        defaults.set(try JSONEncoder().encode([repaired]), forKey: "savedJobs")
        XCTAssertTrue(manager.retryLocalRead())
        XCTAssertTrue(manager.localReadErrors.isEmpty)
        XCTAssertEqual(manager.jobs.map(\.id), [repaired.id])
    }

    func testLegacyArrayAndVersion21WithoutMBTIKeepEmbeddedInterview() throws {
        let source = try store()
        var job = Job(companyName: "旧版", position: "设计师", salary: "")
        let interview = Interview(jobId: job.id, companyName: job.companyName, jobTitle: job.position, date: Date(), startTime: "10:00", endTime: "11:00", location: "", type: .video, customTypeName: "", notes: "")
        job.interviews = [interview]
        let legacy = try JSONEncoder().encode([job])
        let preview = try service(source).preview(legacy, filename: "legacy.json")
        XCTAssertEqual(preview.archive.interviews.first?.id, interview.id)
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        let pack = CompleteExportData(jobs: [ExportableJob(job: job, descriptionImagesData: nil)], interviews: [], resumes: [])
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: encoder.encode(pack)) as? [String: Any])
        json["version"] = "2.1"; json.removeValue(forKey: "mbtiResults")
        let older = try service(source).preview(JSONSerialization.data(withJSONObject: json), filename: "v21.json")
        XCTAssertEqual(older.archive.interviews.count, 1)
        XCTAssertTrue(older.archive.mbtiResults.isEmpty)
        _ = try service(source).restore(older.archive, mode: .replace, restoreProfile: false)
        XCTAssertEqual(source.0.jobs.first?.interviews.count, 1)
        XCTAssertEqual(source.0.interviews.count, 1)
    }

    func testDeletingResumeClearsBothJobReferences() throws {
        let source = try store()
        let fixture = try fixture(in: source)
        source.0.deleteResume(withId: fixture.1.id)
        XCTAssertNil(source.0.getJob(byId: fixture.0.id)?.selectedResumeId)
        XCTAssertNil(source.0.getJob(byId: fixture.0.id)?.resumeVersionID)
        XCTAssertNoThrow(try service(source).exportData())
    }
    func testAttachmentWriteFailureRollsBackNewFilesAndKeepsExistingRecords() throws {
        let source = try store(), target = try store()
        _ = try fixture(in: source)
        let archive = try service(target).preview(service(source).exportData(), filename: "backup.json").archive
        let existing = Job(companyName: "保留本机记录", position: "设计师", salary: "")
        target.0.addJob(existing)
        let original = target.0.localDefaults.data(forKey: "savedJobs")
        var writes = 0
        let failing = LocalBackupService(manager: target.0, profile: target.1, workflows: target.2, writeAttachment: { bytes, url in
            writes += 1
            if writes == 2 { throw CocoaError(.fileWriteOutOfSpace) }
            try bytes.write(to: url, options: .atomic)
        })
        XCTAssertThrowsError(try failing.restore(archive, mode: .replace, restoreProfile: true))
        XCTAssertEqual(writes, 2)
        XCTAssertEqual(target.0.jobs.map(\.id), [existing.id])
        XCTAssertEqual(target.0.localDefaults.data(forKey: "savedJobs"), original)
        XCTAssertTrue(target.0.resumes.isEmpty)
        let images = target.3.appendingPathComponent("JobDescriptionImages")
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: images.path).isEmpty)
        XCTAssertEqual(target.1.userName, "")
    }

    func testMergeKeepsLocalDefaultResumeAndExistingProfile() throws {
        let source = try store(), target = try store()
        _ = try fixture(in: source)
        let local = try fixture(in: target)
        target.1.updateProfile(name: "保留这个名字", title: "本机资料")
        let preview = try service(target).preview(service(source).exportData(), filename: "backup.json")
        _ = try service(target).restore(preview.archive, mode: .merge, restoreProfile: false)
        XCTAssertEqual(target.0.resumes.count, 2)
        XCTAssertEqual(target.0.resumes.filter(\.isDefault).map(\.id), [local.1.id])
        XCTAssertEqual(target.1.userName, "保留这个名字")
        let reloaded = DataManager(defaults: target.0.localDefaults, startServices: false, documentsDirectory: target.3)
        XCTAssertEqual(reloaded.resumes.filter(\.isDefault).map(\.id), [local.1.id])
    }

}
