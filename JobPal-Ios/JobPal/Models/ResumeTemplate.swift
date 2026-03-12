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
            return "信息层次清晰，强调项目与经历，适合ATS和招聘者快速浏览"
        case .internetResults:
            return "强调成果和指标，项目模块权重更高，适合展示增长/转化/策略成果"
        case .campus:
            return "教育、实习、校园项目占比更高，对项目补全更友好"
        case .senior:
            return "更强调工作经历的纵向成长，项目精简但重点更强"
        }
    }
    
    var tags: [String] {
        switch self {
        case .professional:
            return ["互联网", "产品", "运营", "职能"]
        case .internetResults:
            return ["产品经理", "运营", "增长", "数据"]
        case .campus:
            return ["应届生", "实习生", "校招"]
        case .senior:
            return ["管理岗", "资深岗", "3年+"]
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
}