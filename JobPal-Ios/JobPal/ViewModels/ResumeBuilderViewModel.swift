//
//  ResumeBuilderViewModel.swift
//  JobPal
//
//  ViewModel for resume building and optimization functionality
//

import Foundation
import SwiftUI
import Combine

@MainActor
class ResumeBuilderViewModel: ObservableObject {
    
    // MARK: - Published Properties
    
    @Published var resumeInfo = ResumeInfo()
    @Published var isLoading = false
    @Published var isGenerating = false
    @Published var errorMessage: String?
    @Published var generatedResumeURL: URL?
    @Published var optimizedContent: String?
    @Published var showPreview = false
    @Published var mode: ResumeBuilderMode = .create
    @Published var selectedResume: Resume?
    
    // MARK: - Private Properties
    
    private let aiService = AIService.shared
    private let dataManager: DataManager
    private var cancellables = Set<AnyCancellable>()
    
    // MARK: - Initialization
    
    init(dataManager: DataManager, mode: ResumeBuilderMode = .create, selectedResume: Resume? = nil) {
        self.dataManager = dataManager
        self.mode = mode
        self.selectedResume = selectedResume
        
        // 如果是优化模式且有选中的简历，预填充基本信息
        if mode == .optimize, let resume = selectedResume {
            setupInitialData(from: resume)
        }
    }
    
    // MARK: - Public Methods
    
    /// Generate or optimize resume based on current mode
    func generateResume() async {
        guard !isLoading else { return }
        
        isLoading = true
        errorMessage = nil
        
        do {
            switch mode {
            case .create:
                try await generateNewResume()
            case .optimize:
                try await optimizeExistingResume()
            }
        } catch {
            errorMessage = error.localizedDescription
            print("❌ Resume generation failed: \(error)")
        }
        
        isLoading = false
    }
    
    /// Save the generated resume to resume management
    func saveGeneratedResume() {
        guard let fileURL = generatedResumeURL else { return }
        
        let newResume = Resume(
            name: resumeInfo.basicInfo.name.isEmpty ? "AI生成简历" : "\(resumeInfo.basicInfo.name)的简历",
            lastUpdated: Date(),
            fileType: "PDF",
            fileSize: PDFExportService.shared.getFileSize(at: fileURL),
            fileURL: fileURL
        )
        
        dataManager.addResume(newResume)
    }
    
    /// Clear all form data
    func clearFormData() {
        resumeInfo = ResumeInfo()
        optimizedContent = nil
        generatedResumeURL = nil
        errorMessage = nil
    }
    
    // MARK: - Private Methods
    
    private func setupInitialData(from resume: Resume) {
        // 从现有简历中提取基本信息（如果可能）
        // 这里可以扩展为从简历文本中解析信息
        if let fileURL = resume.fileURL {
            let extractedText = ResumeTextExtractor.shared.extractText(from: resume)
            if let text = extractedText {
                // 可以在这里添加文本解析逻辑来预填充表单
                // 目前先保持空表单，让用户手动输入
                print("📄 Extracted text from resume: \(text.prefix(100))...")
            }
        }
    }
    
    private func generateNewResume() async throws {
        // 构建简历内容
        let resumeContent = buildResumeContent()
        
        // 生成 PDF
        isGenerating = true
        defer { isGenerating = false }
        
        guard let pdfURL = ResumePDFService.shared.generatePDF(from: resumeContent, title: resumeInfo.basicInfo.name) else {
            throw ResumeBuilderError.pdfGenerationFailed
        }
        
        generatedResumeURL = pdfURL
        showPreview = true
    }
    
    private func optimizeExistingResume() async throws {
        guard let resume = selectedResume else {
            throw ResumeBuilderError.invalidResume
        }
        
        // 提取现有简历文本
        guard let resumeText = ResumeTextExtractor.shared.extractText(from: resume) else {
            throw ResumeBuilderError.resumeExtractionFailed
        }
        
        // 准备求职意向信息
        let targetJobTitle = resumeInfo.jobIntention.position
        let targetJdText = resumeInfo.jobIntention.description
        
        // 调用 AI 优化服务
        isGenerating = true
        defer { isGenerating = false }
        
        let response = try await aiService.optimizeResume(
            resumeText: resumeText,
            targetJobTitle: targetJobTitle.isEmpty ? nil : targetJobTitle,
            targetJdText: targetJdText.isEmpty ? nil : targetJdText,
            language: LanguageManager.shared.currentLanguage == .chinese ? "zh" : "en"
        )
        
        optimizedContent = response.optimizedResume?.optimizedContent
        
        // 使用优化后的内容生成 PDF
        if let optimizedContent = response.optimizedResume?.optimizedContent {
            guard let pdfURL = ResumePDFService.shared.generatePDF(from: optimizedContent, title: "优化版-\(resume.name)") else {
                throw ResumeBuilderError.pdfGenerationFailed
            }
            generatedResumeURL = pdfURL
            showPreview = true
        }
    }
    
    private func buildResumeContent() -> String {
        var content = ""
        
        // 基本信息
        if !resumeInfo.basicInfo.name.isEmpty {
            content += "# \(resumeInfo.basicInfo.name)\n\n"
        }
        
        if !resumeInfo.basicInfo.headline.isEmpty {
            content += "## \(resumeInfo.basicInfo.headline)\n\n"
        }
        
        var contactInfo = [String]()
        if !resumeInfo.basicInfo.phone.isEmpty {
            contactInfo.append("📱 \(resumeInfo.basicInfo.phone)")
        }
        if !resumeInfo.basicInfo.email.isEmpty {
            contactInfo.append("📧 \(resumeInfo.basicInfo.email)")
        }
        if !resumeInfo.basicInfo.location.isEmpty {
            contactInfo.append("📍 \(resumeInfo.basicInfo.location)")
        }
        if !resumeInfo.basicInfo.linkedin.isEmpty {
            contactInfo.append("🔗 \(resumeInfo.basicInfo.linkedin)")
        }
        if !resumeInfo.basicInfo.github.isEmpty {
            contactInfo.append("💻 \(resumeInfo.basicInfo.github)")
        }
        
        if !contactInfo.isEmpty {
            content += "\(contactInfo.joined(separator: " | "))\n\n"
        }
        
        // 求职意向
        if !resumeInfo.jobIntention.position.isEmpty || !resumeInfo.jobIntention.description.isEmpty {
            content += "## 求职意向\n\n"
            if !resumeInfo.jobIntention.position.isEmpty {
                content += "- **期望职位**: \(resumeInfo.jobIntention.position)\n"
            }
            if !resumeInfo.jobIntention.cities.isEmpty {
                content += "- **工作城市**: \(resumeInfo.jobIntention.cities.joined(separator: "、"))\n"
            }
            if !resumeInfo.jobIntention.salaryRange.isEmpty {
                content += "- **期望薪资**: \(resumeInfo.jobIntention.salaryRange)\n"
            }
            if !resumeInfo.jobIntention.industries.isEmpty {
                content += "- **期望行业**: \(resumeInfo.jobIntention.industries.joined(separator: "、"))\n"
            }
            if !resumeInfo.jobIntention.description.isEmpty {
                content += "- **职位描述**: \(resumeInfo.jobIntention.description)\n"
            }
            content += "\n"
        }
        
        // 教育经历
        if !resumeInfo.education.isEmpty {
            content += "## 教育经历\n\n"
            for edu in resumeInfo.education {
                content += "- **\(edu.school)** (\(edu.startDate.formatted(.dateTime.year().month())) - \(edu.isCurrent ? "至今" : edu.endDate.formatted(.dateTime.year().month())))\n"
                content += "  - \(edu.degree) · \(edu.major)\n"
                if !edu.description.isEmpty {
                    content += "  - \(edu.description)\n"
                }
                content += "\n"
            }
        }
        
        // 工作经历
        if !resumeInfo.experience.isEmpty {
            content += "## 工作经历\n\n"
            for exp in resumeInfo.experience {
                content += "- **\(exp.company)** · \(exp.position) (\(exp.startDate.formatted(.dateTime.year().month())) - \(exp.isCurrent ? "至今" : exp.endDate.formatted(.dateTime.year().month())))\n"
                if !exp.description.isEmpty {
                    content += "  \(exp.description)\n"
                }
                if !exp.achievements.isEmpty {
                    content += "  **主要成就**:\n"
                    for achievement in exp.achievements {
                        content += "  - \(achievement)\n"
                    }
                }
                content += "\n"
            }
        }
        
        // 项目经历
        if !resumeInfo.projects.isEmpty {
            content += "## 项目经历\n\n"
            for project in resumeInfo.projects {
                content += "- **\(project.name)** (\(project.startDate.formatted(.dateTime.year().month())) - \(project.isCurrent ? "至今" : project.endDate.formatted(.dateTime.year().month())))\n"
                if !project.role.isEmpty {
                    content += "  - 担任角色: \(project.role)\n"
                }
                if !project.description.isEmpty {
                    content += "  - \(project.description)\n"
                }
                if !project.techStack.isEmpty {
                    content += "  - 技术栈: \(project.techStack.joined(separator: "、"))\n"
                }
                if !project.highlights.isEmpty {
                    content += "  **项目亮点**:\n"
                    for highlight in project.highlights {
                        content += "  - \(highlight)\n"
                    }
                }
                if !project.link.isEmpty {
                    content += "  - [项目链接](\(project.link))\n"
                }
                content += "\n"
            }
        }
        
        // 专业技能
        if !resumeInfo.skills.isEmpty {
            content += "## 专业技能\n\n"
            var skillCategories: [String: [String]] = [:]
            
            for skill in resumeInfo.skills {
                let category = skill.category.isEmpty ? "其他" : skill.category
                if skillCategories[category] == nil {
                    skillCategories[category] = []
                }
                skillCategories[category]?.append("\(skill.name) (\(skill.level.rawValue))")
            }
            
            for (category, skills) in skillCategories {
                content += "### \(category)\n"
                for skill in skills {
                    content += "- \(skill)\n"
                }
                content += "\n"
            }
        }
        
        // 自我评价
        if !resumeInfo.selfAssessment.isEmpty {
            content += "## 自我评价\n\n"
            content += "\(resumeInfo.selfAssessment)\n\n"
        }
        
        return content
    }
}

// MARK: - Resume Builder Mode

enum ResumeBuilderMode: String, CaseIterable {
    case create = "create"
    case optimize = "optimize"
    
    var title: String {
        switch self {
        case .create:
            return "从头制作简历"
        case .optimize:
            return "优化现有简历"
        }
    }
    
    var description: String {
        switch self {
        case .create:
            return "根据您的个人信息和求职意向，AI 将为您生成一份全新的简历"
        case .optimize:
            return "基于您现有的简历和目标职位，AI 将为您优化简历内容"
        }
    }
}

// MARK: - Resume Builder Errors

enum ResumeBuilderError: LocalizedError {
    case invalidResume
    case resumeExtractionFailed
    case pdfGenerationFailed
    
    var errorDescription: String? {
        switch self {
        case .invalidResume:
            return "无效的简历数据"
        case .resumeExtractionFailed:
            return "无法从现有简历中提取文本内容"
        case .pdfGenerationFailed:
            return "PDF 生成失败，请重试"
        }
    }
}