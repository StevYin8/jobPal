//
//  SavedJobsService.swift
//  JobPal
//
//  收藏职位服务 - 管理用户收藏的职位（本地 + 服务器同步）
//

import Foundation
import Combine

class SavedJobsService: ObservableObject {
    static let shared = SavedJobsService()
    
    private let apiBase = "http://120.55.96.42:8000/api"
    private let localStorageKey = "saved_job_ids"
    
    // 收藏的职位 ID 集合（用于快速查询）
    @Published var savedJobIds: Set<Int> = []
    
    // 收藏的职位列表（完整信息）
    @Published var savedJobs: [SavedJobItem] = []
    
    // 状态
    @Published var isLoading = false
    @Published var isSyncing = false
    @Published var lastSyncTime: Date?
    
    private var cancellables = Set<AnyCancellable>()
    
    private init() {
        loadLocalSavedIds()
        
        // 监听登录状态变化
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleUserLogin),
            name: .userDidLogin,
            object: nil
        )
        
        // 监听登出
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleUserLogout),
            name: .userDidLogout,
            object: nil
        )
    }
    
    @objc private func handleUserLogin() {
        // 登录后从服务器同步收藏
        Task {
            await syncFromServer()
        }
    }
    
    @objc private func handleUserLogout() {
        // 登出时清空数据
        Task { @MainActor in
            savedJobIds.removeAll()
            savedJobs.removeAll()
            lastSyncTime = nil
            saveLocalSavedIds()
        }
    }
    
    // MARK: - Public Methods
    
    /// 检查职位是否已收藏
    func isSaved(jobId: Int) -> Bool {
        return savedJobIds.contains(jobId)
    }
    
    /// 收藏数量
    var savedCount: Int {
        return savedJobIds.count
    }
    
    /// 刷新收藏数据（从服务器获取最新数据）
    @MainActor
    func refresh() async {
        if AuthService.shared.isLoggedIn {
            await syncFromServer()
        }
    }
    
    /// 切换收藏状态
    @MainActor
    func toggleSave(jobId: Int) async -> Bool {
        if isSaved(jobId: jobId) {
            return await unsaveJob(jobId: jobId)
        } else {
            return await saveJob(jobId: jobId)
        }
    }
    
    /// 收藏职位 - 必须同步到服务器
    @MainActor
    func saveJob(jobId: Int) async -> Bool {
        // 如果已登录，必须先同步到服务器
        if AuthService.shared.isLoggedIn {
            do {
                try await syncSaveToServer(jobId: jobId)
                // 服务器成功后更新本地
                savedJobIds.insert(jobId)
                saveLocalSavedIds()
                recordMemoryEvent(eventType: "job_saved", jobId: jobId, importance: 0.55)
                print("[SavedJobsService] 收藏成功并同步到服务器: \(jobId)")
                return true
            } catch {
                print("[SavedJobsService] 收藏同步失败: \(error)")
                return false
            }
        } else {
            // 未登录时只保存本地
            savedJobIds.insert(jobId)
            saveLocalSavedIds()
            recordMemoryEvent(eventType: "job_saved", jobId: jobId, importance: 0.55)
            return true
        }
    }
    
    /// 取消收藏 - 必须同步到服务器
    @MainActor
    func unsaveJob(jobId: Int) async -> Bool {
        // 如果已登录，必须先同步到服务器
        if AuthService.shared.isLoggedIn {
            do {
                try await syncUnsaveToServer(jobId: jobId)
                // 服务器成功后更新本地
                savedJobIds.remove(jobId)
                savedJobs.removeAll { $0.jobId == jobId }
                saveLocalSavedIds()
                recordMemoryEvent(eventType: "job_unsaved", jobId: jobId, importance: 0.35)
                print("[SavedJobsService] 取消收藏成功并同步到服务器: \(jobId)")
                return true
            } catch {
                print("[SavedJobsService] 取消收藏同步失败: \(error)")
                return false
            }
        } else {
            // 未登录时只更新本地
            savedJobIds.remove(jobId)
            savedJobs.removeAll { $0.jobId == jobId }
            saveLocalSavedIds()
            recordMemoryEvent(eventType: "job_unsaved", jobId: jobId, importance: 0.35)
            return true
        }
    }
    
    /// 获取收藏列表
    @MainActor
    func fetchSavedJobs(page: Int = 1, pageSize: Int = 20) async {
        guard AuthService.shared.isLoggedIn else {
            // 未登录时，从本地 ID 获取职位详情
            await fetchLocalSavedJobs()
            return
        }
        
        isLoading = true
        defer { isLoading = false }
        
        do {
            let response = try await fetchSavedJobsFromServer(page: page, pageSize: pageSize)
            if page == 1 {
                savedJobs = response.items
            } else {
                savedJobs.append(contentsOf: response.items)
            }
            // 更新本地 ID 集合
            savedJobIds = Set(response.items.map { $0.jobId })
            saveLocalSavedIds()
        } catch {
            print("[SavedJobsService] 获取收藏列表失败: \(error)")
        }
    }
    
    /// 从服务器同步收藏 ID
    @MainActor
    func syncFromServer() async {
        guard AuthService.shared.isLoggedIn else { return }
        
        isSyncing = true
        defer { isSyncing = false }
        
        do {
            let serverIds = try await fetchSavedIdsFromServer()
            // 直接使用服务器数据（服务器为准）
            savedJobIds = Set(serverIds)
            saveLocalSavedIds()
            lastSyncTime = Date()
            
            print("[SavedJobsService] 同步完成 | 服务器收藏数: \(serverIds.count)")
        } catch {
            print("[SavedJobsService] 同步失败: \(error)")
        }
    }
    
    // MARK: - Private Methods
    
    private func loadLocalSavedIds() {
        if let data = UserDefaults.standard.data(forKey: localStorageKey),
           let ids = try? JSONDecoder().decode([Int].self, from: data) {
            savedJobIds = Set(ids)
        }
    }
    
    private func saveLocalSavedIds() {
        if let data = try? JSONEncoder().encode(Array(savedJobIds)) {
            UserDefaults.standard.set(data, forKey: localStorageKey)
        }
    }

    private func recordMemoryEvent(eventType: String, jobId: Int, importance: Double) {
        var payload: [String: Any] = ["job_id": jobId]
        if let job = savedJobs.first(where: { $0.jobId == jobId }) {
            payload = [
                "job_id": job.jobId,
                "title": job.title,
                "job_title": job.title,
                "company": job.company,
                "city": job.city?.joined(separator: "/") ?? "",
                "salary_raw": job.salaryRaw ?? "",
                "is_remote": job.isRemote,
                "source": job.source,
                "url": job.url,
                "surface": "ios_saved_jobs"
            ]
            if let salaryMin = job.salaryMin { payload["salary_min"] = salaryMin }
            if let salaryMax = job.salaryMax { payload["salary_max"] = salaryMax }
        }
        Task {
            try? await AIChatService.shared.recordAgentMemoryEvent(
                eventType: eventType,
                subjectType: "job",
                subjectId: String(jobId),
                payload: payload,
                importance: importance,
                promote: true
            )
        }
    }
    
    /// 未登录时从本地 ID 获取职位详情
    private func fetchLocalSavedJobs() async {
        isLoading = true
        defer { 
            Task { @MainActor in
                isLoading = false
            }
        }
        
        var jobs: [SavedJobItem] = []
        let service = JobListingService.shared
        
        for jobId in savedJobIds {
            do {
                let detail = try await service.fetchJobDetail(id: jobId)
                let item = SavedJobItem(
                    id: 0,
                    jobId: detail.id,
                    title: detail.title,
                    company: detail.company,
                    city: detail.city,
                    salaryMin: detail.salaryMin,
                    salaryMax: detail.salaryMax,
                    salaryRaw: detail.salaryRaw,
                    isRemote: detail.isRemote,
                    source: detail.source,
                    url: detail.url,
                    pubDate: detail.pubDate,
                    savedAt: Date()
                )
                jobs.append(item)
            } catch {
                print("[SavedJobsService] 获取职位详情失败: \(jobId)")
            }
        }
        
        await MainActor.run {
            self.savedJobs = jobs
        }
    }
    
    // MARK: - Server API
    
    private func syncSaveToServer(jobId: Int) async throws {
        guard let token = AuthService.shared.token else { return }
        
        let url = URL(string: "\(apiBase)/saved-jobs/save")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(["job_id": jobId])
        request.timeoutInterval = 10
        
        let (_, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw SavedJobsError.serverError
        }
    }
    
    private func syncUnsaveToServer(jobId: Int) async throws {
        guard let token = AuthService.shared.token else { return }
        
        let url = URL(string: "\(apiBase)/saved-jobs/unsave")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(["job_id": jobId])
        request.timeoutInterval = 10
        
        let (_, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw SavedJobsError.serverError
        }
    }
    
    private func fetchSavedIdsFromServer() async throws -> [Int] {
        guard let token = AuthService.shared.token else { return [] }
        
        let url = URL(string: "\(apiBase)/saved-jobs/ids")!
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 10
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw SavedJobsError.serverError
        }
        
        struct IdsResponse: Codable {
            let job_ids: [Int]
        }
        
        let result = try JSONDecoder().decode(IdsResponse.self, from: data)
        return result.job_ids
    }
    
    private func fetchSavedJobsFromServer(page: Int, pageSize: Int) async throws -> SavedJobsResponse {
        guard let token = AuthService.shared.token else {
            throw SavedJobsError.notLoggedIn
        }
        
        var components = URLComponents(string: "\(apiBase)/saved-jobs/list")!
        components.queryItems = [
            URLQueryItem(name: "page", value: "\(page)"),
            URLQueryItem(name: "page_size", value: "\(pageSize)")
        ]
        
        var request = URLRequest(url: components.url!)
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 15
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw SavedJobsError.serverError
        }
        
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let dateString = try container.decode(String.self)
            
            let formatters = [
                "yyyy-MM-dd'T'HH:mm:ss.SSSSSS",
                "yyyy-MM-dd'T'HH:mm:ss.SSS",
                "yyyy-MM-dd'T'HH:mm:ss",
                "yyyy-MM-dd HH:mm:ss",
                "yyyy-MM-dd"
            ]
            
            for format in formatters {
                let formatter = DateFormatter()
                formatter.dateFormat = format
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.timeZone = TimeZone(secondsFromGMT: 0)
                if let date = formatter.date(from: dateString) {
                    return date
                }
            }
            
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "无法解析日期")
        }
        
        return try decoder.decode(SavedJobsResponse.self, from: data)
    }
}

// MARK: - Models

struct SavedJobItem: Identifiable, Codable {
    let id: Int
    let jobId: Int
    let title: String
    let company: String
    let city: [String]?
    let salaryMin: Int?
    let salaryMax: Int?
    let salaryRaw: String?
    let isRemote: Bool
    let source: String
    let url: String
    let pubDate: Date?
    let savedAt: Date
    
    enum CodingKeys: String, CodingKey {
        case id
        case jobId = "job_id"
        case title, company, city
        case salaryMin = "salary_min"
        case salaryMax = "salary_max"
        case salaryRaw = "salary_raw"
        case isRemote = "is_remote"
        case source, url
        case pubDate = "pub_date"
        case savedAt = "saved_at"
    }
    
    /// 格式化城市显示
    var formattedCity: String? {
        guard let cities = city, !cities.isEmpty else { return nil }
        return cities.joined(separator: " / ")
    }
    
    /// 格式化薪资显示
    var formattedSalary: String {
        if let raw = salaryRaw, !raw.isEmpty {
            return raw
        }
        
        if let min = salaryMin, let max = salaryMax {
            if min == max {
                return "\(min / 1000)K"
            }
            return "\(min / 1000)K-\(max / 1000)K"
        } else if let min = salaryMin {
            return "\(min / 1000)K+"
        } else if let max = salaryMax {
            return "≤\(max / 1000)K"
        }
        return "面议"
    }
    
    /// 来源显示名称
    var sourceDisplayName: String {
        switch source.lowercased() {
        case "v2ex": return "V2EX"
        case "boss": return "Boss直聘"
        case "lagou": return "拉勾"
        case "zhipin": return "智联"
        case "liepin": return "猎聘"
        default: return source.capitalized
        }
    }
}

struct SavedJobsResponse: Codable {
    let total: Int
    let items: [SavedJobItem]
}

enum SavedJobsError: LocalizedError {
    case notLoggedIn
    case serverError
    
    var errorDescription: String? {
        switch self {
        case .notLoggedIn:
            return "请先登录"
        case .serverError:
            return "服务器错误"
        }
    }
}
