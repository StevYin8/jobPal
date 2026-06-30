//
//  JobListingService.swift
//  JobPal
//
//  职位列表服务 - 从后端获取职位数据
//

import Foundation

class JobListingService: ObservableObject {
    static let shared = JobListingService()
    
    private let apiBase = "http://120.55.96.42:8000/api"
    
    @Published var isLoading = false
    @Published var errorMessage: String?
    
    // 缓存
    @Published var cities: [String] = []
    @Published var hotCities: [String] = []
    @Published var sources: [String] = []
    
    private init() {}

    private func makeDecoder() -> JSONDecoder {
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

            let isoFormatter = ISO8601DateFormatter()
            isoFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = isoFormatter.date(from: dateString) {
                return date
            }

            throw DecodingError.dataCorruptedError(in: container, debugDescription: "无法解析日期: \(dateString)")
        }
        return decoder
    }

    
    // MARK: - 获取职位列表（智能排序版本）
    /// 
    /// 后端已实现智能排序，返回的职位按以下规则排序：
    /// 1. 相关性(45%) + 匹配度(25%) + 新鲜度(15%) + 质量(15%)
    /// 2. 城市优先级：目标城市 > 远程 > 同地区其他城市
    /// 3. 不跨国推荐
    ///
    func fetchJobs(
        filter: JobSearchFilter,
        page: Int = 1,
        pageSize: Int = 20,
        excludeIds: [Int] = [],
        userIntention: UserIntention? = nil  // 用户求职意向（用于智能排序）
    ) async throws -> JobListResponse {
        var components = URLComponents(string: "\(apiBase)/jobs")!
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "page", value: "\(page)"),
            URLQueryItem(name: "page_size", value: "\(pageSize)"),
            URLQueryItem(name: "days", value: "\(filter.days)")
        ]
        
        if !filter.keyword.isEmpty {
            queryItems.append(URLQueryItem(name: "keyword", value: filter.keyword))
        }
        if let city = filter.city {
            queryItems.append(URLQueryItem(name: "city", value: city))
        }
        if let source = filter.source {
            queryItems.append(URLQueryItem(name: "source", value: source))
        }
        if let salaryMin = filter.salaryMin {
            queryItems.append(URLQueryItem(name: "salary_min", value: "\(salaryMin)"))
        }
        if let salaryMax = filter.salaryMax {
            queryItems.append(URLQueryItem(name: "salary_max", value: "\(salaryMax)"))
        }
        if let isRemote = filter.isRemote {
            queryItems.append(URLQueryItem(name: "is_remote", value: isRemote ? "true" : "false"))
        }
        
        // 添加排除的职位ID列表
        if !excludeIds.isEmpty {
            let excludeIdsStr = excludeIds.map { String($0) }.joined(separator: ",")
            queryItems.append(URLQueryItem(name: "exclude_ids", value: excludeIdsStr))
        }
        
        // 添加用户求职意向参数（用于智能排序）
        if let intention = userIntention {
            if let position = intention.position, !position.isEmpty {
                queryItems.append(URLQueryItem(name: "intention_position", value: position))
            }
            if let cities = intention.workCities, !cities.isEmpty {
                queryItems.append(URLQueryItem(name: "intention_cities", value: cities.joined(separator: ",")))
            }
            if let salaryMin = intention.salaryMin, salaryMin > 0 {
                queryItems.append(URLQueryItem(name: "intention_salary_min", value: "\(salaryMin)"))
            }
            if let salaryMax = intention.salaryMax, salaryMax > 0 {
                queryItems.append(URLQueryItem(name: "intention_salary_max", value: "\(salaryMax)"))
            }
            if let experience = intention.experience, !experience.isEmpty {
                queryItems.append(URLQueryItem(name: "intention_experience", value: experience))
            }
            if let jobType = intention.jobType, !jobType.isEmpty {
                queryItems.append(URLQueryItem(name: "intention_job_type", value: jobType))
            }
        }
        
        components.queryItems = queryItems
        
        guard let url = components.url else {
            throw JobListingError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 15
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw JobListingError.networkError
        }
        
        if httpResponse.statusCode != 200 {
            throw JobListingError.serverError("服务器错误: \(httpResponse.statusCode)")
        }
        
        return try makeDecoder().decode(JobListResponse.self, from: data)
    }
    
    // MARK: - 获取职位详情
    func fetchJobDetail(id: Int) async throws -> JobListingDetail {
        let url = URL(string: "\(apiBase)/jobs/\(id)")!
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 15
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw JobListingError.networkError
        }
        
        if httpResponse.statusCode == 404 {
            throw JobListingError.notFound
        }
        
        if httpResponse.statusCode != 200 {
            throw JobListingError.serverError("服务器错误: \(httpResponse.statusCode)")
        }
        
        // 调试：打印原始 JSON 响应
        if let jsonString = String(data: data, encoding: .utf8) {
            print("=== API 响应 (职位详情) ===")
            print("URL: \(url)")
            print("Status: \(httpResponse.statusCode)")
            // 只打印联系方式相关字段
            if let jsonData = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                print("--- 联系方式字段 ---")
                print("contact_email: \(jsonData["contact_email"] ?? "null")")
                print("contact_phone: \(jsonData["contact_phone"] ?? "null")")
                print("contact_wechat: \(jsonData["contact_wechat"] ?? "null")")
                print("application_url: \(jsonData["application_url"] ?? "null")")
                print("company_address: \(jsonData["company_address"] ?? "null")")
            }
            print("========================")
        }
        
        let detail = try makeDecoder().decode(JobListingDetail.self, from: data)
        Task {
            try? await AIChatService.shared.recordAgentMemoryEvent(
                eventType: "job_viewed",
                subjectType: "job",
                subjectId: String(detail.id),
                payload: [
                    "job_id": detail.id,
                    "title": detail.title,
                    "company": detail.company,
                    "city": detail.city?.joined(separator: "/") ?? "",
                    "salary_raw": detail.salaryRaw ?? "",
                    "source": detail.source
                ],
                importance: 0.2,
                promote: false
            )
        }
        return detail
    }
    
    // MARK: - 获取城市列表
    func fetchCities() async throws -> CitiesData {
        let url = URL(string: "\(apiBase)/jobs/cities")!
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 10
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw JobListingError.networkError
        }
        
        let result = try JSONDecoder().decode(CitiesResponse.self, from: data)
        
        let citiesData = CitiesData(
            hotCities: result.hotCities ?? [],
            availableCities: result.availableCities ?? result.cities
        )
        
        await MainActor.run {
            self.cities = citiesData.availableCities
            self.hotCities = citiesData.hotCities
        }
        
        return citiesData
    }
    
    // MARK: - 搜索联想 / 纠错建议
    func fetchSuggestions(query: String, limit: Int = 8) async throws -> JobSuggestResponse {
        var components = URLComponents(string: "\(apiBase)/jobs/suggest")!
        components.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "limit", value: "\(limit)")
        ]

        guard let url = components.url else {
            throw JobListingError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 10

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw JobListingError.networkError
        }

        return try makeDecoder().decode(JobSuggestResponse.self, from: data)
    }

    // MARK: - 检查城市职位
    func checkCityJobs(city: String, days: Int = 30) async throws -> CityJobsInfo {
        let encodedCity = city.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? city
        let url = URL(string: "\(apiBase)/jobs/city-check/\(encodedCity)?days=\(days)")!
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 10
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw JobListingError.networkError
        }
        
        return try JSONDecoder().decode(CityJobsInfo.self, from: data)
    }
    
    // MARK: - 获取来源列表
    func fetchSources() async throws -> [String] {
        let url = URL(string: "\(apiBase)/jobs/sources")!
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 10
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw JobListingError.networkError
        }
        
        struct SourcesResponse: Codable {
            let sources: [String]
        }
        
        let result = try JSONDecoder().decode(SourcesResponse.self, from: data)
        
        await MainActor.run {
            self.sources = result.sources
        }
        
        return result.sources
    }
    
    // MARK: - 记录申请点击
    func trackApplyClick(jobId: Int) async throws -> String {
        let url = URL(string: "\(apiBase)/jobs/\(jobId)/apply-click")!
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 10
        let clientEventId = "ios-apply-click:\(jobId):\(UUID().uuidString)"
        UserIdentityManager.shared.addAuthHeaders(to: &request)
        request.setValue(clientEventId, forHTTPHeaderField: "X-Client-Event-Id")
        request.setValue("ios-job-listing", forHTTPHeaderField: "X-Memory-Session-Id")
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw JobListingError.networkError
        }
        
        struct ApplyResponse: Codable {
            let success: Bool
            let redirectUrl: String
            
            enum CodingKeys: String, CodingKey {
                case success
                case redirectUrl = "redirect_url"
            }
        }
        
        let result = try JSONDecoder().decode(ApplyResponse.self, from: data)
        return result.redirectUrl
    }
}

// MARK: - User Intention (用于智能排序)
/// 用户求职意向 - 传递给后端用于智能排序
struct UserIntention {
    var position: String?       // 目标岗位
    var workCities: [String]?   // 目标城市列表
    var salaryMin: Int?         // 期望最低月薪
    var salaryMax: Int?         // 期望最高月薪
    var experience: String?     // 工作经验
    var jobType: String?        // 工作类型: full_time, part_time, freelance
    
    /// 从 JobIntention 创建
    init(from intention: JobIntention?) {
        guard let intention = intention else { return }
        self.position = intention.position
        self.workCities = intention.workCities
        self.salaryMin = intention.salaryRange.min * 1000  // 转换为元
        self.salaryMax = intention.salaryRange.max * 1000
        self.experience = intention.experience.rawValue
        self.jobType = intention.jobType.rawValue
    }
    
    init(position: String? = nil, workCities: [String]? = nil, salaryMin: Int? = nil, salaryMax: Int? = nil, experience: String? = nil, jobType: String? = nil) {
        self.position = position
        self.workCities = workCities
        self.salaryMin = salaryMin
        self.salaryMax = salaryMax
        self.experience = experience
        self.jobType = jobType
    }
    
    /// 是否有任何内容
    var hasAnyContent: Bool {
        (position != nil && !position!.isEmpty) ||
        (workCities != nil && !workCities!.isEmpty) ||
        (salaryMin != nil && salaryMin! > 0) ||
        (salaryMax != nil && salaryMax! > 0)
    }
}

// MARK: - Cities Response
/// 城市列表 API 响应
struct CitiesResponse: Codable {
    let hotCities: [String]?
    let availableCities: [String]?
    let cities: [String]
    
    enum CodingKeys: String, CodingKey {
        case hotCities = "hot_cities"
        case availableCities = "available_cities"
        case cities
    }
}

/// 城市数据
struct CitiesData {
    let hotCities: [String]
    let availableCities: [String]
}

/// 城市职位检查结果
struct CityJobsInfo: Codable {
    let city: String
    let normalizedCity: String
    let jobCount: Int
    let hasJobs: Bool
    let nearbyCities: [NearbyCityInfo]?
    let remoteCount: Int?
    
    enum CodingKeys: String, CodingKey {
        case city
        case normalizedCity = "normalized_city"
        case jobCount = "job_count"
        case hasJobs = "has_jobs"
        case nearbyCities = "nearby_cities"
        case remoteCount = "remote_count"
    }
}

struct NearbyCityInfo: Codable {
    let city: String
    let jobCount: Int
    
    enum CodingKeys: String, CodingKey {
        case city
        case jobCount = "job_count"
    }
}

// MARK: - Error Types
enum JobListingError: LocalizedError {
    case invalidURL
    case networkError
    case notFound
    case serverError(String)
    
    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "无效的请求地址"
        case .networkError:
            return "网络连接失败，请检查网络设置"
        case .notFound:
            return "职位不存在或已下架"
        case .serverError(let message):
            return message
        }
    }
}
