import Foundation

// MARK: - ExportRecord
/// 导出历史记录
struct ExportRecord: Identifiable, Codable {
    var id = UUID()
    var exportedAt: Date = Date()
    
    /// 导出格式
    var format: ExportFormat
    
    /// 使用的模板
    var template: ResumeTemplate
    
    /// 导出文件路径（相对路径）
    var filePath: String?
    
    /// 文件大小
    var fileSize: Int64? = nil
    
    /// 导出时的文档版本
    var documentVersion: Int
    
    /// 导出时的建议补充项统计
    var suggestionStats: SuggestionSnapshot? = nil
    
    /// 用户备注
    var note: String? = nil
    
    /// 是否包含未处理建议补充项（风险控制）
    var hadUnresolvedSuggestions: Bool = false
    
    /// 未处理建议补充项数量
    var unresolvedSuggestionsCount: Int = 0
}

// MARK: - ExportFormat
/// 导出格式
enum ExportFormat: String, Codable, CaseIterable {
    case pdf = "PDF"
    case txt = "TXT"
    case docx = "DOCX"
    case html = "HTML"
    
    var displayName: String { rawValue }
    
    var fileExtension: String {
        switch self {
        case .pdf: return "pdf"
        case .txt: return "txt"
        case .docx: return "docx"
        case .html: return "html"
        }
    }
    
    var icon: String {
        switch self {
        case .pdf: return "doc.richtext"
        case .txt: return "doc.text"
        case .docx: return "doc"
        case .html: return "globe"
        }
    }
}

// MARK: - SuggestionSnapshot
/// 建议补充项快照（用于导出时记录状态）
struct SuggestionSnapshot: Codable {
    var total: Int
    var pending: Int
    var accepted: Int
    var editedThenAccepted: Int
    var rejected: Int
    
    var adoptionRate: Double {
        let finalCount = accepted + editedThenAccepted + rejected
        guard finalCount > 0 else { return 0 }
        return Double(accepted + editedThenAccepted) / Double(finalCount)
    }
    
    init(from items: [SuggestedItem]) {
        total = items.count
        pending = items.filter { $0.status == .pending }.count
        accepted = items.filter { $0.status == .accepted }.count
        editedThenAccepted = items.filter { $0.status == .editedThenAccepted }.count
        rejected = items.filter { $0.status == .rejected }.count
    }
}

// MARK: - ExportManager
/// 导出管理器
class ExportManager {
    static let shared = ExportManager()
    
    private init() {}
    
    /// 创建导出记录
    func createExportRecord(
        format: ExportFormat,
        template: ResumeTemplate,
        documentVersion: Int,
        suggestions: [SuggestedItem],
        filePath: String? = nil,
        fileSize: Int64? = nil,
        note: String? = nil
    ) -> ExportRecord {
        let pendingCount = suggestions.filter { $0.status == .pending }.count
        
        return ExportRecord(
            format: format,
            template: template,
            filePath: filePath,
            fileSize: fileSize,
            documentVersion: documentVersion,
            suggestionStats: SuggestionSnapshot(from: suggestions),
            note: note,
            hadUnresolvedSuggestions: pendingCount > 0,
            unresolvedSuggestionsCount: pendingCount
        )
    }
    
    /// 检查是否允许导出（风险控制）
    /// - Returns: (允许导出, 警告信息)
    func checkExportAllowed(suggestions: [SuggestedItem]) -> (allowed: Bool, warning: String?) {
        let pendingCount = suggestions.filter { $0.status == .pending }.count
        
        if pendingCount > 0 {
            let warning = "您有 \(pendingCount) 条建议补充项尚未处理。导出的简历可能不完整。是否继续导出？"
            return (true, warning) // 允许导出，但需要提醒
        }
        
        return (true, nil)
    }
}

// MARK: - Export History Extensions
extension ResumeDocument {
    /// 添加导出记录
    mutating func addExportRecord(_ record: ExportRecord) {
        exportHistory.append(record)
        hasUnexportedChanges = false
        version += 1
    }
    
    /// 获取最新一次导出记录
    var latestExport: ExportRecord? {
        exportHistory.last
    }
    
    /// 获取指定格式的所有导出记录
    func exports(ofFormat format: ExportFormat) -> [ExportRecord] {
        exportHistory.filter { $0.format == format }
    }
    
    /// 获取指定模板的所有导出记录
    func exports(withTemplate template: ResumeTemplate) -> [ExportRecord] {
        exportHistory.filter { $0.template == template }
    }
    
    /// 导出统计
    var exportStatistics: ExportStatistics {
        ExportStatistics(records: exportHistory)
    }
}

struct ExportStatistics {
    var totalExports: Int
    var byFormat: [ExportFormat: Int]
    var byTemplate: [ResumeTemplate: Int]
    var firstExportDate: Date?
    var lastExportDate: Date?
    
    init(records: [ExportRecord]) {
        totalExports = records.count
        byFormat = Dictionary(grouping: records, by: { $0.format }).mapValues { $0.count }
        byTemplate = Dictionary(grouping: records, by: { $0.template }).mapValues { $0.count }
        firstExportDate = records.map(\.exportedAt).min()
        lastExportDate = records.map(\.exportedAt).max()
    }
}