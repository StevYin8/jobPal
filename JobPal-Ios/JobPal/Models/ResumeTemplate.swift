import Foundation

enum ResumeTemplate: String, CaseIterable, Identifiable, Codable {
    case professional = "简约专业版"
    case internetResults = "互联网结果导向版"
    case campus = "校招/应届版"
    case senior = "高级经历版"
    
    var id: String { rawValue }
    
    var displayName: String { rawValue }
    
    var description: String {
        switch self {
        case .professional:
            return "版式干净、模块清晰，适合大多数社招岗位，招聘者可以快速扫完重点。"
        case .internetResults:
            return "强调结果、指标与增长贡献，适合产品、运营、增长、数据相关岗位。"
        case .campus:
            return "突出教育、实习、校园项目，对经历还不够长的候选人更友好。"
        case .senior:
            return "强调纵向成长、管理跨度和业务影响，适合资深岗与管理岗。"
        }
    }
    
    var recommendedFor: String {
        switch self {
        case .professional:
            return "互联网/产品/运营/职能岗位，通用社招场景"
        case .internetResults:
            return "产品经理、运营、增长、数据分析等岗位"
        case .campus:
            return "应届生、实习生、经历不够完整的人群"
        case .senior:
            return "3年以上工作经验、管理岗/资深岗"
        }
    }

    var previewHeadline: String {
        switch self {
        case .professional:
            return "一页内完成核心信息传达，适合快速投递。"
        case .internetResults:
            return "让招聘方先看到结果，而不是先看到职责。"
        case .campus:
            return "把有限经历组织得更完整，降低‘没东西可写’的感觉。"
        case .senior:
            return "突出角色升级、带队能力和业务价值。"
        }
    }

    var previewSections: [String] {
        switch self {
        case .professional:
            return ["抬头信息精炼", "个人简介 3-4 行", "工作经历按时间倒序", "项目经历突出亮点", "技能区收束在底部"]
        case .internetResults:
            return ["顶部先写目标岗位", "每段经历优先写结果/指标", "项目模块强调转化与增长", "技能围绕岗位关键词压缩"]
        case .campus:
            return ["教育背景上移", "实习/课程/校园项目展开", "补足荣誉证书与技能", "强调学习速度与潜力"]
        case .senior:
            return ["抬头突出职级与行业", "工作经历强调管理跨度", "项目只保留高影响案例", "总结聚焦业务负责人视角"]
        }
    }

    var previewSnippet: String {
        switch self {
        case .professional:
            return "张三｜产品经理\n个人简介：3 年 ToB 产品经验，负责需求分析、项目落地与跨团队协同。\n工作经历：突出岗位职责 + 关键成果。"
        case .internetResults:
            return "李四｜增长产品经理\n核心成果：推动投递转化率提升 27%，新增留资率提升 18%。\n项目经历：按目标-动作-结果展示。"
        case .campus:
            return "王五｜应届生 / 数据分析\n教育背景、实习、校园项目占版面核心。\n用课程项目与竞赛结果补足经验缺口。"
        case .senior:
            return "赵六｜高级运营负责人\n10 年内容/增长经验，带 12 人团队。\n重点展示业务盘子、团队规模与年度结果。"
        }
    }
}
