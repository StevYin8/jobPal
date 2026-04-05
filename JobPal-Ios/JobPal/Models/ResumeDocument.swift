import Foundation

// MARK: - ResumeDocument
/// 结构化简历文档，支持模板化编辑、建议补充项、导出历史
struct ResumeDocument: Identifiable, Codable {
    var id = UUID()
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    
    /// 基础信息（关联到 ResumeInfo）
    var resumeInfoId: UUID?
    
    /// 当前使用的模板
    var currentTemplate: ResumeTemplate = .professional
    
    /// 各模块内容
    var sections: ResumeSections = ResumeSections()
    
    /// 建议补充项列表
    var suggestedItems: [SuggestedItem] = []
    
    /// 导出历史
    var exportHistory: [ExportRecord] = []

    /// 多轮优化与审稿历史
    var revisionHistory: [ResumeRevisionRecord] = []

    /// 最新 AI 审稿结果
    var reviewerReport: ResumeReviewerReport?
    
    /// 文档版本（用于追踪编辑）
    var version: Int = 1
    
    /// 是否有未导出的更改
    var hasUnexportedChanges: Bool = false
    
    mutating func touch() {
        updatedAt = Date()
        hasUnexportedChanges = true
        if var reviewerReport {
            reviewerReport.status = .stale
            reviewerReport.reviewedAt = Date()
            self.reviewerReport = reviewerReport
        }
    }

    mutating func addRevision(_ record: ResumeRevisionRecord) {
        revisionHistory.insert(record, at: 0)
    }

    mutating func setReviewerReport(_ report: ResumeReviewerReport) {
        reviewerReport = report
    }
}

// MARK: - Resume Revision / Reviewer
struct ResumeRevisionRecord: Identifiable, Codable {
    var id = UUID()
    var createdAt: Date = Date()
    var stage: ResumeRevisionStage
    var title: String
    var instruction: String
    var summary: String
    var qualityScore: Int?
}

enum ResumeRevisionStage: String, Codable {
    case generate = "生成"
    case tune = "微调"
    case review = "审稿"

    var displayName: String { rawValue }
}

struct ResumeReviewerReport: Codable {
    var reviewedAt: Date = Date()
    var status: ResumeReviewerStatus
    var score: Int
    var summary: String
    var strengths: [String]
    var mustFix: [String]
    var suggestions: [String]
}

enum ResumeReviewerStatus: String, Codable {
    case passed = "通过"
    case needsRevision = "需修改"
    case stale = "待复审"

    var displayName: String { rawValue }

    var colorToken: String {
        switch self {
        case .passed: return "green"
        case .needsRevision: return "orange"
        case .stale: return "gray"
        }
    }

    var isApprovedForOutput: Bool {
        self == .passed
    }
}

// MARK: - ResumeSections
/// 简历各模块
struct ResumeSections: Codable {
    // 基本信息
    var basicInfo: BasicInfoSection = BasicInfoSection()
    
    // 教育背景
    var education: EducationSection = EducationSection()
    
    // 工作经历
    var workExperience: WorkExperienceSection = WorkExperienceSection()
    
    // 项目经历
    var projects: ProjectsSection = ProjectsSection()
    
    // 技能证书
    var skills: SkillsSection = SkillsSection()
    
    // 自我评价
    var summary: SummarySection = SummarySection()
    
    /// 获取所有非空模块的名称
    var nonEmptySectionNames: [String] {
        var names: [String] = []
        if !basicInfo.isEmpty { names.append("基本信息") }
        if !education.isEmpty { names.append("教育背景") }
        if !workExperience.isEmpty { names.append("工作经历") }
        if !projects.isEmpty { names.append("项目经历") }
        if !skills.isEmpty { names.append("技能证书") }
        if !summary.isEmpty { names.append("自我评价") }
        return names
    }
}

// MARK: - Section Protocols
protocol ResumeSection: Codable {
    var isEmpty: Bool { get }
}

// MARK: - Basic Info Section
struct BasicInfoSection: ResumeSection {
    var name: String = ""
    var email: String = ""
    var phone: String = ""
    var location: String = ""
    var linkedIn: String = ""
    var github: String = ""
    var website: String = ""
    
    var isEmpty: Bool {
        name.isEmpty && email.isEmpty && phone.isEmpty && location.isEmpty
    }
}

// MARK: - Education Section
struct EducationSection: ResumeSection {
    var items: [EducationItem] = []
    
    var isEmpty: Bool { items.isEmpty }
}

struct EducationItem: Identifiable, Codable {
    var id = UUID()
    var school: String = ""
    var degree: String = ""
    var major: String = ""
    var startDate: Date = Date()
    var endDate: Date? = nil
    var gpa: String = ""
    var honors: [String] = []
    var description: String = ""
    
    var isEditing: Bool = false
}

// MARK: - Work Experience Section
struct WorkExperienceSection: ResumeSection {
    var items: [WorkExperienceItem] = []
    
    var isEmpty: Bool { items.isEmpty }
}

struct WorkExperienceItem: Identifiable, Codable {
    var id = UUID()
    var company: String = ""
    var position: String = ""
    var startDate: Date = Date()
    var endDate: Date? = nil
    var isCurrent: Bool = false
    var description: String = ""
    var achievements: [String] = []
    
    var isEditing: Bool = false
}

// MARK: - Projects Section
struct ProjectsSection: ResumeSection {
    var items: [ResumeProjectEntry] = []
    
    var isEmpty: Bool { items.isEmpty }
}

struct ResumeProjectEntry: Identifiable, Codable {
    var id = UUID()
    var name: String = ""
    var role: String = ""
    var description: String = ""
    var technologies: [String] = []
    var startDate: Date = Date()
    var endDate: Date? = nil
    var highlights: [String] = []
    
    var isEditing: Bool = false
}

// MARK: - Skills Section
struct SkillsSection: ResumeSection {
    var technicalSkills: [SkillCategory] = []
    var languages: [String] = []
    var certifications: [Certification] = []
    
    var isEmpty: Bool {
        technicalSkills.isEmpty && languages.isEmpty && certifications.isEmpty
    }
}

struct SkillCategory: Codable {
    var name: String = ""
    var skills: [String] = []
}

struct Certification: Identifiable, Codable {
    var id = UUID()
    var name: String = ""
    var issuer: String = ""
    var date: Date? = nil
    var credentialId: String = ""
}

// MARK: - Summary Section
struct SummarySection: ResumeSection {
    var content: String = ""
    var highlights: [String] = []
    
    var isEmpty: Bool { content.isEmpty && highlights.isEmpty }
}
