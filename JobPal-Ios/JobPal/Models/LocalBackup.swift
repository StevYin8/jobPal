import Foundation

/// 2.2 增加本地资料与自定义流程；保留 2.0/2.1 和早期职位数组的读取能力。
struct CompleteExportData: Codable {
    var version: String = "2.2"
    var exportDate: Date = Date()
    var jobs: [ExportableJob]
    var interviews: [Interview]
    var resumes: [ExportableResume]
    var chatSessions: [ChatSession]
    var mbtiResults: [MBTIResult]
    var profile: LocalProfileBackup?
    var workflows: [CustomWorkflow]?

    init(jobs: [ExportableJob], interviews: [Interview], resumes: [ExportableResume], chatSessions: [ChatSession] = [], mbtiResults: [MBTIResult] = [], profile: LocalProfileBackup? = nil, workflows: [CustomWorkflow]? = nil) {
        self.jobs = jobs; self.interviews = interviews; self.resumes = resumes
        self.chatSessions = chatSessions; self.mbtiResults = mbtiResults
        self.profile = profile; self.workflows = workflows
    }

    private enum CodingKeys: String, CodingKey {
        case version, exportDate, jobs, interviews, resumes, chatSessions, mbtiResults, profile, workflows
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decode(String.self, forKey: .version)
        exportDate = try c.decode(Date.self, forKey: .exportDate)
        jobs = try c.decode([ExportableJob].self, forKey: .jobs)
        interviews = try c.decodeIfPresent([Interview].self, forKey: .interviews) ?? []
        resumes = try c.decodeIfPresent([ExportableResume].self, forKey: .resumes) ?? []
        chatSessions = try c.decodeIfPresent([ChatSession].self, forKey: .chatSessions) ?? []
        mbtiResults = try c.decodeIfPresent([MBTIResult].self, forKey: .mbtiResults) ?? []
        profile = try c.decodeIfPresent(LocalProfileBackup.self, forKey: .profile)
        workflows = try c.decodeIfPresent([CustomWorkflow].self, forKey: .workflows)
    }
}

struct ExportableJob: Codable {
    var job: Job
    var descriptionImagesData: [String]?
}

struct ExportableResume: Codable {
    var resume: Resume
    var fileData: String?
    var originalFileName: String?
}

struct LocalProfileBackup: Codable {
    var name: String
    var headline: String
    var intention: JobIntention?
}

enum LocalRestoreMode: String, CaseIterable {
    case merge, replace
    var title: String { (self == .merge ? "jojo.backup.merge" : "jojo.backup.replace").localized }
}

struct LocalBackupPreview: Identifiable {
    let id = UUID()
    let archive: CompleteExportData
    let filename: String
    var attachmentCount: Int {
        archive.jobs.reduce(0) { $0 + ($1.descriptionImagesData?.count ?? 0) } + archive.resumes.filter { $0.fileData != nil }.count
    }
}

struct LocalRestoreReport {
    let jobs: Int
    let interviews: Int
    let resumes: Int
    let skipped: Int
}

enum LocalBackupError: LocalizedError {
    case invalidFormat, unsupportedVersion, duplicateIDs, missingParent, invalidAttachment, missingAttachment, missingWorkflow, unreadableLocalData, invalidWorkflow

    var errorDescription: String? {
        let key: String
        switch self {
        case .invalidFormat: key = "format"
        case .unsupportedVersion: key = "version"
        case .duplicateIDs: key = "duplicates"
        case .missingParent: key = "parent"
        case .invalidAttachment: key = "attachment.invalid"
        case .missingAttachment: key = "attachment.missing"
        case .missingWorkflow: key = "workflow.missing"
        case .unreadableLocalData: key = "local.unreadable"
        case .invalidWorkflow: key = "workflow.invalid"
        }
        return ("jojo.backup.error." + key).localized
    }
}
