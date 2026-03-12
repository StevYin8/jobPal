import Foundation
import SwiftUI

// MARK: - API Configuration

struct AIServiceConfig {
    // 生产环境后端地址
    static let baseURL = "http://120.55.96.42:8000/api"
    
    static let timeout: TimeInterval = 60
}

// MARK: - API Error Types

enum AIServiceError: LocalizedError {
    case networkError(Error)
    case invalidResponse
    case serverError(String)
    case rateLimitExceeded(String)
    case permissionDenied(String)
    case invalidInput(String)
    case modelError(String)
    case outputSchemaInvalid(String)
    case outputEmpty(String)
    case outputParseFailed(String)
    case decodingError(Error)
    case unknown
    
    var errorDescription: String? {
        switch self {
        case .networkError(let error):
            return "网络错误: \(error.localizedDescription)"
        case .invalidResponse:
            return "服务器响应无效"
        case .serverError(let message):
            return message
        case .rateLimitExceeded(let message):
            return message
        case .permissionDenied(let message):
            return message
        case .invalidInput(let message):
            return message
        case .modelError(let message):
            return message
        case .outputSchemaInvalid(let message):
            return message
        case .outputEmpty(let message):
            return message
        case .outputParseFailed(let message):
            return message
        case .decodingError(let error):
            return "数据解析错误: \(error.localizedDescription)"
        case .unknown:
            return "未知错误"
        }
    }
    
    var isRateLimitError: Bool {
        if case .rateLimitExceeded = self {
            return true
        }
        return false
    }

    var isPermissionDeniedError: Bool {
        if case .permissionDenied = self {
            return true
        }
        return false
    }
}

// MARK: - API Response Models

struct APIResponse<T: Decodable>: Decodable {
    let success: Bool
    let data: T?
    let error: APIError?
}

struct APIError: Decodable {
    let code: String
    let message: String
}

// MARK: - Resume Optimization Models

struct ResumeOptimizeRequest: Encodable {
    let resumeText: String
    let targetJobTitle: String?
    let targetJdText: String?
    let language: String
    let tone: String
    
    enum CodingKeys: String, CodingKey {
        case resumeText = "resume_text"
        case targetJobTitle = "target_job_title"
        case targetJdText = "target_jd_text"
        case language, tone
    }
}

struct ResumeTemplateOptimizeRequest: Encodable {
    let resumeText: String
    let targetJobTitle: String?
    let template: String
    let language: String
    let tone: String
    
    enum CodingKeys: String, CodingKey {
        case resumeText = "resume_text"
        case targetJobTitle = "target_job_title"
        case template, language, tone
    }
}

struct ResumeSectionTuneRequest: Encodable {
    let sectionKey: String
    let sectionContent: String
    let instruction: String
    let contextText: String?
    let targetJobTitle: String?
    let template: String?
    let language: String
    let tone: String

    enum CodingKeys: String, CodingKey {
        case sectionKey = "section_key"
        case sectionContent = "section_content"
        case instruction
        case contextText = "context_text"
        case targetJobTitle = "target_job_title"
        case template, language, tone
    }
}

struct ResumeOptimizeResponse: Decodable {
    let optimizedResume: OptimizedResume
    
    enum CodingKeys: String, CodingKey {
        case optimizedResume = "optimized_resume"
    }
}

struct OptimizedResume: Decodable {
    let summary: String?
    let projects: [ProjectItem]?
    let skills: [String]?
    let rawMarkdown: String?
    
    enum CodingKeys: String, CodingKey {
        case summary, projects, skills
        case rawMarkdown = "raw_markdown"
    }
}

struct ProjectItem: Decodable {
    let title: String
    let content: String
}

struct ResumeSectionTuneResponse: Decodable {
    let tunedSection: TunedResumeSection

    enum CodingKeys: String, CodingKey {
        case tunedSection = "tuned_section"
    }
}

struct TunedResumeSection: Decodable {
    let sectionKey: String
    let optimizedText: String
    let highlights: [String]

    enum CodingKeys: String, CodingKey {
        case sectionKey = "section_key"
        case optimizedText = "optimized_text"
        case highlights
    }
}

// MARK: - JD Match Models

/// 匹配分析模式
enum JDMatchMode: String, Encodable {
    case full = "full"     // 完整 JD 文本匹配
    case url = "url"       // 通过 URL 获取 JD
    case infer = "infer"   // 根据基本信息推断匹配
}

struct JDMatchRequest: Encodable {
    let resumeText: String
    let jdText: String?
    let jdUrl: String?
    let jobTitle: String?
    let companyName: String?
    let location: String?
    let salary: String?
    let matchMode: JDMatchMode
    let outputLanguage: String
    
    enum CodingKeys: String, CodingKey {
        case resumeText = "resume_text"
        case jdText = "jd_text"
        case jdUrl = "jd_url"
        case jobTitle = "job_title"
        case companyName = "company_name"
        case location
        case salary
        case matchMode = "match_mode"
        case outputLanguage = "output_language"
    }
}

struct JDMatchResponse: Decodable {
    let score: Int
    let level: String
    let highlights: [String]
    let gaps: [String]
    let suggestionsForResume: [String]
    private let _suggestionsForDecision: String
    let summary: String?
    
    enum CodingKeys: String, CodingKey {
        case score, level, highlights, gaps, summary
        case suggestionsForResume = "suggestions_for_resume"
        case _suggestionsForDecision = "suggestions_for_decision"
    }
    
    /// 求职建议（转换为数组以便 UI 展示）
    var suggestionsForDecision: [String] {
        _suggestionsForDecision.isEmpty ? [] : [_suggestionsForDecision]
    }
}

// MARK: - JD Parse Models

struct JDParseRequest: Encodable {
    let jdText: String?
    let jdUrl: String?
    let source: String?
    
    enum CodingKeys: String, CodingKey {
        case jdText = "jd_text"
        case jdUrl = "jd_url"
        case source
    }
}

struct JDParseResponse: Decodable {
    let jobTitle: String?
    let companyName: String?
    let location: String?
    let salaryRange: String?
    let workPlaceType: String?
    let experienceLevel: String?
    let degreeRequirement: String?
    let industry: String?
    let employmentType: String?
    let responsibilities: [String]?
    let requirements: [String]?
    let tags: [String]?
    let rawTextCleaned: String?
    let sourceUrl: String?
    let parsedSuccess: Bool
    
    enum CodingKeys: String, CodingKey {
        case jobTitle = "job_title"
        case companyName = "company_name"
        case location
        case salaryRange = "salary_range"
        case workPlaceType = "work_place_type"
        case experienceLevel = "experience_level"
        case degreeRequirement = "degree_requirement"
        case industry
        case employmentType = "employment_type"
        case responsibilities, requirements, tags
        case rawTextCleaned = "raw_text_cleaned"
        case sourceUrl = "source_url"
        case parsedSuccess = "parsed_success"
    }
}

// MARK: - Interview Parse Models

struct InterviewParseRequest: Encodable {
    let rawText: String
    let relatedJobTitle: String?
    let relatedCompanyName: String?
    let outputLanguage: String
    
    enum CodingKeys: String, CodingKey {
        case rawText = "raw_text"
        case relatedJobTitle = "related_job_title"
        case relatedCompanyName = "related_company_name"
        case outputLanguage = "output_language"
    }
}

struct InterviewParseResponse: Decodable {
    let companyName: String?
    let jobTitle: String?
    let round: String?
    let roundNumber: Int?
    let interviewType: String?
    let startTime: String?
    let endTime: String?
    let timezone: String?
    let location: String?
    let meetingLink: String?
    let contactPerson: String?
    let contactPhone: String?
    let contactEmail: String?
    let notes: String?
    let parsedSuccess: Bool
    
    enum CodingKeys: String, CodingKey {
        case companyName = "company_name"
        case jobTitle = "job_title"
        case round
        case roundNumber = "round_number"
        case interviewType = "interview_type"
        case startTime = "start_time"
        case endTime = "end_time"
        case timezone, location
        case meetingLink = "meeting_link"
        case contactPerson = "contact_person"
        case contactPhone = "contact_phone"
        case contactEmail = "contact_email"
        case notes
        case parsedSuccess = "parsed_success"
    }
}

// MARK: - Usage Quota Models

struct UsageQuotaResponse: Decodable {
    let userId: String
    let date: String
    let callsUsed: Int
    let callsLimit: Int
    let callsRemaining: Int
    let tokensUsed: Int
    let tokensLimit: Int
    let tokensRemaining: Int
    let isPro: Bool
    
    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case date
        case callsUsed = "calls_used"
        case callsLimit = "calls_limit"
        case callsRemaining = "calls_remaining"
        case tokensUsed = "tokens_used"
        case tokensLimit = "tokens_limit"
        case tokensRemaining = "tokens_remaining"
        case isPro = "is_pro"
    }
}

// MARK: - AI Service

class AIService {
    static let shared = AIService()
    
    private let session: URLSession
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder
    
    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = AIServiceConfig.timeout
        config.timeoutIntervalForResource = AIServiceConfig.timeout * 2
        self.session = URLSession(configuration: config)
        
        self.decoder = JSONDecoder()
        self.encoder = JSONEncoder()
    }
    
    // MARK: - Private Helpers
    
    private func createRequest(path: String, method: String = "POST", body: Data? = nil) -> URLRequest {
        let url = URL(string: AIServiceConfig.baseURL + path)!
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        // 使用统一的认证方法：登录后优先使用 Token
        UserIdentityManager.shared.addAuthHeaders(to: &request)
        
        request.httpBody = body
        return request
    }
    
    static func mapAPIError(code: String, message: String) -> AIServiceError {
        switch code {
        case "RATE_LIMIT_EXCEEDED":
            return .rateLimitExceeded(message)
        case "PERMISSION_DENIED":
            return .permissionDenied(message)
        case "INVALID_INPUT":
            return .invalidInput(message)
        case "MODEL_ERROR":
            return .modelError(message)
        case "OUTPUT_SCHEMA_INVALID":
            return .outputSchemaInvalid(message)
        case "OUTPUT_EMPTY":
            return .outputEmpty(message)
        case "OUTPUT_PARSE_FAILED":
            return .outputParseFailed(message)
        default:
            return .serverError(message)
        }
    }

    private func performRequest<T: Decodable>(_ request: URLRequest) async throws -> T {
        do {
            let (data, response) = try await session.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                throw AIServiceError.invalidResponse
            }
            
            // 打印调试信息
            #if DEBUG
            if let jsonString = String(data: data, encoding: .utf8) {
                print("📥 API Response (\(httpResponse.statusCode)): \(jsonString.prefix(500))")
            }
            #endif
            
            // 解析响应
            let apiResponse = try decoder.decode(APIResponse<T>.self, from: data)
            
            if apiResponse.success, let responseData = apiResponse.data {
                return responseData
            } else if let error = apiResponse.error {
                // 处理特定错误码
                throw AIService.mapAPIError(code: error.code, message: error.message)
            } else {
                throw AIServiceError.invalidResponse
            }
            
        } catch let error as AIServiceError {
            throw error
        } catch let error as DecodingError {
            print("❌ Decoding error: \(error)")
            throw AIServiceError.decodingError(error)
        } catch {
            throw AIServiceError.networkError(error)
        }
    }
    
    // MARK: - Public API Methods
    
    /// 优化简历
    func optimizeResume(
        resumeText: String,
        targetJobTitle: String? = nil,
        targetJdText: String? = nil,
        language: String = "zh",
        tone: String = "professional"
    ) async throws -> ResumeOptimizeResponse {
        let requestBody = ResumeOptimizeRequest(
            resumeText: resumeText,
            targetJobTitle: targetJobTitle,
            targetJdText: targetJdText,
            language: language,
            tone: tone
        )
        
        let body = try encoder.encode(requestBody)
        let request = createRequest(path: "/ai/resume/optimize", body: body)
        
        #if DEBUG
        print("📤 Optimizing resume...")
        #endif
        
        return try await performRequest(request)
    }
    
    /// 使用模板优化简历
    /// - Parameters:
    ///   - resumeText: 简历文本
    ///   - targetJobTitle: 目标职位（可选）
    ///   - template: 简历模板类型
    ///   - language: 语言（默认中文）
    ///   - tone: 语调（默认专业）
    /// - Returns: 优化后的简历
    func optimizeResumeWithTemplate(
        resumeText: String,
        targetJobTitle: String? = nil,
        template: String,
        language: String = "zh",
        tone: String = "professional"
    ) async throws -> ResumeOptimizeResponse {
        let requestBody = ResumeTemplateOptimizeRequest(
            resumeText: resumeText,
            targetJobTitle: targetJobTitle,
            template: template,
            language: language,
            tone: tone
        )
        
        let body = try encoder.encode(requestBody)
        let request = createRequest(path: "/ai/resume/optimize-with-template", body: body)
        
        #if DEBUG
        print("📤 Optimizing resume with template: \(template)...")
        #endif
        
        return try await performRequest(request)
    }

    /// 编辑器内 AI 微调单个模块
    func tuneResumeSection(
        sectionKey: String,
        sectionContent: String,
        instruction: String,
        contextText: String? = nil,
        targetJobTitle: String? = nil,
        template: String? = nil,
        language: String = "zh",
        tone: String = "professional"
    ) async throws -> ResumeSectionTuneResponse {
        let requestBody = ResumeSectionTuneRequest(
            sectionKey: sectionKey,
            sectionContent: sectionContent,
            instruction: instruction,
            contextText: contextText,
            targetJobTitle: targetJobTitle,
            template: template,
            language: language,
            tone: tone
        )

        let body = try encoder.encode(requestBody)
        let request = createRequest(path: "/ai/resume/tune-section", body: body)

        #if DEBUG
        print("📤 Tuning resume section: \(sectionKey)...")
        #endif

        return try await performRequest(request)
    }
    
    /// JD 匹配分析
    /// - Parameters:
    ///   - resumeText: 简历文本
    ///   - jdText: JD 文本（可选）
    ///   - jdUrl: JD 链接（可选，用于 URL 模式）
    ///   - jobTitle: 职位名称
    ///   - companyName: 公司名称（用于推断模式）
    ///   - location: 工作地点（用于推断模式）
    ///   - salary: 薪资范围（用于推断模式）
    ///   - matchMode: 匹配模式
    func matchJD(
        resumeText: String,
        jdText: String? = nil,
        jdUrl: String? = nil,
        jobTitle: String? = nil,
        companyName: String? = nil,
        location: String? = nil,
        salary: String? = nil,
        matchMode: JDMatchMode = .full,
        outputLanguage: String = "zh"
    ) async throws -> JDMatchResponse {
        let requestBody = JDMatchRequest(
            resumeText: resumeText,
            jdText: jdText,
            jdUrl: jdUrl,
            jobTitle: jobTitle,
            companyName: companyName,
            location: location,
            salary: salary,
            matchMode: matchMode,
            outputLanguage: outputLanguage
        )
        
        let body = try encoder.encode(requestBody)
        let request = createRequest(path: "/ai/jd/match", body: body)
        
        #if DEBUG
        print("📤 Matching JD (mode: \(matchMode.rawValue))...")
        #endif
        
        return try await performRequest(request)
    }
    
    /// 解析 JD
    func parseJD(
        jdText: String? = nil,
        jdUrl: String? = nil,
        source: String? = nil
    ) async throws -> JDParseResponse {
        let requestBody = JDParseRequest(
            jdText: jdText,
            jdUrl: jdUrl,
            source: source
        )
        
        let body = try encoder.encode(requestBody)
        let request = createRequest(path: "/ai/jd/parse", body: body)
        
        #if DEBUG
        print("📤 Parsing JD...")
        #endif
        
        return try await performRequest(request)
    }
    
    /// 解析面试通知
    func parseInterview(
        rawText: String,
        relatedJobTitle: String? = nil,
        relatedCompanyName: String? = nil,
        outputLanguage: String = "zh"
    ) async throws -> InterviewParseResponse {
        let requestBody = InterviewParseRequest(
            rawText: rawText,
            relatedJobTitle: relatedJobTitle,
            relatedCompanyName: relatedCompanyName,
            outputLanguage: outputLanguage
        )
        
        let body = try encoder.encode(requestBody)
        let request = createRequest(path: "/ai/interview/parse", body: body)
        
        #if DEBUG
        print("📤 Parsing interview notification...")
        #endif
        
        return try await performRequest(request)
    }
    
    /// 获取使用配额
    func getUsageQuota() async throws -> UsageQuotaResponse {
        let request = createRequest(path: "/ai/quota", method: "GET")
        
        #if DEBUG
        print("📤 Getting usage quota...")
        #endif
        
        return try await performRequest(request)
    }
    
    /// 健康检查
    func healthCheck() async -> Bool {
        let request = createRequest(path: "/health", method: "GET")
        
        do {
            let (_, response) = try await session.data(for: request)
            if let httpResponse = response as? HTTPURLResponse {
                return httpResponse.statusCode == 200
            }
        } catch {
            print("❌ Health check failed: \(error)")
        }
        
        return false
    }
}
