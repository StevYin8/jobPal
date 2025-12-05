import Foundation
import CloudKit
import Combine
import UIKit

/// CloudKit 同步管理器
/// 支持实时同步 + 后台同步
class CloudKitSyncManager: ObservableObject {
    
    // MARK: - 单例
    static let shared = CloudKitSyncManager()
    
    // MARK: - Published 属性
    @Published var isSyncing = false
    @Published var lastSyncDate: Date?
    @Published var syncError: Error?
    @Published var iCloudAvailable = false
    @Published var syncStatus: SyncStatus = .idle
    
    // MARK: - CloudKit 配置
    /// CloudKit 容器标识符 - 需要在 Xcode 的 Signing & Capabilities 中配置
    private let containerIdentifier = "iCloud.com.jobpal.app"
    
    private lazy var container: CKContainer = {
        CKContainer(identifier: containerIdentifier)
    }()
    
    private var privateDatabase: CKDatabase {
        container.privateCloudDatabase
    }
    
    // MARK: - 记录类型
    private enum RecordType {
        static let job = "Job"
        static let interview = "Interview"
        static let resume = "Resume"
        static let chatSession = "ChatSession"
        static let mbtiResult = "MBTIResult"
        static let syncMetadata = "SyncMetadata"
    }
    
    // MARK: - Zone 配置
    private let customZoneName = "JobPalZone"
    private lazy var customZone: CKRecordZone = {
        CKRecordZone(zoneName: customZoneName)
    }()
    
    // MARK: - 订阅
    private var subscriptions: [CKSubscription] = []
    private var cancellables = Set<AnyCancellable>()
    
    // MARK: - 本地缓存
    private let lastSyncKey = "CloudKit_LastSyncDate"
    private let serverChangeTokenKey = "CloudKit_ServerChangeToken"
    private let zoneCreatedKey = "CloudKit_ZoneCreated"
    
    // MARK: - 同步状态
    enum SyncStatus: Equatable {
        case idle
        case syncing
        case success
        case error(String)
        
        var description: String {
            switch self {
            case .idle: return "等待同步"
            case .syncing: return "同步中..."
            case .success: return "同步成功"
            case .error(let msg): return "同步失败: \(msg)"
            }
        }
    }
    
    // MARK: - 初始化
    private init() {
        loadLastSyncDate()
        checkiCloudAvailability()
    }
    
    // MARK: - iCloud 可用性检查
    func checkiCloudAvailability() {
        container.accountStatus { [weak self] status, error in
            DispatchQueue.main.async {
                switch status {
                case .available:
                    self?.iCloudAvailable = true
                    print("☁️ iCloud 可用")
                case .noAccount:
                    self?.iCloudAvailable = false
                    print("☁️ 未登录 iCloud 账户")
                case .restricted:
                    self?.iCloudAvailable = false
                    print("☁️ iCloud 访问受限")
                case .couldNotDetermine:
                    self?.iCloudAvailable = false
                    print("☁️ 无法确定 iCloud 状态")
                case .temporarilyUnavailable:
                    self?.iCloudAvailable = false
                    print("☁️ iCloud 暂时不可用")
                @unknown default:
                    self?.iCloudAvailable = false
                }
                
                if let error = error {
                    print("☁️ iCloud 检查错误: \(error.localizedDescription)")
                }
            }
        }
    }
    
    // MARK: - 初始化设置（首次启用同步时调用）
    func setupSync() async throws {
        // 1. 检查 iCloud 可用性
        guard iCloudAvailable else {
            throw SyncError.iCloudNotAvailable
        }
        
        // 2. 创建自定义 Zone
        try await createCustomZoneIfNeeded()
        
        // 3. 订阅数据变更通知
        try await subscribeToChanges()
        
        print("☁️ CloudKit 同步设置完成")
    }
    
    // MARK: - 创建自定义 Zone
    private func createCustomZoneIfNeeded() async throws {
        let zoneCreated = UserDefaults.standard.bool(forKey: zoneCreatedKey)
        guard !zoneCreated else { return }
        
        do {
            _ = try await privateDatabase.save(customZone)
            UserDefaults.standard.set(true, forKey: zoneCreatedKey)
            print("☁️ 自定义 Zone 创建成功")
        } catch let error as CKError {
            // 如果 Zone 已存在，忽略错误
            if error.code == .serverRecordChanged || error.code == .zoneNotFound {
                UserDefaults.standard.set(true, forKey: zoneCreatedKey)
            } else {
                throw error
            }
        }
    }
    
    // MARK: - 订阅数据变更（实时同步核心）
    private func subscribeToChanges() async throws {
        let subscription = CKDatabaseSubscription(subscriptionID: "all-changes")
        
        let notificationInfo = CKSubscription.NotificationInfo()
        notificationInfo.shouldSendContentAvailable = true // 静默推送，触发后台刷新
        subscription.notificationInfo = notificationInfo
        
        do {
            _ = try await privateDatabase.save(subscription)
            print("☁️ 数据变更订阅成功")
        } catch let error as CKError {
            // 如果订阅已存在，忽略
            if error.code != .serverRejectedRequest {
                throw error
            }
        }
    }
    
    // MARK: - 完整同步（上传 + 下载）
    @MainActor
    func performFullSync(
        jobs: [Job],
        interviews: [Interview],
        resumes: [Resume],
        chatSessions: [ChatSession] = [],
        mbtiResults: [MBTIResult] = [],
        completion: @escaping (Result<SyncResult, Error>) -> Void
    ) {
        guard iCloudAvailable else {
            completion(.failure(SyncError.iCloudNotAvailable))
            return
        }
        
        guard !isSyncing else {
            completion(.failure(SyncError.syncInProgress))
            return
        }
        
        isSyncing = true
        syncStatus = .syncing
        syncError = nil
        
        Task {
            do {
                // 1. 上传本地数据到 CloudKit
                let uploadedCount = try await uploadData(jobs: jobs, interviews: interviews, resumes: resumes, chatSessions: chatSessions, mbtiResults: mbtiResults)
                
                // 2. 从 CloudKit 下载数据
                let downloadResult = try await downloadData()
                
                // 3. 更新同步时间
                let now = Date()
                self.lastSyncDate = now
                self.saveLastSyncDate(now)
                
                self.isSyncing = false
                self.syncStatus = .success
                
                let result = SyncResult(
                    uploadedJobsCount: uploadedCount.jobs,
                    uploadedInterviewsCount: uploadedCount.interviews,
                    uploadedResumesCount: uploadedCount.resumes,
                    uploadedChatSessionsCount: uploadedCount.chatSessions,
                    uploadedMBTIResultsCount: uploadedCount.mbtiResults,
                    downloadedJobs: downloadResult.jobs,
                    downloadedInterviews: downloadResult.interviews,
                    downloadedResumes: downloadResult.resumes,
                    downloadedChatSessions: downloadResult.chatSessions,
                    downloadedMBTIResults: downloadResult.mbtiResults
                )
                
                print("☁️ 同步完成: 上传 \(uploadedCount.jobs) 职位, \(uploadedCount.chatSessions) 聊天记录")
                completion(.success(result))
                
            } catch {
                self.isSyncing = false
                self.syncError = error
                self.syncStatus = .error(error.localizedDescription)
                print("☁️ 同步失败: \(error.localizedDescription)")
                completion(.failure(error))
            }
        }
    }
    
    // MARK: - 上传数据
    private func uploadData(
        jobs: [Job],
        interviews: [Interview],
        resumes: [Resume],
        chatSessions: [ChatSession] = [],
        mbtiResults: [MBTIResult] = []
    ) async throws -> (jobs: Int, interviews: Int, resumes: Int, chatSessions: Int, mbtiResults: Int) {
        
        var jobRecords: [CKRecord] = []
        var interviewRecords: [CKRecord] = []
        var resumeRecords: [CKRecord] = []
        var chatSessionRecords: [CKRecord] = []
        var mbtiResultRecords: [CKRecord] = []
        
        // 转换 Job 为 CKRecord
        for job in jobs {
            let record = try jobToCKRecord(job)
            jobRecords.append(record)
        }
        
        // 转换 Interview 为 CKRecord
        for interview in interviews {
            let record = try interviewToCKRecord(interview)
            interviewRecords.append(record)
        }
        
        // 转换 Resume 为 CKRecord
        for resume in resumes {
            let record = try resumeToCKRecord(resume)
            resumeRecords.append(record)
        }
        
        // 转换 ChatSession 为 CKRecord
        for session in chatSessions {
            let record = try chatSessionToCKRecord(session)
            chatSessionRecords.append(record)
        }
        
        // 转换 MBTIResult 为 CKRecord
        for result in mbtiResults {
            let record = try mbtiResultToCKRecord(result)
            mbtiResultRecords.append(record)
        }
        
        // 批量保存
        let allRecords = jobRecords + interviewRecords + resumeRecords + chatSessionRecords + mbtiResultRecords
        
        if !allRecords.isEmpty {
            let operation = CKModifyRecordsOperation(recordsToSave: allRecords, recordIDsToDelete: nil)
            operation.savePolicy = .changedKeys
            operation.qualityOfService = .userInitiated
            
            return try await withCheckedThrowingContinuation { continuation in
                operation.modifyRecordsResultBlock = { result in
                    switch result {
                    case .success:
                        continuation.resume(returning: (jobRecords.count, interviewRecords.count, resumeRecords.count, chatSessionRecords.count, mbtiResultRecords.count))
                    case .failure(let error):
                        continuation.resume(throwing: error)
                    }
                }
                self.privateDatabase.add(operation)
            }
        }
        
        return (0, 0, 0, 0, 0)
    }
    
    // MARK: - 下载数据
    private func downloadData() async throws -> (jobs: [Job], interviews: [Interview], resumes: [Resume], chatSessions: [ChatSession], mbtiResults: [MBTIResult]) {
        var downloadedJobs: [Job] = []
        var downloadedInterviews: [Interview] = []
        var downloadedResumes: [Resume] = []
        var downloadedChatSessions: [ChatSession] = []
        var downloadedMBTIResults: [MBTIResult] = []
        
        // 查询 Jobs（首次同步时 record type 可能不存在，捕获错误）
        do {
            let jobQuery = CKQuery(recordType: RecordType.job, predicate: NSPredicate(value: true))
            let jobResults = try await privateDatabase.records(matching: jobQuery)
            for (_, result) in jobResults.matchResults {
                if let record = try? result.get(), let job = ckRecordToJob(record) {
                    downloadedJobs.append(job)
                }
            }
        } catch {
            print("☁️ 查询 Job 失败（可能是首次同步）: \(error.localizedDescription)")
        }
        
        // 查询 Interviews
        do {
            let interviewQuery = CKQuery(recordType: RecordType.interview, predicate: NSPredicate(value: true))
            let interviewResults = try await privateDatabase.records(matching: interviewQuery)
            for (_, result) in interviewResults.matchResults {
                if let record = try? result.get(), let interview = ckRecordToInterview(record) {
                    downloadedInterviews.append(interview)
                }
            }
        } catch {
            print("☁️ 查询 Interview 失败（可能是首次同步）: \(error.localizedDescription)")
        }
        
        // 查询 Resumes
        do {
            let resumeQuery = CKQuery(recordType: RecordType.resume, predicate: NSPredicate(value: true))
            let resumeResults = try await privateDatabase.records(matching: resumeQuery)
            for (_, result) in resumeResults.matchResults {
                if let record = try? result.get(), let resume = ckRecordToResume(record) {
                    downloadedResumes.append(resume)
                }
            }
        } catch {
            print("☁️ 查询 Resume 失败（可能是首次同步）: \(error.localizedDescription)")
        }
        
        // 查询 ChatSessions
        do {
            let chatQuery = CKQuery(recordType: RecordType.chatSession, predicate: NSPredicate(value: true))
            let chatResults = try await privateDatabase.records(matching: chatQuery)
            for (_, result) in chatResults.matchResults {
                if let record = try? result.get(), let session = ckRecordToChatSession(record) {
                    downloadedChatSessions.append(session)
                }
            }
        } catch {
            print("☁️ 查询 ChatSession 失败（可能是首次同步）: \(error.localizedDescription)")
        }
        
        // 查询 MBTIResults
        do {
            let mbtiQuery = CKQuery(recordType: RecordType.mbtiResult, predicate: NSPredicate(value: true))
            let mbtiResults = try await privateDatabase.records(matching: mbtiQuery)
            for (_, result) in mbtiResults.matchResults {
                if let record = try? result.get(), let mbtiResult = ckRecordToMBTIResult(record) {
                    downloadedMBTIResults.append(mbtiResult)
                }
            }
        } catch {
            print("☁️ 查询 MBTIResult 失败（可能是首次同步）: \(error.localizedDescription)")
        }
        
        return (downloadedJobs, downloadedInterviews, downloadedResumes, downloadedChatSessions, downloadedMBTIResults)
    }
    
    // MARK: - 增量同步（监听变更后调用）
    func fetchChanges(completion: @escaping (Result<SyncResult, Error>) -> Void) {
        let changeToken = loadServerChangeToken()
        
        let options = CKFetchRecordZoneChangesOperation.ZoneConfiguration()
        options.previousServerChangeToken = changeToken
        
        let operation = CKFetchRecordZoneChangesOperation(
            recordZoneIDs: [customZone.zoneID],
            configurationsByRecordZoneID: [customZone.zoneID: options]
        )
        
        var changedJobs: [Job] = []
        var changedInterviews: [Interview] = []
        var changedResumes: [Resume] = []
        var deletedRecordIDs: [CKRecord.ID] = []
        
        operation.recordWasChangedBlock = { recordID, result in
            switch result {
            case .success(let record):
                switch record.recordType {
                case RecordType.job:
                    if let job = self.ckRecordToJob(record) {
                        changedJobs.append(job)
                    }
                case RecordType.interview:
                    if let interview = self.ckRecordToInterview(record) {
                        changedInterviews.append(interview)
                    }
                case RecordType.resume:
                    if let resume = self.ckRecordToResume(record) {
                        changedResumes.append(resume)
                    }
                default:
                    break
                }
            case .failure(let error):
                print("☁️ 记录变更获取失败: \(error)")
            }
        }
        
        operation.recordWithIDWasDeletedBlock = { recordID, recordType in
            deletedRecordIDs.append(recordID)
        }
        
        operation.recordZoneChangeTokensUpdatedBlock = { zoneID, token, _ in
            if let token = token {
                self.saveServerChangeToken(token)
            }
        }
        
        operation.recordZoneFetchResultBlock = { zoneID, result in
            switch result {
            case .success(let (token, _, _)):
                self.saveServerChangeToken(token)
            case .failure(let error):
                print("☁️ Zone 获取失败: \(error)")
            }
        }
        
        operation.fetchRecordZoneChangesResultBlock = { result in
            DispatchQueue.main.async {
                switch result {
                case .success:
                    let syncResult = SyncResult(
                        uploadedJobsCount: 0,
                        uploadedInterviewsCount: 0,
                        uploadedResumesCount: 0,
                        downloadedJobs: changedJobs,
                        downloadedInterviews: changedInterviews,
                        downloadedResumes: changedResumes,
                        deletedRecordIDs: deletedRecordIDs.map { $0.recordName }
                    )
                    completion(.success(syncResult))
                case .failure(let error):
                    completion(.failure(error))
                }
            }
        }
        
        privateDatabase.add(operation)
    }
    
    // MARK: - 单条数据实时同步
    func syncJob(_ job: Job) async throws {
        guard iCloudAvailable else { return }
        let record = try jobToCKRecord(job)
        _ = try await privateDatabase.save(record)
        print("☁️ 职位同步成功: \(job.companyName)")
    }
    
    func syncInterview(_ interview: Interview) async throws {
        guard iCloudAvailable else { return }
        let record = try interviewToCKRecord(interview)
        _ = try await privateDatabase.save(record)
        print("☁️ 面试同步成功: \(interview.companyName)")
    }
    
    func syncResume(_ resume: Resume) async throws {
        guard iCloudAvailable else { return }
        let record = try resumeToCKRecord(resume)
        _ = try await privateDatabase.save(record)
        print("☁️ 简历同步成功: \(resume.name)")
    }
    
    // MARK: - 删除同步
    func deleteJob(_ job: Job) async throws {
        guard iCloudAvailable else { return }
        let recordID = CKRecord.ID(recordName: job.id.uuidString, zoneID: customZone.zoneID)
        try await privateDatabase.deleteRecord(withID: recordID)
        print("☁️ 职位删除同步成功: \(job.companyName)")
    }
    
    func deleteInterview(_ interview: Interview) async throws {
        guard iCloudAvailable else { return }
        let recordID = CKRecord.ID(recordName: interview.id.uuidString, zoneID: customZone.zoneID)
        try await privateDatabase.deleteRecord(withID: recordID)
        print("☁️ 面试删除同步成功")
    }
    
    func deleteResume(_ resume: Resume) async throws {
        guard iCloudAvailable else { return }
        let recordID = CKRecord.ID(recordName: resume.id.uuidString, zoneID: customZone.zoneID)
        try await privateDatabase.deleteRecord(withID: recordID)
        print("☁️ 简历删除同步成功: \(resume.name)")
    }
    
    // MARK: - 数据转换：Model -> CKRecord
    
    private func jobToCKRecord(_ job: Job) throws -> CKRecord {
        let recordID = CKRecord.ID(recordName: job.id.uuidString, zoneID: customZone.zoneID)
        let record = CKRecord(recordType: RecordType.job, recordID: recordID)
        
        record["companyName"] = job.companyName
        record["position"] = job.position
        record["status"] = job.status.rawValue
        record["salary"] = job.salary
        record["location"] = job.location
        record["description"] = job.description
        record["notes"] = job.notes
        record["contactPerson"] = job.contactPerson
        record["contactEmail"] = job.contactEmail
        record["contactPhone"] = job.contactPhone
        record["isFavorite"] = job.isFavorite ? 1 : 0
        record["isPinned"] = job.isPinned ? 1 : 0
        record["isArchived"] = job.isArchived ? 1 : 0
        record["jobUrl"] = job.jobUrl
        record["descriptionType"] = job.descriptionType.rawValue
        record["applicationDate"] = job.applicationDate
        record["statusUpdatedAt"] = job.statusUpdatedAt
        record["createdAt"] = job.createdAt
        
        // 面试关系以 JSON 存储
        if let interviewsData = try? JSONEncoder().encode(job.interviews) {
            record["interviewsJSON"] = String(data: interviewsData, encoding: .utf8)
        }
        
        // 图片路径
        if let imagePaths = job.descriptionImagePaths {
            record["descriptionImagePaths"] = imagePaths as NSArray
        }
        
        if let resumeId = job.selectedResumeId {
            record["selectedResumeId"] = resumeId.uuidString
        }
        
        return record
    }
    
    private func interviewToCKRecord(_ interview: Interview) throws -> CKRecord {
        let recordID = CKRecord.ID(recordName: interview.id.uuidString, zoneID: customZone.zoneID)
        let record = CKRecord(recordType: RecordType.interview, recordID: recordID)
        
        record["jobId"] = interview.jobId.uuidString
        record["type"] = interview.type.rawValue
        record["jobTitle"] = interview.jobTitle
        record["companyName"] = interview.companyName
        record["customTypeName"] = interview.customTypeName
        record["date"] = interview.date
        record["startTime"] = interview.startTime
        record["endTime"] = interview.endTime
        record["location"] = interview.location
        record["notes"] = interview.notes
        record["status"] = interview.status.rawValue
        record["result"] = interview.result.rawValue
        record["feedback"] = interview.feedback
        record["isAddedToCalendar"] = interview.isAddedToCalendar ? 1 : 0
        
        return record
    }
    
    private func resumeToCKRecord(_ resume: Resume) throws -> CKRecord {
        let recordID = CKRecord.ID(recordName: resume.id.uuidString, zoneID: customZone.zoneID)
        let record = CKRecord(recordType: RecordType.resume, recordID: recordID)
        
        record["name"] = resume.name
        record["lastUpdated"] = resume.lastUpdated
        record["fileType"] = resume.fileType
        record["fileSize"] = resume.fileSize
        record["isDefault"] = resume.isDefault ? 1 : 0
        
        // 如果有文件，上传为 CKAsset
        if let fileURL = resume.fileURL, FileManager.default.fileExists(atPath: fileURL.path) {
            record["file"] = CKAsset(fileURL: fileURL)
        }
        
        return record
    }
    
    private func chatSessionToCKRecord(_ session: ChatSession) throws -> CKRecord {
        let recordID = CKRecord.ID(recordName: session.id.uuidString, zoneID: customZone.zoneID)
        let record = CKRecord(recordType: RecordType.chatSession, recordID: recordID)
        
        record["title"] = session.title
        record["createdAt"] = session.createdAt
        record["updatedAt"] = session.updatedAt
        record["personaType"] = session.personaType.rawValue
        
        // 将消息数组序列化为 JSON
        if let messagesData = try? JSONEncoder().encode(session.messages),
           let messagesJSON = String(data: messagesData, encoding: .utf8) {
            record["messagesJSON"] = messagesJSON
        }
        
        return record
    }
    
    private func mbtiResultToCKRecord(_ result: MBTIResult) throws -> CKRecord {
        let recordID = CKRecord.ID(recordName: result.id.uuidString, zoneID: customZone.zoneID)
        let record = CKRecord(recordType: RecordType.mbtiResult, recordID: recordID)
        
        record["type"] = result.type
        record["eScore"] = result.eScore
        record["iScore"] = result.iScore
        record["sScore"] = result.sScore
        record["nScore"] = result.nScore
        record["tScore"] = result.tScore
        record["fScore"] = result.fScore
        record["jScore"] = result.jScore
        record["pScore"] = result.pScore
        record["testDate"] = result.testDate
        
        return record
    }
    
    // MARK: - 数据转换：CKRecord -> Model
    
    private func ckRecordToJob(_ record: CKRecord) -> Job? {
        guard let idString = record.recordID.recordName as String?,
              let id = UUID(uuidString: idString),
              let companyName = record["companyName"] as? String,
              let position = record["position"] as? String,
              let statusRaw = record["status"] as? String,
              let status = JobStatus(rawValue: statusRaw) else {
            return nil
        }
        
        let salary = record["salary"] as? String ?? ""
        let location = record["location"] as? String
        let description = record["description"] as? String
        let notes = record["notes"] as? String
        let contactPerson = record["contactPerson"] as? String
        let contactEmail = record["contactEmail"] as? String
        let contactPhone = record["contactPhone"] as? String
        let isFavorite = (record["isFavorite"] as? Int ?? 0) == 1
        let isPinned = (record["isPinned"] as? Int ?? 0) == 1
        let isArchived = (record["isArchived"] as? Int ?? 0) == 1
        let jobUrl = record["jobUrl"] as? String
        let descriptionTypeRaw = record["descriptionType"] as? String ?? "text"
        let descriptionType = DescriptionType(rawValue: descriptionTypeRaw) ?? .text
        let applicationDate = record["applicationDate"] as? Date
        let statusUpdatedAt = record["statusUpdatedAt"] as? Date
        let createdAt = record["createdAt"] as? Date ?? Date()
        let descriptionImagePaths = record["descriptionImagePaths"] as? [String]
        
        var selectedResumeId: UUID? = nil
        if let resumeIdString = record["selectedResumeId"] as? String {
            selectedResumeId = UUID(uuidString: resumeIdString)
        }
        
        // 解析面试 JSON
        var interviews: [Interview] = []
        if let interviewsJSON = record["interviewsJSON"] as? String,
           let data = interviewsJSON.data(using: .utf8) {
            interviews = (try? JSONDecoder().decode([Interview].self, from: data)) ?? []
        }
        
        return Job(
            id: id,
            companyName: companyName,
            position: position,
            status: status,
            interviews: interviews,
            applicationDate: applicationDate,
            salary: salary,
            location: location,
            description: description,
            notes: notes,
            contactPerson: contactPerson,
            contactEmail: contactEmail,
            contactPhone: contactPhone,
            isFavorite: isFavorite,
            isPinned: isPinned,
            selectedResumeId: selectedResumeId,
            isArchived: isArchived,
            jobUrl: jobUrl,
            descriptionType: descriptionType,
            descriptionImagePaths: descriptionImagePaths,
            statusUpdatedAt: statusUpdatedAt,
            createdAt: createdAt
        )
    }
    
    private func ckRecordToInterview(_ record: CKRecord) -> Interview? {
        guard let idString = record.recordID.recordName as String?,
              let id = UUID(uuidString: idString),
              let jobIdString = record["jobId"] as? String,
              let jobId = UUID(uuidString: jobIdString),
              let typeRaw = record["type"] as? String,
              let type = InterviewType(rawValue: typeRaw),
              let date = record["date"] as? Date else {
            return nil
        }
        
        let jobTitle = record["jobTitle"] as? String ?? ""
        let companyName = record["companyName"] as? String ?? ""
        let customTypeName = record["customTypeName"] as? String ?? ""
        let startTime = record["startTime"] as? String ?? ""
        let endTime = record["endTime"] as? String ?? ""
        let location = record["location"] as? String ?? ""
        let notes = record["notes"] as? String ?? ""
        let statusRaw = record["status"] as? String ?? "scheduled"
        let status = InterviewStatus(rawValue: statusRaw) ?? .scheduled
        let resultRaw = record["result"] as? String ?? "none"
        let result = InterviewResult(rawValue: resultRaw) ?? .none
        let feedback = record["feedback"] as? String
        let isAddedToCalendar = (record["isAddedToCalendar"] as? Int ?? 0) == 1
        
        return Interview(
            id: id,
            jobId: jobId,
            companyName: companyName,
            jobTitle: jobTitle,
            date: date,
            startTime: startTime,
            endTime: endTime,
            location: location,
            type: type,
            status: status,
            customTypeName: customTypeName,
            notes: notes,
            result: result,
            feedback: feedback,
            isAddedToCalendar: isAddedToCalendar
        )
    }
    
    private func ckRecordToResume(_ record: CKRecord) -> Resume? {
        guard let idString = record.recordID.recordName as String?,
              let id = UUID(uuidString: idString),
              let name = record["name"] as? String,
              let lastUpdated = record["lastUpdated"] as? Date else {
            return nil
        }
        
        let fileType = record["fileType"] as? String ?? "PDF"
        let fileSize = record["fileSize"] as? String ?? "0 KB"
        let isDefault = (record["isDefault"] as? Int ?? 0) == 1
        
        // 下载文件资产
        var fileURL: URL? = nil
        if let asset = record["file"] as? CKAsset, let assetURL = asset.fileURL {
            // 复制到 Documents 目录
            if let documentsDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                let destinationURL = documentsDir.appendingPathComponent("\(id.uuidString).\(fileType.lowercased())")
                try? FileManager.default.copyItem(at: assetURL, to: destinationURL)
                fileURL = destinationURL
            }
        }
        
        return Resume(
            id: id,
            name: name,
            lastUpdated: lastUpdated,
            fileType: fileType,
            fileSize: fileSize,
            fileURL: fileURL,
            isDefault: isDefault
        )
    }
    
    private func ckRecordToChatSession(_ record: CKRecord) -> ChatSession? {
        guard let idString = record.recordID.recordName as String?,
              let id = UUID(uuidString: idString) else {
            return nil
        }
        
        let title = record["title"] as? String ?? ""
        let createdAt = record["createdAt"] as? Date ?? Date()
        let updatedAt = record["updatedAt"] as? Date ?? Date()
        let personaTypeRaw = record["personaType"] as? String ?? "eunuch_mode"
        let personaType = AIPersonaType(rawValue: personaTypeRaw) ?? .eunuchMode
        
        // 解析消息 JSON
        var messages: [SavedChatMessage] = []
        if let messagesJSON = record["messagesJSON"] as? String,
           let data = messagesJSON.data(using: .utf8) {
            messages = (try? JSONDecoder().decode([SavedChatMessage].self, from: data)) ?? []
        }
        
        return ChatSession(
            id: id,
            title: title,
            messages: messages,
            createdAt: createdAt,
            updatedAt: updatedAt,
            personaType: personaType
        )
    }
    
    private func ckRecordToMBTIResult(_ record: CKRecord) -> MBTIResult? {
        guard let idString = record.recordID.recordName as String?,
              let id = UUID(uuidString: idString),
              let type = record["type"] as? String,
              let testDate = record["testDate"] as? Date else {
            return nil
        }
        
        let eScore = record["eScore"] as? Int ?? 0
        let iScore = record["iScore"] as? Int ?? 0
        let sScore = record["sScore"] as? Int ?? 0
        let nScore = record["nScore"] as? Int ?? 0
        let tScore = record["tScore"] as? Int ?? 0
        let fScore = record["fScore"] as? Int ?? 0
        let jScore = record["jScore"] as? Int ?? 0
        let pScore = record["pScore"] as? Int ?? 0
        
        return MBTIResult(
            id: id,
            type: type,
            eScore: eScore,
            iScore: iScore,
            sScore: sScore,
            nScore: nScore,
            tScore: tScore,
            fScore: fScore,
            jScore: jScore,
            pScore: pScore,
            testDate: testDate
        )
    }
    
    // MARK: - 本地存储辅助
    
    private func loadLastSyncDate() {
        if let timestamp = UserDefaults.standard.object(forKey: lastSyncKey) as? Date {
            lastSyncDate = timestamp
        }
    }
    
    private func saveLastSyncDate(_ date: Date) {
        UserDefaults.standard.set(date, forKey: lastSyncKey)
    }
    
    private func loadServerChangeToken() -> CKServerChangeToken? {
        guard let data = UserDefaults.standard.data(forKey: serverChangeTokenKey) else { return nil }
        return try? NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: data)
    }
    
    private func saveServerChangeToken(_ token: CKServerChangeToken) {
        if let data = try? NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: true) {
            UserDefaults.standard.set(data, forKey: serverChangeTokenKey)
        }
    }
    
    // MARK: - 错误类型
    enum SyncError: LocalizedError {
        case iCloudNotAvailable
        case syncInProgress
        case encodingError
        case decodingError
        
        var errorDescription: String? {
            switch self {
            case .iCloudNotAvailable:
                return "iCloud 不可用，请检查是否已登录 iCloud 账户"
            case .syncInProgress:
                return "同步正在进行中"
            case .encodingError:
                return "数据编码失败"
            case .decodingError:
                return "数据解码失败"
            }
        }
    }
    
    // MARK: - 同步结果
    struct SyncResult {
        let uploadedJobsCount: Int
        let uploadedInterviewsCount: Int
        let uploadedResumesCount: Int
        var uploadedChatSessionsCount: Int = 0
        var uploadedMBTIResultsCount: Int = 0
        let downloadedJobs: [Job]
        let downloadedInterviews: [Interview]
        let downloadedResumes: [Resume]
        var downloadedChatSessions: [ChatSession] = []
        var downloadedMBTIResults: [MBTIResult] = []
        var deletedRecordIDs: [String] = []
    }
}

// MARK: - 后台同步扩展
extension CloudKitSyncManager {
    
    /// 处理远程通知（实时同步触发）
    func handleRemoteNotification(userInfo: [AnyHashable: Any], completion: @escaping (UIBackgroundFetchResult) -> Void) {
        guard let notification = CKNotification(fromRemoteNotificationDictionary: userInfo) else {
            completion(.noData)
            return
        }
        
        if notification.notificationType == .database {
            // 有数据变更，获取增量更新
            fetchChanges { result in
                switch result {
                case .success(let syncResult):
                    let hasChanges = !syncResult.downloadedJobs.isEmpty ||
                                    !syncResult.downloadedInterviews.isEmpty ||
                                    !syncResult.downloadedResumes.isEmpty
                    completion(hasChanges ? .newData : .noData)
                case .failure:
                    completion(.failed)
                }
            }
        } else {
            completion(.noData)
        }
    }
    
    /// 后台刷新任务
    func performBackgroundSync(completion: @escaping (Bool) -> Void) {
        fetchChanges { result in
            switch result {
            case .success:
                completion(true)
            case .failure:
                completion(false)
            }
        }
    }
}
