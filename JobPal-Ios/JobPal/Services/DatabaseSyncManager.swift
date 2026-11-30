//
//  DatabaseSyncManager.swift
//  JobPal
//
//  Manages synchronization of user data with the backend database.
//  Free users sync within the shared backend membership policy limits.
//

import Foundation
import Combine

/// 数据库同步管理器
/// 支持求职数据、面试数据、AI聊天记录同步到服务端数据库
class DatabaseSyncManager: ObservableObject {
    
    // MARK: - Singleton
    static let shared = DatabaseSyncManager()
    
    // MARK: - Published Properties
    @Published var isSyncing = false
    @Published var lastSyncDate: Date?
    @Published var syncError: Error?
    @Published var syncStatus: SyncStatus = .idle
    
    // MARK: - API Configuration
    private let apiBase = "http://120.55.96.42:8000/api"
    
    // MARK: - Storage Keys
    private let lastSyncKey = "DatabaseSync_LastSyncDate"
    private let syncEnabledKey = "DatabaseSync_Enabled"
    
    // MARK: - Sync Status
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
    
    // MARK: - Sync Result
    struct SyncResult {
        let uploadedJobsCount: Int
        let uploadedInterviewsCount: Int
        let uploadedChatSessionsCount: Int
        let uploadedResumesCount: Int
        let uploadedMBTIResultsCount: Int
        let downloadedJobs: [Job]
        let downloadedInterviews: [Interview]
        let downloadedChatSessions: [ChatSession]
        let downloadedResumes: [Resume]
        let downloadedMBTIResults: [MBTIResult]
    }
    
    // MARK: - Error Types
    enum SyncError: LocalizedError {
        case notLoggedIn
        case notProUser
        case syncDisabled
        case networkError
        case serverError(String)
        case syncInProgress
        case encodingError
        case decodingError
        
        var errorDescription: String? {
            switch self {
            case .notLoggedIn:
                return "请先登录"
            case .notProUser:
                return "已达到免费版同步额度，请归档部分数据或升级 Pro"
            case .syncDisabled:
                return "数据库同步未开启"
            case .networkError:
                return "网络连接失败"
            case .serverError(let message):
                return message
            case .syncInProgress:
                return "同步正在进行中"
            case .encodingError:
                return "数据编码失败"
            case .decodingError:
                return "数据解码失败"
            }
        }
    }
    
    // MARK: - Initialization
    private init() {
        loadLastSyncDate()
    }
    
    // MARK: - Load Last Sync Date
    private func loadLastSyncDate() {
        if let timestamp = UserDefaults.standard.object(forKey: lastSyncKey) as? Date {
            lastSyncDate = timestamp
        }
    }
    
    private func saveLastSyncDate(_ date: Date) {
        UserDefaults.standard.set(date, forKey: lastSyncKey)
        lastSyncDate = date
    }
    
    // MARK: - Perform Full Sync
    @MainActor
    func performFullSync(
        jobs: [Job],
        interviews: [Interview],
        chatSessions: [ChatSession],
        resumes: [Resume],
        mbtiResults: [MBTIResult],
        completion: @escaping (Result<SyncResult, Error>) -> Void
    ) {
        // Check login status
        guard AuthService.shared.isLoggedIn, let token = AuthService.shared.token else {
            completion(.failure(SyncError.notLoggedIn))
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
                // 1. Download existing data from server
                print("🔄 数据库同步: 步骤1 - 从服务器下载数据...")
                let downloadResult = try await downloadData(token: token)
                
                // 2. Merge data - server data with local data
                var mergedJobs = jobs
                var mergedInterviews = interviews
                var mergedChatSessions = chatSessions
                var mergedResumes = resumes
                var mergedMBTIResults = mbtiResults
                
                var newJobsFromServer: [Job] = []
                var newInterviewsFromServer: [Interview] = []
                var newChatSessionsFromServer: [ChatSession] = []
                var newResumesFromServer: [Resume] = []
                var newMBTIResultsFromServer: [MBTIResult] = []
                
                // Only add server data that doesn't exist locally
                for serverJob in downloadResult.jobs {
                    if !mergedJobs.contains(where: { $0.id == serverJob.id }) {
                        mergedJobs.append(serverJob)
                        newJobsFromServer.append(serverJob)
                    }
                }
                
                for serverInterview in downloadResult.interviews {
                    if !mergedInterviews.contains(where: { $0.id == serverInterview.id }) {
                        mergedInterviews.append(serverInterview)
                        newInterviewsFromServer.append(serverInterview)
                    }
                }
                
                for serverSession in downloadResult.chatSessions {
                    if !mergedChatSessions.contains(where: { $0.id == serverSession.id }) {
                        mergedChatSessions.append(serverSession)
                        newChatSessionsFromServer.append(serverSession)
                    }
                }
                
                for serverResume in downloadResult.resumes {
                    if !mergedResumes.contains(where: { $0.id == serverResume.id }) {
                        mergedResumes.append(serverResume)
                        newResumesFromServer.append(serverResume)
                    }
                }
                
                for serverMBTI in downloadResult.mbtiResults {
                    if !mergedMBTIResults.contains(where: { $0.id == serverMBTI.id }) {
                        mergedMBTIResults.append(serverMBTI)
                        newMBTIResultsFromServer.append(serverMBTI)
                    }
                }
                
                print("🔄 数据库同步: 从服务器新增 - 职位 \(newJobsFromServer.count), 面试 \(newInterviewsFromServer.count), 聊天 \(newChatSessionsFromServer.count)")
                
                // 3. Upload merged data to server
                print("🔄 数据库同步: 步骤2 - 上传数据到服务器...")
                let uploadStats = try await uploadData(
                    token: token,
                    jobs: mergedJobs,
                    interviews: mergedInterviews,
                    chatSessions: mergedChatSessions,
                    resumes: mergedResumes,
                    mbtiResults: mergedMBTIResults
                )
                
                // 4. Update sync date
                let now = Date()
                self.saveLastSyncDate(now)
                
                self.isSyncing = false
                self.syncStatus = .success
                
                let result = SyncResult(
                    uploadedJobsCount: uploadStats.jobs,
                    uploadedInterviewsCount: uploadStats.interviews,
                    uploadedChatSessionsCount: uploadStats.chatSessions,
                    uploadedResumesCount: uploadStats.resumes,
                    uploadedMBTIResultsCount: uploadStats.mbtiResults,
                    downloadedJobs: newJobsFromServer,
                    downloadedInterviews: newInterviewsFromServer,
                    downloadedChatSessions: newChatSessionsFromServer,
                    downloadedResumes: newResumesFromServer,
                    downloadedMBTIResults: newMBTIResultsFromServer
                )
                
                print("🔄 数据库同步完成: 上传 \(uploadStats.jobs) 职位, 从服务器新增 \(newJobsFromServer.count) 职位")
                completion(.success(result))
                
            } catch {
                self.isSyncing = false
                self.syncError = error
                self.syncStatus = .error(error.localizedDescription)
                print("🔄 数据库同步失败: \(error.localizedDescription)")
                completion(.failure(error))
            }
        }
    }
    
    // MARK: - Download Data from Server
    private func downloadData(token: String) async throws -> (jobs: [Job], interviews: [Interview], chatSessions: [ChatSession], resumes: [Resume], mbtiResults: [MBTIResult]) {
        
        let url = URL(string: "\(apiBase)/sync/download")!
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 30
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw SyncError.networkError
        }
        
        if httpResponse.statusCode == 403 {
            if let errorJson = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let detail = errorJson["detail"] as? String {
                throw SyncError.serverError(detail)
            }
            throw SyncError.notProUser
        }
        
        if httpResponse.statusCode == 401 {
            throw SyncError.notLoggedIn
        }
        
        guard httpResponse.statusCode == 200 else {
            if let errorJson = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let detail = errorJson["detail"] as? String {
                throw SyncError.serverError(detail)
            }
            throw SyncError.serverError("服务器错误: \(httpResponse.statusCode)")
        }
        
        // Parse response
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw SyncError.decodingError
        }
        
        var jobs: [Job] = []
        var interviews: [Interview] = []
        var chatSessions: [ChatSession] = []
        var resumes: [Resume] = []
        var mbtiResults: [MBTIResult] = []
        
        // Parse jobs
        if let jobsArray = json["jobs"] as? [[String: Any]] {
            for jobDict in jobsArray {
                if let job = parseJob(from: jobDict) {
                    jobs.append(job)
                }
            }
        }
        
        // Parse interviews
        if let interviewsArray = json["interviews"] as? [[String: Any]] {
            for interviewDict in interviewsArray {
                if let interview = parseInterview(from: interviewDict) {
                    interviews.append(interview)
                }
            }
        }
        
        // Parse chat sessions
        if let sessionsArray = json["chatSessions"] as? [[String: Any]] {
            for sessionDict in sessionsArray {
                if let session = parseChatSession(from: sessionDict) {
                    chatSessions.append(session)
                }
            }
        }
        
        // Parse resumes
        if let resumesArray = json["resumes"] as? [[String: Any]] {
            for resumeDict in resumesArray {
                if let resume = parseResume(from: resumeDict) {
                    resumes.append(resume)
                }
            }
        }
        
        // Parse MBTI results
        if let mbtiArray = json["mbtiResults"] as? [[String: Any]] {
            for mbtiDict in mbtiArray {
                if let mbti = parseMBTIResult(from: mbtiDict) {
                    mbtiResults.append(mbti)
                }
            }
        }
        
        print("🔄 下载完成 - 职位: \(jobs.count), 面试: \(interviews.count), 聊天: \(chatSessions.count), 简历: \(resumes.count), MBTI: \(mbtiResults.count)")
        
        return (jobs, interviews, chatSessions, resumes, mbtiResults)
    }
    
    // MARK: - Upload Data to Server
    private func uploadData(
        token: String,
        jobs: [Job],
        interviews: [Interview],
        chatSessions: [ChatSession],
        resumes: [Resume],
        mbtiResults: [MBTIResult]
    ) async throws -> (jobs: Int, interviews: Int, chatSessions: Int, resumes: Int, mbtiResults: Int) {
        
        let url = URL(string: "\(apiBase)/sync/upload")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 60
        
        // Build request body
        var body: [String: Any] = [:]
        body["jobs"] = jobs.map { jobToDict($0) }
        body["interviews"] = interviews.map { interviewToDict($0) }
        body["chatSessions"] = chatSessions.map { chatSessionToDict($0) }
        body["resumes"] = resumes.map { resumeToDict($0) }
        body["mbtiResults"] = mbtiResults.map { mbtiResultToDict($0) }
        
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw SyncError.networkError
        }
        
        if httpResponse.statusCode == 403 {
            if let errorJson = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let detail = errorJson["detail"] as? String {
                throw SyncError.serverError(detail)
            }
            throw SyncError.notProUser
        }
        
        if httpResponse.statusCode == 401 {
            throw SyncError.notLoggedIn
        }
        
        guard httpResponse.statusCode == 200 else {
            if let errorJson = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let detail = errorJson["detail"] as? String {
                throw SyncError.serverError(detail)
            }
            throw SyncError.serverError("服务器错误: \(httpResponse.statusCode)")
        }
        
        print("🔄 上传完成 - 职位: \(jobs.count), 面试: \(interviews.count), 聊天: \(chatSessions.count), 简历: \(resumes.count), MBTI: \(mbtiResults.count)")
        
        return (jobs.count, interviews.count, chatSessions.count, resumes.count, mbtiResults.count)
    }
    
    // MARK: - Data Conversion: Model -> Dict
    
    private func jobToDict(_ job: Job) -> [String: Any] {
        var dict: [String: Any] = [
            "id": job.id.uuidString,
            "companyName": job.companyName,
            "position": job.position,
            "status": job.status.rawValue,
            "isFavorite": job.isFavorite,
            "isPinned": job.isPinned,
            "isArchived": job.isArchived,
            "createdAt": ISO8601DateFormatter().string(from: job.createdAt),
            "updatedAt": ISO8601DateFormatter().string(from: job.statusUpdatedAt ?? job.createdAt)
        ]
        
        if !job.salary.isEmpty {
            dict["salary"] = job.salary
        }
        if let location = job.location {
            dict["location"] = location
        }
        if let description = job.description {
            dict["description"] = description
        }
        if let notes = job.notes {
            dict["notes"] = notes
        }
        if let jobUrl = job.jobUrl {
            dict["jobUrl"] = jobUrl
        }
        dict["descriptionType"] = job.descriptionType.rawValue
        if let contactPerson = job.contactPerson {
            dict["contactPerson"] = contactPerson
        }
        if let contactEmail = job.contactEmail {
            dict["contactEmail"] = contactEmail
        }
        if let contactPhone = job.contactPhone {
            dict["contactPhone"] = contactPhone
        }
        if let selectedResumeId = job.selectedResumeId {
            dict["selectedResumeId"] = selectedResumeId.uuidString
        }
        if let applicationDate = job.applicationDate {
            dict["applicationDate"] = ISO8601DateFormatter().string(from: applicationDate)
        }
        if let statusUpdatedAt = job.statusUpdatedAt {
            dict["statusUpdatedAt"] = ISO8601DateFormatter().string(from: statusUpdatedAt)
        }
        
        return dict
    }
    
    private func interviewToDict(_ interview: Interview) -> [String: Any] {
        let now = ISO8601DateFormatter().string(from: Date())
        var dict: [String: Any] = [
            "id": interview.id.uuidString,
            "jobId": interview.jobId.uuidString,
            "companyName": interview.companyName,
            "type": interview.type.rawValue,
            "date": ISO8601DateFormatter().string(from: interview.date),
            "status": interview.status.rawValue,
            "result": interview.result.rawValue,
            "isAddedToCalendar": interview.isAddedToCalendar,
            "createdAt": ISO8601DateFormatter().string(from: interview.date),
            "updatedAt": now
        ]
        
        if !interview.jobTitle.isEmpty {
            dict["jobTitle"] = interview.jobTitle
        }
        if !interview.customTypeName.isEmpty {
            dict["customTypeName"] = interview.customTypeName
        }
        if !interview.startTime.isEmpty {
            dict["startTime"] = interview.startTime
        }
        if !interview.endTime.isEmpty {
            dict["endTime"] = interview.endTime
        }
        if !interview.location.isEmpty {
            dict["location"] = interview.location
        }
        if !interview.notes.isEmpty {
            dict["notes"] = interview.notes
        }
        if let feedback = interview.feedback {
            dict["feedback"] = feedback
        }
        dict["reflectionQuestions"] = interview.reflectionQuestions
        dict["reflectionPreparation"] = interview.reflectionPreparation
        
        return dict
    }
    
    private func chatSessionToDict(_ session: ChatSession) -> [String: Any] {
        let messagesArray: [[String: Any]] = session.messages.map { msg in
            var msgDict: [String: Any] = [
                "id": msg.id.uuidString,
                "role": msg.role,
                "content": msg.content,
                "timestamp": ISO8601DateFormatter().string(from: msg.timestamp)
            ]
            if let sceneType = msg.sceneType {
                msgDict["sceneType"] = sceneType
            }
            return msgDict
        }
        
        return [
            "id": session.id.uuidString,
            "title": session.title,
            "personaType": session.personaType.rawValue,
            "messages": messagesArray,
            "createdAt": ISO8601DateFormatter().string(from: session.createdAt),
            "updatedAt": ISO8601DateFormatter().string(from: session.updatedAt)
        ]
    }
    
    private func resumeToDict(_ resume: Resume) -> [String: Any] {
        var dict: [String: Any] = [
            "id": resume.id.uuidString,
            "name": resume.name,
            "isDefault": resume.isDefault,
            "lastUpdated": ISO8601DateFormatter().string(from: resume.lastUpdated),
            "createdAt": ISO8601DateFormatter().string(from: resume.lastUpdated),
            "updatedAt": ISO8601DateFormatter().string(from: resume.lastUpdated)
        ]
        
        if !resume.fileType.isEmpty {
            dict["fileType"] = resume.fileType
        }
        if !resume.fileSize.isEmpty {
            dict["fileSize"] = resume.fileSize
        }
        
        return dict
    }
    
    private func mbtiResultToDict(_ result: MBTIResult) -> [String: Any] {
        let dateStr = ISO8601DateFormatter().string(from: result.testDate)
        return [
            "id": result.id.uuidString,
            "type": result.type,
            "eScore": result.eScore,
            "iScore": result.iScore,
            "sScore": result.sScore,
            "nScore": result.nScore,
            "tScore": result.tScore,
            "fScore": result.fScore,
            "jScore": result.jScore,
            "pScore": result.pScore,
            "testDate": dateStr,
            "createdAt": dateStr,
            "updatedAt": dateStr
        ]
    }
    
    // MARK: - Data Conversion: Dict -> Model
    
    private func parseJob(from dict: [String: Any]) -> Job? {
        guard let idString = dict["id"] as? String,
              let id = UUID(uuidString: idString),
              let companyName = dict["companyName"] as? String,
              let position = dict["position"] as? String,
              let statusRaw = dict["status"] as? String,
              let status = JobStatus.allCases.first(where: { $0.rawValue == statusRaw }),
              let createdAtString = dict["createdAt"] as? String else {
            return nil
        }
        
        let createdAt = ISO8601DateFormatter().date(from: createdAtString) ?? Date()
        let salary = dict["salary"] as? String ?? ""
        let location = dict["location"] as? String
        let description = dict["description"] as? String
        let notes = dict["notes"] as? String
        let jobUrl = dict["jobUrl"] as? String
        let descriptionTypeRaw = dict["descriptionType"] as? String ?? "text"
        let descriptionType = DescriptionType(rawValue: descriptionTypeRaw) ?? .text
        let contactPerson = dict["contactPerson"] as? String
        let contactEmail = dict["contactEmail"] as? String
        let contactPhone = dict["contactPhone"] as? String
        let isFavorite = dict["isFavorite"] as? Bool ?? false
        let isPinned = dict["isPinned"] as? Bool ?? false
        let isArchived = dict["isArchived"] as? Bool ?? false
        
        var selectedResumeId: UUID? = nil
        if let resumeIdString = dict["selectedResumeId"] as? String {
            selectedResumeId = UUID(uuidString: resumeIdString)
        }
        
        var applicationDate: Date? = nil
        if let dateString = dict["applicationDate"] as? String {
            applicationDate = ISO8601DateFormatter().date(from: dateString)
        }
        
        var statusUpdatedAt: Date? = nil
        if let dateString = dict["statusUpdatedAt"] as? String {
            statusUpdatedAt = ISO8601DateFormatter().date(from: dateString)
        }
        
        return Job(
            id: id,
            companyName: companyName,
            position: position,
            status: status,
            interviews: [],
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
            statusUpdatedAt: statusUpdatedAt,
            createdAt: createdAt
        )
    }
    
    private func parseInterview(from dict: [String: Any]) -> Interview? {
        guard let idString = dict["id"] as? String,
              let id = UUID(uuidString: idString),
              let jobIdString = dict["jobId"] as? String,
              let jobId = UUID(uuidString: jobIdString),
              let companyName = dict["companyName"] as? String,
              let typeRaw = dict["type"] as? String,
              let type = InterviewType(rawValue: typeRaw),
              let dateString = dict["date"] as? String,
              let date = ISO8601DateFormatter().date(from: dateString) else {
            return nil
        }
        
        let jobTitle = dict["jobTitle"] as? String ?? ""
        let customTypeName = dict["customTypeName"] as? String ?? ""
        let startTime = dict["startTime"] as? String ?? ""
        let endTime = dict["endTime"] as? String ?? ""
        let location = dict["location"] as? String ?? ""
        let notes = dict["notes"] as? String ?? ""
        let statusRaw = dict["status"] as? String ?? "scheduled"
        let status = InterviewStatus(rawValue: statusRaw) ?? .scheduled
        let resultRaw = dict["result"] as? String ?? "none"
        let result = InterviewResult(rawValue: resultRaw) ?? .none
        let feedback = dict["feedback"] as? String
        let isAddedToCalendar = dict["isAddedToCalendar"] as? Bool ?? false
        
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
            reflectionQuestions: dict["reflectionQuestions"] as? String,
            reflectionPreparation: dict["reflectionPreparation"] as? String,
            isAddedToCalendar: isAddedToCalendar
        )
    }
    
    private func parseChatSession(from dict: [String: Any]) -> ChatSession? {
        guard let idString = dict["id"] as? String,
              let id = UUID(uuidString: idString),
              let createdAtString = dict["createdAt"] as? String,
              let createdAt = ISO8601DateFormatter().date(from: createdAtString),
              let updatedAtString = dict["updatedAt"] as? String,
              let updatedAt = ISO8601DateFormatter().date(from: updatedAtString) else {
            return nil
        }
        
        let title = dict["title"] as? String ?? ""
        let personaTypeRaw = dict["personaType"] as? String ?? "bestie_big_sis"
        let personaType = AIPersonaType(rawValue: personaTypeRaw) ?? .bestieBigSis
        
        var messages: [SavedChatMessage] = []
        if let messagesArray = dict["messages"] as? [[String: Any]] {
            for msgDict in messagesArray {
                if let msgIdString = msgDict["id"] as? String,
                   let msgId = UUID(uuidString: msgIdString),
                   let role = msgDict["role"] as? String,
                   let content = msgDict["content"] as? String,
                   let timestampString = msgDict["timestamp"] as? String,
                   let timestamp = ISO8601DateFormatter().date(from: timestampString) {
                    
                    let sceneType = msgDict["sceneType"] as? String
                    let chatRole = ChatMessageRole(rawValue: role) ?? .user
                    let chatSceneType = sceneType.flatMap { ChatSceneType(rawValue: $0) }
                    
                    let chatMessage = ChatMessage(
                        id: msgId,
                        role: chatRole,
                        content: content,
                        timestamp: timestamp,
                        status: .sent,
                        sceneType: chatSceneType
                    )
                    messages.append(SavedChatMessage(from: chatMessage))
                }
            }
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
    
    private func parseResume(from dict: [String: Any]) -> Resume? {
        guard let idString = dict["id"] as? String,
              let id = UUID(uuidString: idString),
              let name = dict["name"] as? String,
              let lastUpdatedString = dict["lastUpdated"] as? String,
              let lastUpdated = ISO8601DateFormatter().date(from: lastUpdatedString) else {
            return nil
        }
        
        let fileType = dict["fileType"] as? String ?? "PDF"
        let fileSize = dict["fileSize"] as? String ?? "0 KB"
        let isDefault = dict["isDefault"] as? Bool ?? false
        
        return Resume(
            id: id,
            name: name,
            lastUpdated: lastUpdated,
            fileType: fileType,
            fileSize: fileSize,
            fileURL: nil, // File URL cannot be synced
            isDefault: isDefault
        )
    }
    
    private func parseMBTIResult(from dict: [String: Any]) -> MBTIResult? {
        guard let idString = dict["id"] as? String,
              let id = UUID(uuidString: idString),
              let type = dict["type"] as? String,
              let testDateString = dict["testDate"] as? String,
              let testDate = ISO8601DateFormatter().date(from: testDateString) else {
            return nil
        }
        
        let eScore = dict["eScore"] as? Int ?? 0
        let iScore = dict["iScore"] as? Int ?? 0
        let sScore = dict["sScore"] as? Int ?? 0
        let nScore = dict["nScore"] as? Int ?? 0
        let tScore = dict["tScore"] as? Int ?? 0
        let fScore = dict["fScore"] as? Int ?? 0
        let jScore = dict["jScore"] as? Int ?? 0
        let pScore = dict["pScore"] as? Int ?? 0
        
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
}
