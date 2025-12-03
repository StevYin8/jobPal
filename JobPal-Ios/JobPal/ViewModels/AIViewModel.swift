import Foundation
import SwiftUI

/// AI 功能的 ViewModel
@MainActor
class AIViewModel: ObservableObject {
    // MARK: - Published Properties
    
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var showError = false
    @Published var showRateLimitAlert = false
    
    // Resume Optimization
    @Published var optimizedResume: OptimizedResume?
    
    // JD Match
    @Published var matchResult: JDMatchResponse?
    
    // JD Parse
    @Published var parsedJD: JDParseResponse?
    
    // Interview Parse
    @Published var parsedInterview: InterviewParseResponse?
    
    // Usage Quota
    @Published var usageQuota: UsageQuotaResponse?
    
    // MARK: - Private Properties
    
    private let aiService = AIService.shared
    
    // MARK: - Resume Optimization
    
    /// 优化简历
    func optimizeResume(
        resumeText: String,
        targetJobTitle: String? = nil,
        targetJdText: String? = nil,
        language: String = "zh",
        tone: String = "professional"
    ) async {
        guard !resumeText.isEmpty else {
            showError(message: "请输入简历内容")
            return
        }
        
        isLoading = true
        errorMessage = nil
        
        do {
            let response = try await aiService.optimizeResume(
                resumeText: resumeText,
                targetJobTitle: targetJobTitle,
                targetJdText: targetJdText,
                language: language,
                tone: tone
            )
            optimizedResume = response.optimizedResume
        } catch let error as AIServiceError {
            handleError(error)
        } catch {
            showError(message: error.localizedDescription)
        }
        
        isLoading = false
    }
    
    // MARK: - JD Match
    
    /// 分析简历与 JD 的匹配度（多模式支持）
    /// - Parameters:
    ///   - resumeText: 简历文本
    ///   - jdText: JD 文本（可选）
    ///   - jdUrl: JD 链接（可选）
    ///   - jobTitle: 职位名称
    ///   - companyName: 公司名称
    ///   - location: 工作地点
    ///   - salary: 薪资范围
    ///   - matchMode: 匹配模式
    func matchJD(
        resumeText: String,
        jdText: String? = nil,
        jdUrl: String? = nil,
        jobTitle: String? = nil,
        companyName: String? = nil,
        location: String? = nil,
        salary: String? = nil,
        matchMode: JDMatchMode = .full
    ) async {
        guard !resumeText.isEmpty else {
            showError(message: "请选择简历")
            return
        }
        
        // 根据模式验证必要参数
        switch matchMode {
        case .full:
            guard let jd = jdText, !jd.isEmpty else {
                showError(message: "职位描述为空")
                return
            }
        case .url:
            guard let url = jdUrl, !url.isEmpty else {
                showError(message: "请提供职位链接")
                return
            }
        case .infer:
            guard let title = jobTitle, !title.isEmpty else {
                showError(message: "请提供职位名称")
                return
            }
        }
        
        isLoading = true
        errorMessage = nil
        
        do {
            let response = try await aiService.matchJD(
                resumeText: resumeText,
                jdText: jdText,
                jdUrl: jdUrl,
                jobTitle: jobTitle,
                companyName: companyName,
                location: location,
                salary: salary,
                matchMode: matchMode
            )
            matchResult = response
        } catch let error as AIServiceError {
            handleError(error)
        } catch {
            showError(message: error.localizedDescription)
        }
        
        isLoading = false
    }
    
    // MARK: - JD Parse
    
    /// 解析 JD 文本
    func parseJD(jdText: String, source: String? = nil) async {
        guard !jdText.isEmpty else {
            showError(message: "请输入职位描述")
            return
        }
        
        isLoading = true
        errorMessage = nil
        
        do {
            let response = try await aiService.parseJD(
                jdText: jdText,
                source: source
            )
            parsedJD = response
        } catch let error as AIServiceError {
            handleError(error)
        } catch {
            showError(message: error.localizedDescription)
        }
        
        isLoading = false
    }
    
    /// 解析 JD URL
    func parseJDFromURL(url: String, source: String? = nil) async {
        guard !url.isEmpty else {
            showError(message: "请输入职位链接")
            return
        }
        
        isLoading = true
        errorMessage = nil
        
        do {
            let response = try await aiService.parseJD(
                jdUrl: url,
                source: source
            )
            parsedJD = response
        } catch let error as AIServiceError {
            handleError(error)
        } catch {
            showError(message: error.localizedDescription)
        }
        
        isLoading = false
    }
    
    // MARK: - Interview Parse
    
    /// 解析面试通知
    func parseInterview(
        rawText: String,
        relatedJobTitle: String? = nil,
        relatedCompanyName: String? = nil
    ) async {
        guard !rawText.isEmpty else {
            showError(message: "请输入面试通知内容")
            return
        }
        
        isLoading = true
        errorMessage = nil
        
        do {
            let response = try await aiService.parseInterview(
                rawText: rawText,
                relatedJobTitle: relatedJobTitle,
                relatedCompanyName: relatedCompanyName
            )
            parsedInterview = response
        } catch let error as AIServiceError {
            handleError(error)
        } catch {
            showError(message: error.localizedDescription)
        }
        
        isLoading = false
    }
    
    // MARK: - Usage Quota
    
    /// 获取使用配额
    func fetchUsageQuota() async {
        do {
            usageQuota = try await aiService.getUsageQuota()
        } catch {
            print("Failed to fetch usage quota: \(error)")
        }
    }
    
    // MARK: - Helpers
    
    /// 清除结果
    func clearResults() {
        optimizedResume = nil
        matchResult = nil
        parsedJD = nil
        parsedInterview = nil
        errorMessage = nil
    }
    
    private func handleError(_ error: AIServiceError) {
        if error.isRateLimitError {
            showRateLimitAlert = true
        } else {
            // 简化错误消息
            var message = error.errorDescription ?? "未知错误"
            if message.contains("链接") || message.contains("URL") || message.contains("抓取") {
                message = "无法获取链接内容，请直接粘贴 JD 文本"
            }
            showError(message: message)
        }
    }
    
    private func showError(message: String) {
        errorMessage = message
        showError = true
    }
}

// MARK: - JD Match Result Helpers

extension JDMatchResponse {
    /// 匹配等级的显示颜色
    var levelColor: Color {
        switch level.lowercased() {
        case "high":
            return .green
        case "medium":
            return .orange
        case "low":
            return .red
        default:
            return .gray
        }
    }
    
    /// 匹配等级的显示文本
    var levelText: String {
        switch level.lowercased() {
        case "high":
            return "匹配度高"
        case "medium":
            return "匹配度一般"
        case "low":
            return "匹配度较低"
        default:
            return level
        }
    }
}
