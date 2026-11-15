//
//  NavigationCoordinator.swift
//  JobPal
//
//  Manages cross-tab navigation and context passing
//

import Foundation
import SwiftUI
import Combine

// MARK: - JD Match Context

/// Context for JD matching analysis passed to AI chat
struct JDMatchContext {
    let job: Job
    let resumeText: String
    let resumeName: String
    
    /// 显示给用户的简短消息（不包含职位详情和简历内容）
    var displayPrompt: String {
        "请帮我分析这份简历「\(resumeName)」与「\(job.companyName) - \(job.position)」职位的匹配度"
    }
    
    /// 生成发送给 AI 的完整 prompt（包含完整职位信息和简历）
    func generatePrompt() -> String {
        var prompt = """
        请帮我分析这份简历与职位的匹配度：

        【职位信息】
        公司：\(job.companyName)
        职位：\(job.position)
        """
        
        if !job.salary.isEmpty {
            prompt += "\n薪资：\(job.salary)"
        }
        
        if let location = job.location, !location.isEmpty {
            prompt += "\n地点：\(location)"
        }
        
        // 分级发送职位信息（不截断）：
        // 1. 优先使用文字版职位描述
        if let description = job.description, !description.isEmpty {
            prompt += "\n\n【职位描述】\n\(description)"
        }
        // 2. 其次提供职位链接（如果有）
        else if let jobUrl = job.jobUrl, !jobUrl.isEmpty {
            prompt += "\n\n【职位链接】\n\(jobUrl)"
            prompt += "\n（请根据职位名称和公司信息推断市场典型要求）"
        }
        // 3. 如果都没有，提示 AI 使用推断模式
        else {
            prompt += "\n\n（没有详细职位描述，请根据职位名称、公司和薪资信息推断市场典型要求进行分析）"
        }
        
        // 发送完整简历内容（不截断）
        prompt += "\n\n【简历内容】（\(resumeName)）\n\(resumeText)"
        
        prompt += """
        
        
        请从以下几个维度分析：
        1. 匹配度评分（0-100分）
        2. 我的优势亮点
        3. 不足之处和差距
        4. 简历优化建议
        5. 是否建议投递及理由
        """
        
        return prompt
    }
}

// MARK: - Navigation Coordinator

/// Coordinates navigation across tabs and passes context
class NavigationCoordinator: ObservableObject {
    static let shared = NavigationCoordinator()
    
    /// Current selected tab index
    @Published var selectedTab: Int {
        didSet {
            let migrated = Self.migratedTab(selectedTab)
            if migrated != selectedTab {
                selectedTab = migrated
            } else {
                UserDefaults.standard.set(selectedTab, forKey: Self.selectedTabKey)
            }
        }
    }
    
    /// Pending JD match context to be processed by AI chat
    @Published var pendingJDMatchContext: JDMatchContext?
    
    /// Flag to indicate AI chat should process pending context
    @Published var shouldProcessJDMatch: Bool = false
    
    private static let selectedTabKey = "jobpal.selectedTab"

    private init() {
        selectedTab = Self.migratedTab(UserDefaults.standard.integer(forKey: Self.selectedTabKey))
    }

    static let mailTab = 5

    static func migratedTab(_ value: Int) -> Int {
        if value == mailTab, TrackerFeatureFlags.emailConnections { return value }
        return [0, 3, 4].contains(value) ? value : 0
    }
    
    // MARK: - Navigation Actions
    
    /// Navigate to AI chat with JD match context
    /// - Parameters:
    ///   - job: The job to analyze
    ///   - resumeText: Extracted resume text
    ///   - resumeName: Resume file name
    func navigateToAIChatWithJDMatch(job: Job, resumeText: String, resumeName: String) {
        let context = JDMatchContext(
            job: job,
            resumeText: resumeText,
            resumeName: resumeName
        )
        
        // Set pending context
        pendingJDMatchContext = context
        shouldProcessJDMatch = true
        
        // AI tab is hidden in tracker mode; keep context for rollback but return home.
        DispatchQueue.main.async {
            self.selectedTab = 0
        }
    }
    
    /// Clear pending context after processing
    func clearPendingContext() {
        pendingJDMatchContext = nil
        shouldProcessJDMatch = false
    }
}
