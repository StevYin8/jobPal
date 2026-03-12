import Foundation

// MARK: - SuggestedItem
/// 建议补充项（AI 生成的内容建议）
struct SuggestedItem: Identifiable, Codable {
    var id = UUID()
    var createdAt: Date = Date()
    
    /// 所属模块
    var section: SuggestedSection
    
    /// 建议类型
    var type: SuggestedType
    
    /// 建议内容
    var content: String
    
    /// AI 生成的原因说明
    var reason: String
    
    /// 当前状态
    var status: SuggestedStatus = .pending
    
    /// 用户编辑后的内容（如果有的话）
    var editedContent: String? = nil
    
    /// 关联的已有条目 ID（如：补充某个工作经历的某项成就）
    var relatedItemId: UUID? = nil
    
    /// 目标岗位（用于生成针对性建议）
    var targetPosition: String? = nil
}

// MARK: - SuggestedSection
/// 建议所属模块
enum SuggestedSection: String, Codable, CaseIterable {
    case basicInfo = "基本信息"
    case education = "教育背景"
    case workExperience = "工作经历"
    case projects = "项目经历"
    case skills = "技能证书"
    case summary = "自我评价"
    
    var displayName: String { rawValue }
}

// MARK: - SuggestedType
/// 建议类型
enum SuggestedType: String, Codable {
    case add = "新增"
    case improve = "优化"
    case complete = "补全"
    case highlight = "强调"
    
    var displayName: String { rawValue }
    
    var icon: String {
        switch self {
        case .add: return "plus.circle"
        case .improve: return "wand.and.stars"
        case .complete: return "checkmark.circle"
        case .highlight: return "star.circle"
        }
    }
}

// MARK: - SuggestedStatus
/// 建议状态（核心状态机）
enum SuggestedStatus: String, Codable {
    /// 待处理 - 初始状态，用户还未决定
    case pending = "待处理"
    
    /// 已接受 - 用户直接接受建议
    case accepted = "已接受"
    
    /// 编辑后接受 - 用户修改了建议内容后接受
    case editedThenAccepted = "编辑后接受"
    
    /// 已拒绝 - 用户拒绝此建议
    case rejected = "已拒绝"
    
    var displayName: String { rawValue }
    
    var icon: String {
        switch self {
        case .pending: return "clock"
        case .accepted: return "checkmark.circle.fill"
        case .editedThenAccepted: return "pencil.circle.fill"
        case .rejected: return "xmark.circle.fill"
        }
    }
    
    var color: String {
        switch self {
        case .pending: return "orange"
        case .accepted: return "green"
        case .editedThenAccepted: return "blue"
        case .rejected: return "red"
        }
    }
    
    /// 是否是最终状态
    var isFinal: Bool {
        switch self {
        case .pending: return false
        case .accepted, .editedThenAccepted, .rejected: return true
        }
    }
    
    /// 是否被采纳（用于统计）
    var isAdopted: Bool {
        switch self {
        case .accepted, .editedThenAccepted: return true
        case .pending, .rejected: return false
        }
    }
}

// MARK: - SuggestedItem Extensions
extension SuggestedItem {
    /// 接受建议
    mutating func accept() {
        guard !status.isFinal else { return }
        status = .accepted
    }
    
    /// 编辑后接受
    mutating func acceptWithEdit(_ newContent: String) {
        guard !status.isFinal else { return }
        editedContent = newContent
        status = .editedThenAccepted
    }
    
    /// 拒绝建议
    mutating func reject() {
        guard !status.isFinal else { return }
        status = .rejected
    }
    
    /// 获取最终内容（如果是编辑后接受，返回编辑后的内容）
    var finalContent: String {
        editedContent ?? content
    }
}

// MARK: - Suggestion Engine Result
/// AI 建议生成结果
struct SuggestionResult {
    var suggestions: [SuggestedItem]
    var generatedAt: Date = Date()
    var targetPosition: String?
    var analysisSummary: String?
    
    /// 按模块分组
    func groupedBySection() -> [SuggestedSection: [SuggestedItem]] {
        Dictionary(grouping: suggestions, by: { $0.section })
    }
    
    /// 统计信息
    var statistics: SuggestionStatistics {
        SuggestionStatistics(items: suggestions)
    }
}

struct SuggestionStatistics {
    var total: Int
    var pending: Int
    var accepted: Int
    var editedThenAccepted: Int
    var rejected: Int
    var adoptionRate: Double
    
    init(items: [SuggestedItem]) {
        total = items.count
        pending = items.filter { $0.status == .pending }.count
        accepted = items.filter { $0.status == .accepted }.count
        editedThenAccepted = items.filter { $0.status == .editedThenAccepted }.count
        rejected = items.filter { $0.status == .rejected }.count
        
        let finalCount = items.filter { $0.status.isFinal }.count
        let adoptedCount = items.filter { $0.status.isAdopted }.count
        adoptionRate = finalCount > 0 ? Double(adoptedCount) / Double(finalCount) : 0
    }
}