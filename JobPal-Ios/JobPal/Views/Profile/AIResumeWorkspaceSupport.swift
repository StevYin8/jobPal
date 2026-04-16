import SwiftUI

struct AIResumeWorkspaceHistoryRecord: Codable, Identifiable {
    enum RecordType: String, Codable {
        case create
        case optimize
    }

    enum Status: String, Codable {
        case processing
        case success
        case failed
    }

    enum EntrySource: String, Codable {
        case managementHome = "management_home"
        case resumeMoreMenu = "resume_more_menu"
        case aiChat = "ai_chat"
        case historyRetry = "history_retry"
        case workspaceHome = "workspace_home"
    }

    enum OptimizationMode: String, Codable {
        case general
        case targeted

        var displayText: String {
            switch self {
            case .general: return "通用优化"
            case .targeted: return "定向优化"
            }
        }
    }

    struct ProjectSnapshot: Codable {
        let title: String
        let content: String
    }

    struct OutputSnapshot: Codable {
        let markdown: String?
        let summary: String?
        let projectHighlights: [String]
        let skillKeywords: [String]
    }

    let id: UUID
    let createdAt: Date
    let updatedAt: Date
    let type: RecordType
    let status: Status
    let sourceResumeId: UUID?
    let sourceResumeName: String?
    let targetJobTitle: String?
    let title: String
    let saveFormat: AIResumeSaveFormat
    let summary: String?
    let projects: [ProjectSnapshot]
    let skills: [String]
    let rawMarkdown: String?
    let templateName: String?
    let instruction: String?
    let inputSummary: String?
    let previewText: String?
    let changeSummary: [String]
    let optimizationMode: OptimizationMode?
    let outputResumeId: UUID?
    let outputResumeName: String?
    let outputSnapshot: OutputSnapshot?
    let isSavedToLibrary: Bool
    let errorMessage: String?
    let entrySource: EntrySource?
    let lastOpenedAt: Date?

    var createdAtText: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: createdAt)
    }

    var tintColor: Color {
        switch type {
        case .create:
            return Color(hex: "0EA5E9")
        case .optimize:
            return Color(hex: "7C3AED")
        }
    }

    var statusTintColor: Color {
        switch status {
        case .processing:
            return Color(hex: "F59E0B")
        case .success:
            return Color(hex: "10B981")
        case .failed:
            return Color(hex: "EF4444")
        }
    }

    var recordSubtitle: String {
        let sourceText = sourceResumeName ?? (type == .create ? "基于职业档案新建" : "来自历史版本继续优化")
        let targetText = targetJobTitle ?? "未指定目标岗位"
        let modeText = optimizationMode?.displayText

        let header = [sourceText, targetText, modeText].compactMap { value in
            guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return value.trimmingCharacters(in: .whitespacesAndNewlines)
        }.joined(separator: " · ")

        if let summary, !summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return header.isEmpty ? summary.trimmingCharacters(in: .whitespacesAndNewlines) : "\(header) · \(summary.trimmingCharacters(in: .whitespacesAndNewlines))"
        }
        if let errorMessage, !errorMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return header.isEmpty ? errorMessage.trimmingCharacters(in: .whitespacesAndNewlines) : "\(header) · \(errorMessage.trimmingCharacters(in: .whitespacesAndNewlines))"
        }
        return header.isEmpty ? "基于职业档案" : header
    }

    var savedBadgeText: String? {
        isSavedToLibrary ? "已保存到简历库" : nil
    }

    var changeSummaryPreview: [String] {
        Array(changeSummary.prefix(3))
    }

    var supportsDirectExport: Bool {
        status == .success && rawMarkdown?.isEmpty == false
    }

    var statusText: String {
        switch status {
        case .processing: return "生成中"
        case .success: return "已完成"
        case .failed: return "失败"
        }
    }

    var typeText: String {
        switch type {
        case .create: return "新建"
        case .optimize: return "优化"
        }
    }

    var exportMarkdown: String? {
        if let rawMarkdown, !rawMarkdown.isEmpty {
            return rawMarkdown
        }
        return outputSnapshot?.markdown
    }

    func toOptimizedResume() -> OptimizedResume {
        OptimizedResume(
            summary: summary ?? outputSnapshot?.summary,
            projects: projects.map { ProjectItem(title: $0.title, content: $0.content) },
            skills: skills.isEmpty ? outputSnapshot?.skillKeywords : skills,
            rawMarkdown: exportMarkdown
        )
    }
}

enum AIResumeHistoryStore {
    static let storageKey = "ai_resume_workspace_history_v1"

    static func load() -> [AIResumeWorkspaceHistoryRecord] {
        guard let data = UserDefaults.standard.data(forKey: storageKey) else { return [] }
        return (try? JSONDecoder().decode([AIResumeWorkspaceHistoryRecord].self, from: data)) ?? []
    }

    static func save(_ records: [AIResumeWorkspaceHistoryRecord]) {
        guard let data = try? JSONEncoder().encode(records) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }

    static func append(_ record: AIResumeWorkspaceHistoryRecord) {
        var records = load()
        records.insert(record, at: 0)
        if records.count > 50 {
            records = Array(records.prefix(50))
        }
        save(records)
    }

    static func delete(at offsets: IndexSet, from records: inout [AIResumeWorkspaceHistoryRecord]) {
        records.remove(atOffsets: offsets)
        save(records)
    }
}
