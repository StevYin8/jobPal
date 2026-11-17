import Foundation
import UIKit
import PDFKit

/// 校验、附件准备与数据提交分开；校验失败不会修改本地记录。
@MainActor
struct LocalBackupService {
    let manager: DataManager
    let profile: UserProfileManager
    let workflows: CustomWorkflowManager
    let documentsDirectory: URL
    private let writeAttachment: (Data, URL) throws -> Void
    private var defaults: UserDefaults { manager.localDefaults }
    private var imagesDirectory: URL { documentsDirectory.appendingPathComponent("JobDescriptionImages", isDirectory: true) }

    init(manager: DataManager, profile: UserProfileManager = .shared, workflows: CustomWorkflowManager = .shared, documentsDirectory: URL? = nil, writeAttachment: ((Data, URL) throws -> Void)? = nil) {
        self.manager = manager; self.profile = profile; self.workflows = workflows
        self.documentsDirectory = documentsDirectory ?? manager.localDocumentsDirectory
        self.writeAttachment = writeAttachment ?? { data, url in try data.write(to: url, options: .atomic) }
    }

    func exportData() throws -> Data {
        guard manager.localReadErrors.isEmpty else { throw LocalBackupError.unreadableLocalData }
        let savedIntention = try stored(JobIntention.self, key: "user_job_intention_v2")
        let savedWorkflows = try stored([CustomWorkflow].self, key: "jobpal.customWorkflows.v1") ?? workflows.workflows
        var jobs: [ExportableJob] = []
        for job in manager.jobs {
            var images: [String] = []
            for name in job.descriptionImagePaths ?? [] {
                guard isSafeFilename(name) else { throw LocalBackupError.invalidAttachment }
                let bytes: Data
                do { bytes = try Data(contentsOf: imagesDirectory.appendingPathComponent(name)) }
                catch { throw LocalBackupError.missingAttachment }
                guard UIImage(data: bytes) != nil else { throw LocalBackupError.invalidAttachment }
                images.append(bytes.base64EncodedString())
            }
            jobs.append(ExportableJob(job: job, descriptionImagesData: images.isEmpty ? nil : images))
        }
        var resumes: [ExportableResume] = []
        for resume in manager.resumes {
            var bytes: Data?
            if let url = resume.fileURL {
                do { bytes = try Data(contentsOf: url) }
                catch { throw LocalBackupError.missingAttachment }
                guard bytes?.isEmpty == false else { throw LocalBackupError.invalidAttachment }
            }
            resumes.append(ExportableResume(resume: resume, fileData: bytes?.base64EncodedString(), originalFileName: resume.fileURL?.lastPathComponent))
        }
        // 隐藏功能的旧历史也保留，但不读取邮箱密码、登录令牌或购买信息。
        var archive = CompleteExportData(jobs: jobs, interviews: manager.interviews, resumes: resumes,
            chatSessions: try stored([ChatSession].self, key: "ai_chat_sessions") ?? [],
            mbtiResults: try stored([MBTIResult].self, key: "mbti_test_results") ?? [],
            profile: LocalProfileBackup(name: profile.userName, headline: profile.userTitle, intention: savedIntention),
            workflows: savedWorkflows)
        try validate(archive)
        archive = normalized(archive)
        let jobIDs = Set(archive.jobs.map { $0.job.id })
        guard archive.interviews.allSatisfy({ jobIDs.contains($0.jobId) }) else { throw LocalBackupError.missingParent }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(archive)
    }

    func preview(_ data: Data, filename: String) throws -> LocalBackupPreview {
        let decoder = Self.decoder()
        decoder.userInfo[.localDocumentsDirectory] = documentsDirectory
        let archive: CompleteExportData
        do {
            if try JSONSerialization.jsonObject(with: data) is [Any] {
                let jobs = try decoder.decode([Job].self, from: data)
                var seen = Set<UUID>()
                let interviews = jobs.flatMap(\.interviews).filter { seen.insert($0.id).inserted }
                archive = CompleteExportData(jobs: jobs.map { ExportableJob(job: $0, descriptionImagesData: nil) }, interviews: interviews, resumes: [])
            } else { archive = try decoder.decode(CompleteExportData.self, from: data) }
        } catch { throw LocalBackupError.invalidFormat }
        try validate(archive)
        return LocalBackupPreview(archive: normalized(archive), filename: filename)
    }

    func restore(_ archive: CompleteExportData, mode: LocalRestoreMode, restoreProfile: Bool) throws -> LocalRestoreReport {
        try validate(archive)
        let archive = normalized(archive)
        guard manager.localReadErrors.isEmpty || mode == .replace else { throw LocalBackupError.unreadableLocalData }
        let retainedJobs = mode == .merge ? manager.jobs : []
        var retainedInterviews = mode == .merge ? manager.interviews : []
        var retainedIDs = Set(retainedInterviews.map(\.id))
        if mode == .merge {
            retainedInterviews += retainedJobs.flatMap(\.interviews).filter { retainedIDs.insert($0.id).inserted }
        }
        let retainedResumes = mode == .merge ? manager.resumes : []
        guard unique(retainedJobs.map(\.id)), unique(retainedInterviews.map(\.id)), unique(retainedResumes.map(\.id)) else { throw LocalBackupError.unreadableLocalData }
        let jobIDs = Set(retainedJobs.map(\.id)), interviewIDs = Set(retainedInterviews.map(\.id)), resumeIDs = Set(retainedResumes.map(\.id))
        let importedJobs = archive.jobs.filter { !jobIDs.contains($0.job.id) }
        let importedInterviews = archive.interviews.filter { !interviewIDs.contains($0.id) }
        let importedResumes = archive.resumes.filter { !resumeIDs.contains($0.resume.id) }
        let workflowValues = mode == .merge || archive.workflows == nil ? workflows.workflows : []
        let knownWorkflows = Set(workflowValues.map(\.id))
        let combinedWorkflows = workflowValues + (archive.workflows ?? []).filter { !knownWorkflows.contains($0.id) }
        let availableJobs = jobIDs.union(importedJobs.map { $0.job.id })
        let availableResumes = resumeIDs.union(importedResumes.map { $0.resume.id })
        let availableWorkflows = Set(combinedWorkflows.map(\.id))
        guard importedInterviews.allSatisfy({ availableJobs.contains($0.jobId) }) else { throw LocalBackupError.missingParent }
        for exported in importedJobs {
            for id in [exported.job.selectedResumeId, exported.job.resumeVersionID].compactMap({ $0 }) {
                guard availableResumes.contains(id) else { throw LocalBackupError.missingAttachment }
            }
            if let id = exported.job.customWorkflowID, !availableWorkflows.contains(id) { throw LocalBackupError.missingWorkflow }
        }
        let encoder = JSONEncoder()
        var extra: [String: Any] = ["jobpal.customWorkflows.v1": try encoder.encode(combinedWorkflows)]
        let chats: [ChatSession] = mode == .merge ? (try stored([ChatSession].self, key: "ai_chat_sessions") ?? []) : []
        let results: [MBTIResult] = mode == .merge ? (try stored([MBTIResult].self, key: "mbti_test_results") ?? []) : []
        let chatIDs = Set(chats.map(\.id)), resultIDs = Set(results.map(\.id))
        extra["ai_chat_sessions"] = try encoder.encode(chats + archive.chatSessions.filter { !chatIDs.contains($0.id) })
        extra["mbti_test_results"] = try encoder.encode(results + archive.mbtiResults.filter { !resultIDs.contains($0.id) })
        var removals: [String] = []
        if restoreProfile, let saved = archive.profile {
            extra["user_profile_name"] = saved.name
            extra["user_profile_title"] = saved.headline
            if let intention = saved.intention { extra["user_job_intention_v2"] = try encoder.encode(intention) }
            else { removals.append("user_job_intention_v2"); removals.append("user_job_intentions") }
        }
        // 所有附件先成功写入独立新路径，再提交记录；失败仅清理本次创建的文件。
        var createdFiles: [URL] = []
        var committed = false
        defer { if !committed { for url in createdFiles { try? FileManager.default.removeItem(at: url) } } }
        try FileManager.default.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
        var restoredJobs: [Job] = []
        for exported in importedJobs {
            var job = exported.job
            if let images = exported.descriptionImagesData {
                var paths: [String] = []
                for (index, text) in images.enumerated() {
                    guard let data = Data(base64Encoded: text) else { throw LocalBackupError.invalidAttachment }
                    let filename = "\(job.id)_\(index)_\(UUID()).jpg"
                    let url = imagesDirectory.appendingPathComponent(filename)
                    try writeAttachment(data, url)
                    createdFiles.append(url); paths.append(filename)
                }
                job.descriptionImagePaths = paths
            } else if !(job.descriptionImagePaths ?? []).isEmpty {
                // 旧职位数组没有携带文件：只有本机仍有这些附件时才可恢复。
                for name in job.descriptionImagePaths ?? [] {
                    guard isSafeFilename(name), FileManager.default.fileExists(atPath: imagesDirectory.appendingPathComponent(name).path) else { throw LocalBackupError.missingAttachment }
                }
            }
            if var action = job.nextAction { action.notificationIDs = []; job.nextAction = action }
            restoredJobs.append(job)
        }
        var restoredResumes: [Resume] = []
        for exported in importedResumes {
            var resume = exported.resume
            if let text = exported.fileData, let data = Data(base64Encoded: text), let name = exported.originalFileName {
                let url = documentsDirectory.appendingPathComponent("Backup-\(UUID())-\(name)")
                try writeAttachment(data, url)
                createdFiles.append(url); resume.fileURL = url
            } else if resume.fileURL != nil { throw LocalBackupError.missingAttachment }
            restoredResumes.append(resume)
        }
        let finalInterviews = retainedInterviews + importedInterviews
        var finalJobs = retainedJobs + restoredJobs
        // 以独立面试表为准合并副本，不调用 addInterview，避免阶段和时间线被修改。
        for index in finalJobs.indices { finalJobs[index].interviews = finalInterviews.filter { $0.jobId == finalJobs[index].id } }
        var finalResumes = retainedResumes + restoredResumes
        let preferredDefault = retainedResumes.first(where: \.isDefault)?.id ?? finalResumes.first(where: \.isDefault)?.id ?? finalResumes.first?.id
        for index in finalResumes.indices { finalResumes[index].isDefault = finalResumes[index].id == preferredDefault }
        try manager.commitLocalRestore(jobs: finalJobs, interviews: finalInterviews, resumes: finalResumes, extraValues: extra, removingKeys: removals)
        committed = true
        profile.reloadFromLocalStorage()
        workflows.reloadFromLocalStorage()
        return LocalRestoreReport(jobs: importedJobs.count, interviews: importedInterviews.count, resumes: importedResumes.count,
            skipped: archive.jobs.count + archive.interviews.count + archive.resumes.count - importedJobs.count - importedInterviews.count - importedResumes.count)
    }

    func rawRecoveryData() throws -> Data {
        var snapshots: [String: [String: Data]] = ["current": manager.rawLocalRecoveryData()]
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("jobpal.localRecovery.") {
            if let value = defaults.dictionary(forKey: key) as? [String: Data] { snapshots[key] = value }
        }
        return try JSONEncoder().encode(snapshots)
    }

    private func validate(_ archive: CompleteExportData) throws {
        guard ["2.0", "2.1", "2.2"].contains(archive.version) else { throw LocalBackupError.unsupportedVersion }
        guard unique(archive.jobs.map { $0.job.id }), unique(archive.interviews.map(\.id)), unique(archive.resumes.map { $0.resume.id }),
              unique(archive.chatSessions.map(\.id)), unique(archive.mbtiResults.map(\.id)), unique((archive.workflows ?? []).map(\.id)) else { throw LocalBackupError.duplicateIDs }
        var interviewParents = Dictionary(uniqueKeysWithValues: archive.interviews.map { ($0.id, $0.jobId) })
        for exported in archive.jobs {
            for interview in exported.job.interviews {
                if let parent = interviewParents[interview.id], parent != interview.jobId { throw LocalBackupError.duplicateIDs }
                interviewParents[interview.id] = interview.jobId
            }
            if let images = exported.descriptionImagesData {
                if let paths = exported.job.descriptionImagePaths, images.count != paths.count { throw LocalBackupError.missingAttachment }
                for text in images {
                    guard let data = Data(base64Encoded: text), UIImage(data: data) != nil else { throw LocalBackupError.invalidAttachment }
                }
            }
            guard exported.job.interviews.allSatisfy({ $0.jobId == exported.job.id }) else { throw LocalBackupError.missingParent }
        }
        for exported in archive.resumes {
            if let text = exported.fileData {
                guard let data = Data(base64Encoded: text), !data.isEmpty, let name = exported.originalFileName, isSafeFilename(name) else { throw LocalBackupError.invalidAttachment }
                if exported.resume.fileType.lowercased() == "pdf" || (name as NSString).pathExtension.lowercased() == "pdf" {
                    guard let pdf = PDFDocument(data: data), pdf.isLocked || pdf.pageCount > 0 else { throw LocalBackupError.invalidAttachment }
                }
            } else if exported.resume.fileURL != nil { throw LocalBackupError.missingAttachment }
        }
        for workflow in archive.workflows ?? [] {
            guard !workflow.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !workflow.stages.isEmpty,
                  unique(workflow.stages.map(\.id)), workflow.stages.allSatisfy({ !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else { throw LocalBackupError.invalidWorkflow }
        }
    }

    private func normalized(_ archive: CompleteExportData) -> CompleteExportData {
        var result = archive
        var seen = Set(result.interviews.map(\.id))
        result.interviews += result.jobs.flatMap { $0.job.interviews }.filter { seen.insert($0.id).inserted }
        return result
    }

    private func unique(_ values: [UUID]) -> Bool { Set(values).count == values.count }
    private func isSafeFilename(_ name: String) -> Bool {
        !name.isEmpty && name != "." && name != ".." && !name.contains("/") && !name.contains("\\")
    }
    private func stored<T: Decodable>(_ type: T.Type, key: String) throws -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        do { return try JSONDecoder().decode(type, from: data) }
        catch { throw LocalBackupError.unreadableLocalData }
    }
    private static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let value = try decoder.singleValueContainer()
            if let number = try? value.decode(Double.self) { return Date(timeIntervalSinceReferenceDate: number) }
            let text = try value.decode(String.self)
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = formatter.date(from: text) { return date }
            formatter.formatOptions = [.withInternetDateTime]
            if let date = formatter.date(from: text) { return date }
            throw DecodingError.dataCorruptedError(in: value, debugDescription: "Invalid backup date")
        }
        return decoder
    }
}
