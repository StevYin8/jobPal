//
//  UserProfileManager.swift
//  JobPal
//
//  Manages user profile data with persistent storage
//

import Foundation

class UserProfileManager: ObservableObject {
    static let shared = UserProfileManager()
    
    private let defaults: UserDefaults

    // MARK: - Storage Keys
    
    private let userNameKey = "user_profile_name"
    private let userTitleKey = "user_profile_title"
    private let avatarKey = "user_profile_avatar"
    private let jobIntentionKey = "user_job_intention_v2"  // 新版本 key
    private let legacyJobIntentionsKey = "user_job_intentions"  // 旧版本 key
    
    // MARK: - API Configuration
    private let apiBase = "http://120.55.96.42:8000/api"
    
    // MARK: - Published Properties
    
    @Published var userName: String {
        didSet {
            defaults.set(userName, forKey: userNameKey)
        }
    }
    
    @Published var userTitle: String {
        didSet {
            defaults.set(userTitle, forKey: userTitleKey)
        }
    }
    
    @Published var jobIntention: JobIntention? {
        didSet {
            saveJobIntentionToLocal()
        }
    }
    
    @Published private(set) var avatarData: Data?

    func setLocalAvatar(_ data: Data?) {
        if let data { defaults.set(data, forKey: avatarKey) }
        else { defaults.removeObject(forKey: avatarKey) }
        avatarData = data
    }

    @Published var isSyncing: Bool = false
    
    // MARK: - Computed Properties
    
    /// Returns the user's display name, or a default greeting if not set
    var displayName: String {
        let name = userName.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? defaultName : name
    }
    
    /// Check if user has set a custom name
    var hasCustomName: Bool {
        !userName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    
    /// Default name when user hasn't set one
    private var defaultName: String {
        "user.default.name".localized
    }
    
    /// 是否有求职意向
    var hasJobIntention: Bool {
        guard let intention = jobIntention else { return false }
        return intention.hasAnyContent
    }
    
    // 兼容旧版本的属性
    var jobIntentions: [JobIntention] {
        if let intention = jobIntention, intention.isValid {
            return [intention]
        }
        return []
    }
    
    var validJobIntentions: [JobIntention] {
        jobIntentions
    }
    
    var hasJobIntentions: Bool {
        hasJobIntention
    }
    
    // MARK: - Initialization
    
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        _userName = Published(initialValue: defaults.string(forKey: userNameKey) ?? "")
        _userTitle = Published(initialValue: defaults.string(forKey: userTitleKey) ?? "")
        _avatarData = Published(initialValue: defaults.data(forKey: avatarKey))
        // 初始化包装值而非赋 nil；赋 nil 会触发观察器，先于读取删除已有意向。
        _jobIntention = Published(initialValue: nil)
        _jobIntention = Published(initialValue: loadJobIntention())
    }
    
    func reloadFromLocalStorage() {
        userName = defaults.string(forKey: userNameKey) ?? ""
        userTitle = defaults.string(forKey: userTitleKey) ?? ""
        jobIntention = loadJobIntention()
        avatarData = defaults.data(forKey: avatarKey)
    }

    // MARK: - Public Methods
    
    func updateProfile(name: String, title: String) {
        self.userName = name
        self.userTitle = title
    }
    
    func updateProfile(name: String, title: String, intentions: [JobIntention]) {
        self.userName = name
        self.userTitle = title
        // 兼容旧版本：取第一个有效的意向
        if let first = intentions.first(where: { $0.isValid }) {
            self.jobIntention = first
        }
    }
    
    /// 设置求职意向（本地保存 + 服务器同步）
    /// - Parameters:
    ///   - intention: 求职意向
    ///   - syncToServer: 是否同步到服务器，默认为 true
    func setJobIntention(_ intention: JobIntention, syncToServer: Bool = true) {
        self.jobIntention = intention
        // 如果已登录且需要同步，同步到服务器
        if syncToServer && AuthService.shared.isLoggedIn {
            Task {
                await syncJobIntentionToServer()
            }
        }
    }

    /// 保存求职意向到服务器，成功后才更新本地缓存
    @MainActor
    func saveJobIntentionToServerThenLocal(_ intention: JobIntention) async throws {
        guard AuthService.shared.isLoggedIn,
              let token = AuthService.shared.token else {
            throw ProfileSyncError.notLoggedIn
        }

        isSyncing = true
        defer { isSyncing = false }

        let url = URL(string: "\(apiBase)/auth/user/job-intention")!
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 15

        let body: [String: Any] = [
            "job_type": intention.jobType.rawValue,
            "work_cities": intention.workCities,
            "position": intention.position,
            "salary_min": intention.salaryRange.min,
            "salary_max": intention.salaryRange.max,
            "industries": intention.industries,
            "experience": intention.experience.rawValue,
            "education": intention.education.rawValue
        ]

        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw ProfileSyncError.networkError
        }

        guard httpResponse.statusCode == 200 else {
            if let errorJson = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let detail = errorJson["detail"] as? String,
               !detail.isEmpty {
                throw ProfileSyncError.serverError(detail)
            }
            throw ProfileSyncError.serverError("HTTP \(httpResponse.statusCode)")
        }

        self.jobIntention = intention
        print("[UserProfileManager] 求职意向保存到服务器成功")
    }
    
    /// 清除求职意向
    /// - Parameter syncToServer: 是否同步到服务器，默认为 true
    func clearJobIntention(syncToServer: Bool = true) {
        self.jobIntention = nil
        // 如果已登录且需要同步，同步到服务器
        if syncToServer && AuthService.shared.isLoggedIn {
            Task {
                await syncJobIntentionToServer()
            }
        }
    }
    
    // 兼容旧版本的方法
    func addJobIntention(_ intention: JobIntention) {
        if intention.isValid {
            self.jobIntention = intention
        }
    }
    
    func removeJobIntention(at index: Int) {
        if index == 0 {
            self.jobIntention = nil
        }
    }
    
    func removeJobIntention(_ intention: JobIntention) {
        if jobIntention?.id == intention.id {
            self.jobIntention = nil
        }
    }
    
    func updateJobIntention(_ intention: JobIntention) {
        if jobIntention?.id == intention.id {
            self.jobIntention = intention
        }
    }
    
    func reset() {
        userName = ""
        userTitle = ""
        jobIntention = nil
    }
    
    // MARK: - Server Sync Methods
    
    /// 同步求职意向到服务器
    @MainActor
    func syncJobIntentionToServer() async {
        guard AuthService.shared.isLoggedIn,
              let token = AuthService.shared.token else {
            return
        }
        
        isSyncing = true
        defer { isSyncing = false }
        
        do {
            let url = URL(string: "\(apiBase)/auth/user/job-intention")!
            var request = URLRequest(url: url)
            request.httpMethod = "PUT"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.timeoutInterval = 15
            
            var body: [String: Any] = [:]
            
            if let intention = jobIntention {
                body["job_type"] = intention.jobType.rawValue
                body["work_cities"] = intention.workCities
                body["position"] = intention.position
                body["salary_min"] = intention.salaryRange.min
                body["salary_max"] = intention.salaryRange.max
                body["industries"] = intention.industries
                body["experience"] = intention.experience.rawValue
                body["education"] = intention.education.rawValue
            } else {
                // 清空求职意向
                body["job_type"] = "full_time"
                body["work_cities"] = [String]()
                body["position"] = ""
                body["salary_min"] = 0
                body["salary_max"] = 0
                body["industries"] = [String]()
                body["experience"] = "junior"
                body["education"] = "bachelor"
            }
            
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            
            let (_, response) = try await URLSession.shared.data(for: request)
            
            if let httpResponse = response as? HTTPURLResponse {
                if httpResponse.statusCode == 200 {
                    print("[UserProfileManager] 求职意向同步成功")
                } else {
                    print("[UserProfileManager] 求职意向同步失败: HTTP \(httpResponse.statusCode)")
                }
            }
        } catch {
            print("[UserProfileManager] 求职意向同步错误: \(error.localizedDescription)")
        }
    }
    
    /// 从服务器加载求职意向
    @MainActor
    func loadJobIntentionFromServer() async {
        guard AuthService.shared.isLoggedIn,
              let token = AuthService.shared.token else {
            return
        }
        
        do {
            let url = URL(string: "\(apiBase)/auth/user/job-intention")!
            var request = URLRequest(url: url)
            request.httpMethod = "GET"
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.timeoutInterval = 15
            
            let (data, response) = try await URLSession.shared.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse,
                  httpResponse.statusCode == 200 else {
                return
            }
            
            let serverIntention = try JSONDecoder().decode(ServerJobIntention.self, from: data)
            
            // 更新本地数据
            let intention = JobIntention(
                id: jobIntention?.id ?? UUID(),
                jobType: JobType(rawValue: serverIntention.job_type ?? "full_time") ?? .fullTime,
                workCities: serverIntention.work_cities ?? [],
                position: serverIntention.position ?? "",
                salaryRange: SalaryRange(
                    min: serverIntention.salary_min ?? 0,
                    max: serverIntention.salary_max ?? 0
                ),
                industries: serverIntention.industries ?? [],
                experience: WorkExperience(rawValue: serverIntention.experience ?? "junior") ?? .junior,
                education: EducationLevel(rawValue: serverIntention.education ?? "bachelor") ?? .bachelor,
                createdAt: jobIntention?.createdAt ?? Date(),
                updatedAt: Date()
            )
            
            // 服务器数据优先：有内容则更新，无内容则清空
            if intention.hasAnyContent {
                self.jobIntention = intention
            } else {
                self.jobIntention = nil
            }
            
            print("[UserProfileManager] 从服务器加载求职意向成功")
        } catch {
            print("[UserProfileManager] 从服务器加载求职意向失败: \(error.localizedDescription)")
        }
    }
    
    // MARK: - Private Methods
    
    private func saveJobIntentionToLocal() {
        if let intention = jobIntention,
           let data = try? JSONEncoder().encode(intention) {
            defaults.set(data, forKey: jobIntentionKey)
        } else {
            defaults.removeObject(forKey: jobIntentionKey)
        }
    }
    
    private func loadJobIntention() -> JobIntention? {
        // 先尝试加载新版本数据
        if let data = defaults.data(forKey: jobIntentionKey),
           let intention = try? JSONDecoder().decode(JobIntention.self, from: data) {
            return intention
        }
        
        // 尝试迁移旧版本数据
        if let legacyData = defaults.data(forKey: legacyJobIntentionsKey),
           let legacyIntentions = try? JSONDecoder().decode([LegacyJobIntention].self, from: legacyData),
           let first = legacyIntentions.first {
            // 迁移旧数据到新格式
            let newIntention = JobIntention(
                id: first.id,
                position: first.position,
                salaryRange: parseLegacySalary(first.expectedSalary),
                createdAt: first.createdAt
            )
            // 保存迁移后的数据
            if let data = try? JSONEncoder().encode(newIntention) {
                defaults.set(data, forKey: jobIntentionKey)
            }
            return newIntention
        }
        
        return nil
    }
    
    private func parseLegacySalary(_ salary: String) -> SalaryRange {
        // 尝试解析旧格式的薪资字符串，如 "10-15K"
        let cleaned = salary.replacingOccurrences(of: "K", with: "")
            .replacingOccurrences(of: "k", with: "")
        let parts = cleaned.split(separator: "-")
        if parts.count == 2,
           let min = Int(parts[0]),
           let max = Int(parts[1]) {
            return SalaryRange(min: min, max: max)
        }
        return SalaryRange()
    }
}

// 旧版本的 JobIntention 结构，用于数据迁移
private struct LegacyJobIntention: Codable {
    var id: UUID
    var position: String
    var expectedSalary: String
    var createdAt: Date
}

// 服务器返回的求职意向结构
struct ServerJobIntention: Codable {
    let job_type: String?
    let work_cities: [String]?
    let position: String?
    let salary_min: Int?
    let salary_max: Int?
    let custom_salary: String?
    let industries: [String]?
    let experience: String?
    let education: String?
}

enum ProfileSyncError: LocalizedError {
    case notLoggedIn
    case networkError
    case serverError(String)

    var errorDescription: String? {
        switch self {
        case .notLoggedIn:
            return "job.intention.login.required.message".localized
        case .networkError:
            return "job.intention.save.failed.network".localized
        case .serverError(let message):
            return message
        }
    }
}
