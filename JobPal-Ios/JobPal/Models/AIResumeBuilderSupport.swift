import Foundation

struct AIResumeSectionTitles: Codable, Equatable {
    var summary: String = "个人简介"
    var projects: String = "项目经历"
    var skills: String = "核心技能"
}

struct AIEditableResumeProject: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var content: String

    init(id: UUID = UUID(), title: String = "", content: String = "") {
        self.id = id
        self.title = title
        self.content = content
    }
}

struct AIResumeEditableDraft: Equatable {
    var sectionTitles: AIResumeSectionTitles = .init()
    var summary: String = ""
    var projects: [AIEditableResumeProject] = []
    var skillsText: String = ""
    var rawMarkdown: String? = nil

    init() {}

    init(optimized: OptimizedResume?) {
        guard let optimized else { return }
        self.summary = optimized.summary ?? ""
        self.projects = (optimized.projects ?? []).map {
            AIEditableResumeProject(title: $0.title, content: $0.content)
        }
        self.skillsText = (optimized.skills ?? []).joined(separator: "、")
        self.rawMarkdown = optimized.rawMarkdown
    }

    var skills: [String] {
        skillsText
            .replacingOccurrences(of: "、", with: ",")
            .replacingOccurrences(of: "\n", with: ",")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    var hasStructuredContent: Bool {
        !summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        !projects.isEmpty ||
        !skills.isEmpty
    }

    func toOptimizedResume() -> OptimizedResume {
        OptimizedResume(
            summary: summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : summary.trimmingCharacters(in: .whitespacesAndNewlines),
            projects: projects.compactMap { item in
                let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
                let content = item.content.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !title.isEmpty || !content.isEmpty else { return nil }
                return ProjectItem(
                    title: title.isEmpty ? "项目经历" : title,
                    content: content
                )
            },
            skills: skills.isEmpty ? nil : skills,
            rawMarkdown: rawMarkdown
        )
    }
}

struct AIResumeModePolicy {
    static func mode(hasSelectedResume: Bool) -> AIResumeBuilderView.EntryMode {
        hasSelectedResume ? .optimizeExisting : .createFromProfile
    }

    static func statusText(for mode: AIResumeBuilderView.EntryMode) -> String {
        switch mode {
        case .optimizeExisting:
            return "将基于所选简历进行优化"
        case .createFromProfile:
            return "将基于职业档案和求职意向新建简历"
        }
    }

    static func actionTitle(for mode: AIResumeBuilderView.EntryMode, hasGeneratedResult: Bool) -> String {
        if hasGeneratedResult {
            return "重新生成简历"
        }

        switch mode {
        case .optimizeExisting:
            return "生成优化简历"
        case .createFromProfile:
            return "生成新简历"
        }
    }
}
