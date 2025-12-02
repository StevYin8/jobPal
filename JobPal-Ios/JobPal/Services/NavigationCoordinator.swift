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
    
    /// Generate the initial prompt for AI chat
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
        
        if let description = job.description, !description.isEmpty {
            prompt += "\n\n【职位描述】\n\(description.prefix(1500))"
        }
        
        prompt += "\n\n【简历内容】（\(resumeName)）\n\(resumeText.prefix(2000))"
        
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
    @Published var selectedTab: Int = 0
    
    /// Pending JD match context to be processed by AI chat
    @Published var pendingJDMatchContext: JDMatchContext?
    
    /// Flag to indicate AI chat should process pending context
    @Published var shouldProcessJDMatch: Bool = false
    
    private init() {}
    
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
        
        // Switch to AI tab (index 2)
        DispatchQueue.main.async {
            self.selectedTab = 2
        }
    }
    
    /// Clear pending context after processing
    func clearPendingContext() {
        pendingJDMatchContext = nil
        shouldProcessJDMatch = false
    }
}
