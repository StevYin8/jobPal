import Foundation
import UIKit
import ImageIO
import UniformTypeIdentifiers

/// 已存图片保留路径；新选图片只在草稿中持有字节，不提前创建文件。
enum LocalJDImage: Identifiable, Equatable {
    case stored(String)
    case pending(UUID, Data)
    var id: String {
        switch self { case .stored(let path): return "stored-" + path; case .pending(let id, _): return id.uuidString }
    }
    static let maximumBytes = 25 * 1024 * 1024
    static func selected(_ data: Data) throws -> Self {
        guard data.count <= maximumBytes, !data.isEmpty, UIImage(data: data) != nil else { throw LocalJobError.invalidImage }
        return .pending(UUID(), data)
    }
    static func read(_ url: URL) throws -> Self {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        if let bytes = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, bytes > maximumBytes { throw LocalJobError.invalidImage }
        return try selected(Data(contentsOf: url))
    }
    static func fileExtension(for data: Data) -> String {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let type = CGImageSourceGetType(source) else { return "jpg" }
        return UTType(type as String)?.preferredFilenameExtension ?? "jpg"
    }
}

enum LocalJobError: LocalizedError {
    case required, invalidURL, invalidImage, imageCount, missingRecord, archived, quota, workflow, resume, unreadableStore
    var errorDescription: String? {
        switch self {
        case .required: return "jojo.form.error.required".localized
        case .invalidURL: return "jojo.form.error.url".localized
        case .invalidImage: return "jojo.form.error.image".localized
        case .imageCount: return "jojo.form.error.image.count".localized
        case .missingRecord: return "jojo.detail.removed".localized
        case .archived: return "jojo.form.error.archived".localized
        case .quota: return "jojo.form.error.quota".localized
        case .workflow: return "jojo.form.error.workflow".localized
        case .resume: return "jojo.form.error.resume".localized
        case .unreadableStore: return "jojo.backup.recovery.message".localized
        }
    }
}

struct LocalJobDraft: Equatable {
    var company = ""
    var position = ""
    var salary = ""
    var location = ""
    var description = ""
    var notes = ""
    var jobURL = ""
    var contactPerson = ""
    var contactEmail = ""
    var contactPhone = ""
    var template: WorkflowTemplate = .international
    var stage: ApplicationStage = .saved
    var customWorkflowID: UUID?
    var customStageID: UUID?
    var source: ApplicationSourceType = .manual
    var resumeID: UUID?
    var applicationDate: Date?
    var descriptionType: DescriptionType = .text
    var images: [LocalJDImage] = []

    init(job: Job? = nil) {
        guard let job else { return }
        company = job.companyName; position = job.position; salary = job.salary
        location = job.location ?? ""; description = job.description ?? ""; notes = job.notes ?? ""
        jobURL = job.jobUrl ?? ""; contactPerson = job.contactPerson ?? ""
        contactEmail = job.contactEmail ?? ""; contactPhone = job.contactPhone ?? ""
        template = job.workflowTemplateID; stage = job.detailedStage
        customWorkflowID = job.customWorkflowID; customStageID = job.customStageID
        source = job.sourceType ?? .manual; resumeID = job.resumeVersionID ?? job.selectedResumeId
        applicationDate = job.applicationDate; descriptionType = job.descriptionType
        images = (job.descriptionImagePaths ?? []).map(LocalJDImage.stored)
    }
    var requiredFieldsValid: Bool { !company.trimmed.isEmpty && !position.trimmed.isEmpty }
    static func webURL(_ raw: String) throws -> String? {
        let text = raw.trimmed
        guard !text.isEmpty else { return nil }
        let candidate = text.contains("://") ? text : "https://" + text
        guard let components = URLComponents(string: candidate),
              ["http", "https"].contains(components.scheme?.lowercased() ?? ""),
              let host = components.host, !host.isEmpty, !host.contains(where: { $0.isWhitespace }),
              components.user == nil, components.password == nil,
              let url = components.url else { throw LocalJobError.invalidURL }
        return url.absoluteString
    }
    var stages: [ApplicationStage] {
        var values: [ApplicationStage] = template == .chinaCampus
            ? [.saved, .applied, .assessment, .groupInterview, .firstRound, .secondRound, .finalRound, .offer, .rejected, .withdrawn]
            : [.saved, .applied, .assessment, .recruiterScreen, .interview, .finalRound, .offer, .rejected, .withdrawn]
        if !values.contains(stage) { values.append(stage) }
        return values
    }
    /// 异步邮件等改变了记录时，仅覆盖用户真正改过的字段，保留其余最新值。
    func mergingUnchangedFields(from current: Self, since baseline: Self) -> Self {
        var value = self
        for key in [\Self.company, \.position, \.salary, \.location, \.description, \.notes, \.jobURL, \.contactPerson, \.contactEmail, \.contactPhone] {
            if self[keyPath: key] == baseline[keyPath: key] { value[keyPath: key] = current[keyPath: key] }
        }
        if template == baseline.template && customWorkflowID == baseline.customWorkflowID && stage == baseline.stage && customStageID == baseline.customStageID {
            value.template = current.template; value.stage = current.stage
            value.customWorkflowID = current.customWorkflowID; value.customStageID = current.customStageID
        }
        if source == baseline.source { value.source = current.source }
        if resumeID == baseline.resumeID { value.resumeID = current.resumeID }
        if applicationDate == baseline.applicationDate { value.applicationDate = current.applicationDate }
        if descriptionType == baseline.descriptionType { value.descriptionType = current.descriptionType }
        if images == baseline.images { value.images = current.images }
        return value
    }
}

private extension String { var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) } }
