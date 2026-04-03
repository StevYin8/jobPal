import Foundation

struct ResumeReviewerService {
    static let shared = ResumeReviewerService()

    private init() {}

    func review(document: ResumeDocument, targetJobTitle: String?) -> ResumeReviewerReport {
        let summary = document.sections.summary.content.trimmingCharacters(in: .whitespacesAndNewlines)
        let workItems = document.sections.workExperience.items
        let projectItems = document.sections.projects.items
        let skillCount = document.sections.skills.technicalSkills.flatMap(\.skills).count
        let pendingCount = document.suggestedItems.filter { $0.status == .pending }.count

        var score = 58
        var strengths: [String] = []
        var mustFix: [String] = []
        var suggestions: [String] = []

        if !summary.isEmpty {
            score += 10
            strengths.append("已生成个人简介，简历开头不再是空白。")
        } else {
            mustFix.append("个人简介为空，招聘方很难快速判断候选人定位。")
        }

        if !workItems.isEmpty {
            score += 12
            strengths.append("已包含工作经历主骨架。")
        } else {
            mustFix.append("缺少工作经历，当前简历不具备基础投递条件。")
        }

        if !projectItems.isEmpty {
            score += 8
            strengths.append("已补入项目经历，可支持能力佐证。")
        } else {
            mustFix.append("缺少项目经历，信息密度偏低。")
        }

        if skillCount > 0 {
            score += min(8, skillCount)
            strengths.append("技能信息已覆盖核心关键词。")
        } else {
            mustFix.append("技能证书为空，ATS 可读性偏弱。")
        }

        let quantifiedHits = quantifiedSignals(in: document)
        if quantifiedHits >= 3 {
            score += 10
            strengths.append("存在较明显的量化结果表达。")
        } else if quantifiedHits > 0 {
            score += 4
            suggestions.append("建议继续补充更多量化结果，如转化率、收入、效率或用户规模。")
        } else {
            mustFix.append("缺少量化结果，业务贡献表达偏虚。")
        }

        if pendingCount == 0 {
            score += 8
            strengths.append("建议项已清空，结构风险较低。")
        } else {
            score -= min(18, pendingCount * 4)
            mustFix.append("还有 \(pendingCount) 条待处理建议，当前不应直接输出给用户。")
        }

        if summary.count < 40, !summary.isEmpty {
            suggestions.append("个人简介偏短，建议再补 1-2 句岗位匹配与优势总结。")
        }

        if let targetJobTitle, !targetJobTitle.isEmpty {
            let haystack = ([summary] + workItems.map(\.description) + projectItems.map(\.description)).joined(separator: "\n").lowercased()
            if haystack.contains(targetJobTitle.lowercased()) {
                score += 4
                strengths.append("内容中已体现目标岗位“\(targetJobTitle)”相关表达。")
            } else {
                suggestions.append("建议在摘要或项目中补充与目标岗位“\(targetJobTitle)”直接对应的关键词。")
            }
        }

        score = max(0, min(100, score))
        let status: ResumeReviewerStatus = mustFix.isEmpty && score >= 75 ? .passed : .needsRevision
        let summaryText: String
        switch status {
        case .passed:
            summaryText = "AI reviewer 已通过：当前结构完整度和投递可用性达标，可以输出给用户。"
        case .needsRevision:
            summaryText = "AI reviewer 未通过：当前仍存在结构或表达风险，必须继续修改后再输出。"
        case .stale:
            summaryText = "内容已变更，需要重新审稿。"
        }

        return ResumeReviewerReport(
            reviewedAt: Date(),
            status: status,
            score: score,
            summary: summaryText,
            strengths: strengths,
            mustFix: mustFix,
            suggestions: suggestions
        )
    }

    private func quantifiedSignals(in document: ResumeDocument) -> Int {
        let texts = [
            document.sections.summary.content,
            document.sections.workExperience.items.map(\.description).joined(separator: "\n"),
            document.sections.projects.items.map(\.description).joined(separator: "\n"),
            document.sections.workExperience.items.flatMap(\.achievements).joined(separator: "\n"),
            document.sections.projects.items.flatMap(\.highlights).joined(separator: "\n")
        ]

        let keywords = ["%", "万", "亿", "人", "天", "月", "年", "提升", "增长", "转化", "效率", "成本"]
        return texts.reduce(0) { partial, text in
            partial + (keywords.contains { text.contains($0) } ? 1 : 0)
        }
    }
}
