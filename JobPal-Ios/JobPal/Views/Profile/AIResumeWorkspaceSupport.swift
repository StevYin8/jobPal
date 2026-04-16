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

    struct ProjectSnapshot: Codable {
        let title: String
        let content: String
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
        let context = targetJobTitle ?? sourceResumeName ?? "基于职业档案"
        if let summary, !summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "\(context) · \(summary.trimmingCharacters(in: .whitespacesAndNewlines))"
        }
        return context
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

    func toOptimizedResume() -> OptimizedResume {
        OptimizedResume(
            summary: summary,
            projects: projects.map { ProjectItem(title: $0.title, content: $0.content) },
            skills: skills,
            rawMarkdown: rawMarkdown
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
