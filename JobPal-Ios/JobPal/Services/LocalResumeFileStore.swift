import Foundation
import PDFKit
import CryptoKit

enum LocalResumeError: LocalizedError {
    case emptyName, unsupportedFile, invalidFile, fileTooLarge, missingFile, missingRecord, quota, unreadableStore

    var errorDescription: String? {
        let key: String
        switch self {
        case .emptyName: key = "jojo.resume.error.name"
        case .unsupportedFile: key = "jojo.resume.error.type"
        case .invalidFile: key = "jojo.resume.error.invalid"
        case .fileTooLarge: key = "jojo.resume.error.large"
        case .missingFile: key = "jojo.resume.error.missing"
        case .missingRecord: key = "jojo.resume.error.record"
        case .quota: key = "jojo.resume.error.quota"
        case .unreadableStore: key = "jojo.backup.recovery.message"
        }
        return key.localized
    }
}

/// 文件选择只读取草稿；确认保存后才在 App 文档目录创建独立副本。
struct LocalResumeAttachment {
    static let maximumBytes = 25 * 1024 * 1024
    let data: Data
    let filename: String
    let fileExtension: String
    var sizeDescription: String { ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file) }

    init(data: Data, filename: String) throws {
        let ext = (filename as NSString).pathExtension.lowercased()
        guard ["pdf", "txt"].contains(ext) else { throw LocalResumeError.unsupportedFile }
        guard data.count <= Self.maximumBytes else { throw LocalResumeError.fileTooLarge }
        guard !data.isEmpty else { throw LocalResumeError.invalidFile }
        if ext == "pdf" {
            guard let pdf = PDFDocument(data: data), !pdf.isLocked, pdf.pageCount > 0 else { throw LocalResumeError.invalidFile }
        } else {
            let text = String(data: data, encoding: .utf8) ??
                ((data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF])) ? String(data: data, encoding: .utf16) : nil)
            guard let text, !text.contains("\0"), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw LocalResumeError.invalidFile
            }
        }
        self.data = data
        self.filename = (filename as NSString).lastPathComponent
        self.fileExtension = ext
    }

    static func read(_ url: URL) throws -> Self {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        if let bytes = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, bytes > maximumBytes {
            throw LocalResumeError.fileTooLarge
        }
        return try Self(data: Data(contentsOf: url), filename: url.lastPathComponent)
    }
}

@MainActor
struct LocalResumeFileStore {
    let manager: DataManager
    private let writeFile: (Data, URL) throws -> Void

    init(manager: DataManager, writeFile: ((Data, URL) throws -> Void)? = nil) {
        self.manager = manager
        self.writeFile = writeFile ?? { try $0.write(to: $1, options: .atomic) }
    }

    /// 先校验和编码，再发布记录；失败只清理此次新建的文件，不触碰原件。
    func save(name: String, attachment: LocalResumeAttachment?, replacing id: UUID? = nil) throws -> Resume {
        guard manager.localReadErrors.isEmpty else { throw LocalResumeError.unreadableStore }
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw LocalResumeError.emptyName }
        let existing = id.flatMap { manager.getResume(byId: $0) }
        if id != nil, existing == nil { throw LocalResumeError.missingRecord }
        if existing == nil, !manager.canAddNewResume() { throw LocalResumeError.quota }
        guard attachment != nil || existing?.fileURL != nil else { throw LocalResumeError.missingFile }
        var resume = existing ?? Resume(name: name, lastUpdated: Date(), fileType: "", fileSize: "")
        resume.name = name
        resume.lastUpdated = Date()
        resume.syncMetadata.revision += existing == nil ? 0 : 1
        resume.syncMetadata.mutationID = UUID()
        resume.syncMetadata.modifiedAt = resume.lastUpdated
        var newURL: URL?
        do {
            if let attachment {
                try FileManager.default.createDirectory(at: manager.localDocumentsDirectory, withIntermediateDirectories: true)
                let destination = manager.localDocumentsDirectory.appendingPathComponent("resume-\(UUID().uuidString).\(attachment.fileExtension)")
                newURL = destination
                try writeFile(attachment.data, destination)
                resume.fileURL = destination
                resume.fileType = attachment.fileExtension.uppercased()
                resume.fileSize = attachment.sizeDescription
                resume.fileFingerprint = SHA256.hash(data: attachment.data).map { String(format: "%02x", $0) }.joined()
            }
            if manager.resumes.isEmpty { resume.isDefault = true }
            try manager.commitLocalResume(resume)
        } catch {
            if let newURL { try? FileManager.default.removeItem(at: newURL) }
            throw error
        }
        if let old = existing?.fileURL, old != resume.fileURL { manager.removeUnreferencedResumeFile(old) }
        return resume
    }
}
