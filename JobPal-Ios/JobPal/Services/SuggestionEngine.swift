import Foundation

// MARK: - SuggestionEngine
/// AI 简历建议补充引擎
class SuggestionEngine {
    
    /// 同步生成建议（用于非异步上下文）
    static func generateSuggestions(
        for document: ResumeDocument,
        targetPosition: String? = nil
    ) -> [SuggestedItem] {
        var suggestions: [SuggestedItem] = []
        
        // 1. 分析基本信息
        suggestions.append(contentsOf: analyzeBasicInfo(document.sections.basicInfo, targetPosition: targetPosition))
        
        // 2. 分析教育背景
        suggestions.append(contentsOf: analyzeEducation(document.sections.education, targetPosition: targetPosition))
        
        // 3. 分析工作经历
        suggestions.append(contentsOf: analyzeWorkExperience(document.sections.workExperience, targetPosition: targetPosition))
        
        // 4. 分析项目经历
        suggestions.append(contentsOf: analyzeProjects(document.sections.projects, targetPosition: targetPosition))
        
        // 5. 分析技能证书
        suggestions.append(contentsOf: analyzeSkills(document.sections.skills, targetPosition: targetPosition))
        
        // 6. 分析自我评价
        suggestions.append(contentsOf: analyzeSummary(document.sections.summary, targetPosition: targetPosition))
        
        return suggestions
    }
    
    /// 异步生成建议（完整版，带分析摘要）
    static func generateSuggestionsAsync(
        for document: ResumeDocument,
        targetPosition: String? = nil
    ) async -> SuggestionResult {
        let suggestions = generateSuggestions(for: document, targetPosition: targetPosition)
        
        return SuggestionResult(
            suggestions: suggestions,
            targetPosition: targetPosition,
            analysisSummary: generateAnalysisSummary(document: document, suggestions: suggestions)
        )
    }
    
    // MARK: - Section Analysis
    
    private static func analyzeBasicInfo(_ section: BasicInfoSection, targetPosition: String?) -> [SuggestedItem] {
        var items: [SuggestedItem] = []
        
        // 检查必填字段
        if section.name.isEmpty {
            items.append(SuggestedItem(
                section: .basicInfo,
                type: .complete,
                content: "请填写您的姓名",
                reason: "姓名是简历的基本必填项"
            ))
        }
        
        if section.email.isEmpty {
            items.append(SuggestedItem(
                section: .basicInfo,
                type: .complete,
                content: "请填写您的邮箱地址",
                reason: "邮箱是HR联系您的主要方式"
            ))
        }
        
        if section.phone.isEmpty {
            items.append(SuggestedItem(
                section: .basicInfo,
                type: .complete,
                content: "请填写您的手机号码",
                reason: "手机号码方便HR快速联系您"
            ))
        }
        
        if section.location.isEmpty {
            items.append(SuggestedItem(
                section: .basicInfo,
                type: .complete,
                content: "请填写您所在的城市",
                reason: "城市信息有助于筛选本地岗位"
            ))
        }
        
        // 建议添加职业社交链接（针对技术岗位）
        if let position = targetPosition, position.containsAny(["开发", "工程师", "程序员", "技术"]) {
            if section.github.isEmpty {
                items.append(SuggestedItem(
                    section: .basicInfo,
                    type: .add,
                    content: "建议添加 GitHub 链接，展示您的开源项目和技术能力",
                    reason: "技术岗位HR通常会查看候选人的GitHub"
                ))
            }
        }
        
        return items
    }
    
    private static func analyzeEducation(_ section: EducationSection, targetPosition: String?) -> [SuggestedItem] {
        var items: [SuggestedItem] = []
        
        if section.items.isEmpty {
            items.append(SuggestedItem(
                section: .education,
                type: .add,
                content: "请添加您的教育背景",
                reason: "教育背景是简历的核心模块之一"
            ))
            return items
        }
        
        for (index, edu) in section.items.enumerated() {
            // 检查专业描述
            if edu.major.isEmpty {
                items.append(SuggestedItem(
                    section: .education,
                    type: .complete,
                    content: "建议补充第\(index + 1)段教育经历的专业信息",
                    reason: "专业信息有助于HR评估您的知识背景",
                    relatedItemId: edu.id
                ))
            }
            
            // 检查荣誉奖项
            if edu.honors.isEmpty && edu.gpa.isEmpty {
                items.append(SuggestedItem(
                    section: .education,
                    type: .add,
                    content: "建议为\(edu.school)添加荣誉奖项或GPA信息",
                    reason: "学术成就可以体现您的学习能力",
                    relatedItemId: edu.id
                ))
            }
        }
        
        return items
    }
    
    private static func analyzeWorkExperience(_ section: WorkExperienceSection, targetPosition: String?) -> [SuggestedItem] {
        var items: [SuggestedItem] = []
        
        if section.items.isEmpty {
            items.append(SuggestedItem(
                section: .workExperience,
                type: .add,
                content: "请添加您的工作经历",
                reason: "工作经历是评估职业能力的关键依据"
            ))
            return items
        }
        
        for (_, work) in section.items.enumerated() {
            // 检查职位描述
            if work.description.isEmpty {
                items.append(SuggestedItem(
                    section: .workExperience,
                    type: .complete,
                    content: "请为\(work.company)的\(work.position)岗位添加工作描述",
                    reason: "工作描述能让HR了解您的职责范围",
                    relatedItemId: work.id
                ))
            }
            
            // 检查成就
            if work.achievements.isEmpty {
                items.append(SuggestedItem(
                    section: .workExperience,
                    type: .add,
                    content: "建议为\(work.company)添加具体的工作成就（如：提升XX%效率、完成XX项目）",
                    reason: "量化成就能显著提升简历说服力",
                    relatedItemId: work.id
                ))
            }
            
            // 成就量化建议
            if !work.achievements.isEmpty {
                for achievement in work.achievements {
                    if !achievement.containsAny(["%", "万", "亿", "个", "次", "人", "元", "完成", "提升", "降低", "增加", "减少"]) {
                        items.append(SuggestedItem(
                            section: .workExperience,
                            type: .improve,
                            content: "建议将成就「\(achievement)」量化，如添加具体数字或比例",
                            reason: "量化数据让成就更具说服力",
                            relatedItemId: work.id
                        ))
                        break // 每段工作经历只提一次
                    }
                }
            }
        }
        
        return items
    }
    
    private static func analyzeProjects(_ section: ProjectsSection, targetPosition: String?) -> [SuggestedItem] {
        var items: [SuggestedItem] = []
        
        if section.items.isEmpty {
            items.append(SuggestedItem(
                section: .projects,
                type: .add,
                content: "建议添加项目经历，展示您的实战能力",
                reason: "项目经历是技术岗位的重要评估维度"
            ))
            return items
        }
        
        for (_, project) in section.items.enumerated() {
            // 检查项目描述
            if project.description.isEmpty {
                items.append(SuggestedItem(
                    section: .projects,
                    type: .complete,
                    content: "请为项目「\(project.name)」添加描述",
                    reason: "项目描述能展示您的技术深度",
                    relatedItemId: project.id
                ))
            }
            
            // 检查技术栈
            if project.technologies.isEmpty {
                items.append(SuggestedItem(
                    section: .projects,
                    type: .complete,
                    content: "建议为项目「\(project.name)」添加使用的技术栈",
                    reason: "技术栈有助于HR快速匹配岗位要求",
                    relatedItemId: project.id
                ))
            }
            
            // 检查亮点
            if project.highlights.isEmpty {
                items.append(SuggestedItem(
                    section: .projects,
                    type: .add,
                    content: "建议为项目「\(project.name)」添加核心亮点或成果",
                    reason: "项目亮点能让HR记住您的贡献",
                    relatedItemId: project.id
                ))
            }
        }
        
        return items
    }
    
    private static func analyzeSkills(_ section: SkillsSection, targetPosition: String?) -> [SuggestedItem] {
        var items: [SuggestedItem] = []
        
        if section.technicalSkills.isEmpty && section.languages.isEmpty && section.certifications.isEmpty {
            items.append(SuggestedItem(
                section: .skills,
                type: .add,
                content: "建议添加您的技术技能和专业证书",
                reason: "技能和证书能快速展示您的专业能力"
            ))
        }
        
        // 针对特定岗位的建议
        if let position = targetPosition {
            if position.containsAny(["开发", "工程师", "程序员"]) && section.technicalSkills.isEmpty {
                items.append(SuggestedItem(
                    section: .skills,
                    type: .add,
                    content: "建议添加编程语言和开发框架技能",
                    reason: "技术岗位需要展示技术栈",
                    targetPosition: position
                ))
            }
        }
        
        return items
    }
    
    private static func analyzeSummary(_ section: SummarySection, targetPosition: String?) -> [SuggestedItem] {
        var items: [SuggestedItem] = []
        
        if section.content.isEmpty {
            items.append(SuggestedItem(
                section: .summary,
                type: .add,
                content: "建议添加一段简短的自我评价（2-3句话）",
                reason: "自我评价能让HR快速了解您的核心优势"
            ))
        } else if section.content.count < 50 {
            items.append(SuggestedItem(
                section: .summary,
                type: .improve,
                content: "建议扩充自我评价，突出您的核心竞争力",
                reason: "过短的评价无法充分展示您的优势"
            ))
        } else if section.content.count > 300 {
            items.append(SuggestedItem(
                section: .summary,
                type: .improve,
                content: "建议精简自我评价，控制在200字以内",
                reason: "过长的评价会影响阅读体验"
            ))
        }
        
        return items
    }
    
    // MARK: - Helper Methods
    
    private static func generateAnalysisSummary(document: ResumeDocument, suggestions: [SuggestedItem]) -> String {
        let sectionCount = document.sections.nonEmptySectionNames.count
        let suggestionCount = suggestions.count
        
        var summary = "简历已完成\(sectionCount)/6 个模块。"
        
        if suggestionCount > 0 {
            summary += " 发现 \(suggestionCount) 条可优化项。"
        } else {
            summary += " 简历内容较为完整。"
        }
        
        return summary
    }
}

// MARK: - String Extension
extension String {
    func containsAny(_ keywords: [String]) -> Bool {
        keywords.contains { self.contains($0) }
    }
}