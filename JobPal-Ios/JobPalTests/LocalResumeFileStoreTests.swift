import XCTest
import UIKit
import PDFKit
@testable import JobPal

@MainActor
final class LocalResumeFileStoreTests: XCTestCase {
    private var cleanup: [() -> Void] = []
    override func tearDown() {
        cleanup.reversed().forEach { $0() }
        cleanup.removeAll()
        super.tearDown()
    }

    private func store() throws -> DataManager {
        let name = "JobPal.resume.test.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        cleanup.append { defaults.removePersistentDomain(forName: name); try? FileManager.default.removeItem(at: root) }
        return DataManager(defaults: defaults, startServices: false, documentsDirectory: root)
    }

    private func text(_ name: String = "resume.txt", _ content: String = "我的经历\n产品设计实习") throws -> LocalResumeAttachment {
        try LocalResumeAttachment(data: Data(content.utf8), filename: name)
    }

    func testSelectionIsOnlyDraftAndSavingCreatesIndependentCopyThatSurvivesReload() throws {
        let manager = try store()
        let source = manager.localDocumentsDirectory.deletingLastPathComponent().appendingPathComponent("source-\(UUID()).txt")
        try Data("外部原件".utf8).write(to: source)
        cleanup.append { try? FileManager.default.removeItem(at: source) }
        let draft = try LocalResumeAttachment.read(source)
        XCTAssertTrue(manager.resumes.isEmpty)
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: manager.localDocumentsDirectory.path).isEmpty)
        let resume = try LocalResumeFileStore(manager: manager).save(name: "  我的简历  ", attachment: draft)
        XCTAssertEqual(resume.name, "我的简历")
        XCTAssertTrue(resume.isDefault)
        XCTAssertNotEqual(resume.fileURL, source)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(resume.fileURL)), draft.data)
        XCTAssertEqual(try Data(contentsOf: source), draft.data)
        XCTAssertNotNil(resume.fileFingerprint)
        let reloaded = DataManager(defaults: manager.localDefaults, startServices: false, documentsDirectory: manager.localDocumentsDirectory)
        XCTAssertEqual(reloaded.resumes.count, 1)
        XCTAssertEqual(reloaded.resumes.first?.fileURL, resume.fileURL)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(reloaded.resumes.first?.fileURL)), draft.data)
    }

    func testReplacementPreservesIdentityMetadataAndBothJobLinksAndRemovesOldOwnedCopy() throws {
        let manager = try store()
        var original = try LocalResumeFileStore(manager: manager).save(name: "旧版本", attachment: text())
        original.versionName = "2026 校招"
        original.languageCode = "zh"
        original.createdAt = Date(timeIntervalSince1970: 12)
        manager.updateResume(original)
        var job = Job(companyName: "测试公司", position: "设计师", salary: "", selectedResumeId: original.id, resumeVersionID: original.id)
        manager.addJob(job)
        job = try XCTUnwrap(manager.getJob(byId: job.id))
        let replacement = try text("replacement.txt", "新的经历")
        let updated = try LocalResumeFileStore(manager: manager).save(name: "新版简历", attachment: replacement, replacing: original.id)
        XCTAssertEqual(updated.id, original.id)
        XCTAssertEqual(updated.isDefault, original.isDefault)
        XCTAssertEqual(updated.createdAt, original.createdAt)
        XCTAssertEqual(updated.versionName, original.versionName)
        XCTAssertEqual(updated.languageCode, original.languageCode)
        XCTAssertEqual(updated.syncMetadata.revision, original.syncMetadata.revision + 1)
        XCTAssertNotEqual(updated.fileFingerprint, original.fileFingerprint)
        XCTAssertEqual(manager.resumes.count, 1)
        XCTAssertEqual(manager.getJob(byId: job.id)?.selectedResumeId, original.id)
        XCTAssertEqual(manager.getJob(byId: job.id)?.resumeVersionID, original.id)
        XCTAssertFalse(FileManager.default.fileExists(atPath: try XCTUnwrap(original.fileURL).path))
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(updated.fileURL)), replacement.data)
        let reloaded = DataManager(defaults: manager.localDefaults, startServices: false, documentsDirectory: manager.localDocumentsDirectory)
        XCTAssertEqual(reloaded.getJob(byId: job.id)?.resumeVersionID, original.id)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(reloaded.getResume(byId: original.id)?.fileURL)), replacement.data)
    }

    func testRenameUsesExistingFileAndMissingAttachmentCanBeRecoveredWithReplacement() throws {
        let manager = try store()
        let first = try LocalResumeFileStore(manager: manager).save(name: "旧名称", attachment: text())
        let renamed = try LocalResumeFileStore(manager: manager).save(name: "新名称", attachment: nil, replacing: first.id)
        XCTAssertEqual(renamed.fileURL, first.fileURL)
        XCTAssertEqual(renamed.fileFingerprint, first.fileFingerprint)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: manager.localDocumentsDirectory.path).count, 1)
        try FileManager.default.removeItem(at: XCTUnwrap(renamed.fileURL))
        let recovered = try LocalResumeFileStore(manager: manager).save(name: "已恢复", attachment: text(), replacing: first.id)
        XCTAssertTrue(FileManager.default.fileExists(atPath: try XCTUnwrap(recovered.fileURL).path))
        XCTAssertEqual(recovered.id, first.id)
    }

    func testRejectedInputsQuotaAndDeletedRecordCannotMutateStore() throws {
        let manager = try store()
        let service = LocalResumeFileStore(manager: manager)
        XCTAssertThrowsError(try service.save(name: "  ", attachment: text()))
        XCTAssertThrowsError(try service.save(name: "简历", attachment: nil))
        XCTAssertThrowsError(try service.save(name: "简历", attachment: text(), replacing: UUID()))
        XCTAssertTrue(manager.resumes.isEmpty)
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: manager.localDocumentsDirectory.path).isEmpty)
        let first = try service.save(name: "唯一简历", attachment: text())
        let before = manager.localDefaults.data(forKey: "savedResumes")
        XCTAssertThrowsError(try service.save(name: "第二份", attachment: text()))
        XCTAssertEqual(manager.localDefaults.data(forKey: "savedResumes"), before)
        manager.addResume(first)
        XCTAssertEqual(manager.resumes.count, 1, "重复回调不应重复添加同一 ID")
        manager.setDefaultResume(id: UUID())
        XCTAssertTrue(manager.resumes[0].isDefault, "失效 ID 不能清除默认简历")
    }

    func testFailedReplacementCleansOnlyNewPartialFileAndKeepsOldBytesAndRecord() throws {
        let manager = try store()
        let old = try LocalResumeFileStore(manager: manager).save(name: "原简历", attachment: text())
        let before = manager.localDefaults.data(forKey: "savedResumes")
        let files = try FileManager.default.contentsOfDirectory(atPath: manager.localDocumentsDirectory.path)
        let failing = LocalResumeFileStore(manager: manager, writeFile: { bytes, destination in
            try bytes.write(to: destination)
            throw CocoaError(.fileWriteOutOfSpace)
        })
        XCTAssertThrowsError(try failing.save(name: "不应保存", attachment: text("new.txt", "替换文件"), replacing: old.id))
        XCTAssertEqual(manager.localDefaults.data(forKey: "savedResumes"), before)
        XCTAssertEqual(manager.resumes.first, old)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: manager.localDocumentsDirectory.path), files)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(old.fileURL)), try text().data)
    }

    func testOnlyUnreferencedAppOwnedFilesAreDeletedAndExternalSourceIsKept() throws {
        let manager = try store()
        let source = manager.localDocumentsDirectory.deletingLastPathComponent().appendingPathComponent("external-\(UUID()).txt")
        try Data("原件".utf8).write(to: source)
        cleanup.append { try? FileManager.default.removeItem(at: source) }
        var external = Resume(name: "外部旧记录", lastUpdated: Date(), fileType: "TXT", fileSize: "6 B", fileURL: source)
        manager.addResume(external)
        let symlink = manager.localDocumentsDirectory.appendingPathComponent("external-link.txt")
        try FileManager.default.createSymbolicLink(at: symlink, withDestinationURL: source)
        manager.removeUnreferencedResumeFile(symlink)
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
        manager.deleteResume(withId: external.id)
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
        let owned = try LocalResumeFileStore(manager: manager).save(name: "副本", attachment: text())
        external.id = UUID(); external.fileURL = owned.fileURL
        manager.isSubscriptionActive = true
        manager.addResume(external)
        manager.deleteResume(withId: owned.id)
        XCTAssertTrue(FileManager.default.fileExists(atPath: try XCTUnwrap(owned.fileURL).path), "其他记录引用同文件时保留")
        manager.deleteResume(withId: external.id)
        XCTAssertFalse(FileManager.default.fileExists(atPath: try XCTUnwrap(owned.fileURL).path))
    }

    func testRealPDFAndUnicodeTextValidationRejectsEmptyEncryptedOrMislabeledFiles() throws {
        let pdf = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 320, height: 480)).pdfData { context in
            context.beginPage()
            ("Resume" as NSString).draw(at: CGPoint(x: 20, y: 20), withAttributes: [.font: UIFont.systemFont(ofSize: 14)])
        }
        XCTAssertEqual(try LocalResumeAttachment(data: pdf, filename: "my.PDF").fileExtension, "pdf")
        let document = try XCTUnwrap(PDFDocument(data: pdf))
        let locked = try XCTUnwrap(document.dataRepresentation(options: [PDFDocumentWriteOption.userPasswordOption: "test-password", PDFDocumentWriteOption.ownerPasswordOption: "test-owner"]))
        XCTAssertThrowsError(try LocalResumeAttachment(data: locked, filename: "locked.pdf"))
        XCTAssertEqual(try text().fileExtension, "txt")
        let unicode = try XCTUnwrap("中文简历".data(using: .utf16))
        XCTAssertNoThrow(try LocalResumeAttachment(data: unicode, filename: "utf16.txt"))
        for (bytes, name) in [(Data(), "empty.txt"), (Data("  \n".utf8), "blank.txt"), (Data("not a PDF".utf8), "fake.pdf"), (Data([0, 1, 2]), "binary.txt"), (pdf, "resume.docx")] {
            XCTAssertThrowsError(try LocalResumeAttachment(data: bytes, filename: name), name)
        }
        XCTAssertThrowsError(try LocalResumeAttachment(data: Data(repeating: 65, count: LocalResumeAttachment.maximumBytes + 1), filename: "large.txt"))
    }

    func testUnreadableLocalStoreCannotBeOverwrittenByResumeImport() throws {
        let base = try store()
        let corrupt = Data("broken json".utf8)
        base.localDefaults.set(corrupt, forKey: "savedJobs")
        let manager = DataManager(defaults: base.localDefaults, startServices: false, documentsDirectory: base.localDocumentsDirectory)
        XCTAssertFalse(manager.localReadErrors.isEmpty)
        XCTAssertThrowsError(try LocalResumeFileStore(manager: manager).save(name: "简历", attachment: text()))
        XCTAssertTrue(manager.resumes.isEmpty)
        XCTAssertEqual(manager.localDefaults.data(forKey: "savedJobs"), corrupt)
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: manager.localDocumentsDirectory.path).isEmpty)
    }
}
