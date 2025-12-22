//
//  MBTIModel.swift
//  JobPal
//
//  MBTI 16型人格测评模型
//

import Foundation
import SwiftUI

// MARK: - MBTI 维度

enum MBTIDimension: String, CaseIterable {
    case EI = "EI"  // 外向/内向
    case SN = "SN"  // 感觉/直觉
    case TF = "TF"  // 思考/情感
    case JP = "JP"  // 判断/知觉
    
    var description: String {
        switch self {
        case .EI: return "mbti.dimension.ei".localized
        case .SN: return "mbti.dimension.sn".localized
        case .TF: return "mbti.dimension.tf".localized
        case .JP: return "mbti.dimension.jp".localized
        }
    }
}

// MARK: - MBTI 题目

struct MBTIQuestion: Identifiable {
    let id: Int
    let question: String
    let optionA: String  // 对应维度的第一个字母 (E/S/T/J)
    let optionB: String  // 对应维度的第二个字母 (I/N/F/P)
    let dimension: MBTIDimension
}

// MARK: - MBTI 答案

struct MBTIAnswer {
    let questionId: Int
    let selectedOption: String  // "A" 或 "B"
}

// MARK: - MBTI 16种人格类型

enum MBTIType: String, CaseIterable {
    case INTJ, INTP, ENTJ, ENTP  // 分析师
    case INFJ, INFP, ENFJ, ENFP  // 外交官
    case ISTJ, ISFJ, ESTJ, ESFJ  // 守卫者
    case ISTP, ISFP, ESTP, ESFP  // 探险家
    
    // 类型名称
    var typeName: String {
        switch self {
        case .INTJ: return "mbti.type.intj.name".localized
        case .INTP: return "mbti.type.intp.name".localized
        case .ENTJ: return "mbti.type.entj.name".localized
        case .ENTP: return "mbti.type.entp.name".localized
        case .INFJ: return "mbti.type.infj.name".localized
        case .INFP: return "mbti.type.infp.name".localized
        case .ENFJ: return "mbti.type.enfj.name".localized
        case .ENFP: return "mbti.type.enfp.name".localized
        case .ISTJ: return "mbti.type.istj.name".localized
        case .ISFJ: return "mbti.type.isfj.name".localized
        case .ESTJ: return "mbti.type.estj.name".localized
        case .ESFJ: return "mbti.type.esfj.name".localized
        case .ISTP: return "mbti.type.istp.name".localized
        case .ISFP: return "mbti.type.isfp.name".localized
        case .ESTP: return "mbti.type.estp.name".localized
        case .ESFP: return "mbti.type.esfp.name".localized
        }
    }
    
    // 类型描述
    var typeDescription: String {
        switch self {
        case .INTJ: return "mbti.type.intj.desc".localized
        case .INTP: return "mbti.type.intp.desc".localized
        case .ENTJ: return "mbti.type.entj.desc".localized
        case .ENTP: return "mbti.type.entp.desc".localized
        case .INFJ: return "mbti.type.infj.desc".localized
        case .INFP: return "mbti.type.infp.desc".localized
        case .ENFJ: return "mbti.type.enfj.desc".localized
        case .ENFP: return "mbti.type.enfp.desc".localized
        case .ISTJ: return "mbti.type.istj.desc".localized
        case .ISFJ: return "mbti.type.isfj.desc".localized
        case .ESTJ: return "mbti.type.estj.desc".localized
        case .ESFJ: return "mbti.type.esfj.desc".localized
        case .ISTP: return "mbti.type.istp.desc".localized
        case .ISFP: return "mbti.type.isfp.desc".localized
        case .ESTP: return "mbti.type.estp.desc".localized
        case .ESFP: return "mbti.type.esfp.desc".localized
        }
    }
    
    // 适合的职业
    var suitableCareers: [String] {
        switch self {
        case .INTJ: return ["mbti.career.strategist".localized, "mbti.career.analyst".localized, "mbti.career.architect".localized, "mbti.career.scientist".localized, "mbti.career.programmer".localized, "mbti.career.consultant".localized]
        case .INTP: return ["mbti.career.programmer".localized, "mbti.career.scientist".localized, "mbti.career.analyst".localized, "mbti.career.researcher".localized, "mbti.career.architect".localized, "mbti.career.engineer".localized]
        case .ENTJ: return ["mbti.career.ceo".localized, "mbti.career.manager".localized, "mbti.career.lawyer".localized, "mbti.career.consultant".localized, "mbti.career.entrepreneur".localized, "mbti.career.banker".localized]
        case .ENTP: return ["mbti.career.entrepreneur".localized, "mbti.career.consultant".localized, "mbti.career.marketer".localized, "mbti.career.lawyer".localized, "mbti.career.journalist".localized, "mbti.career.designer".localized]
        case .INFJ: return ["mbti.career.counselor".localized, "mbti.career.writer".localized, "mbti.career.psychologist".localized, "mbti.career.hr".localized, "mbti.career.teacher".localized, "mbti.career.designer".localized]
        case .INFP: return ["mbti.career.writer".localized, "mbti.career.designer".localized, "mbti.career.counselor".localized, "mbti.career.artist".localized, "mbti.career.psychologist".localized, "mbti.career.teacher".localized]
        case .ENFJ: return ["mbti.career.teacher".localized, "mbti.career.hr".localized, "mbti.career.counselor".localized, "mbti.career.manager".localized, "mbti.career.marketer".localized, "mbti.career.journalist".localized]
        case .ENFP: return ["mbti.career.marketer".localized, "mbti.career.consultant".localized, "mbti.career.journalist".localized, "mbti.career.designer".localized, "mbti.career.teacher".localized, "mbti.career.eventplanner".localized]
        case .ISTJ: return ["mbti.career.accountant".localized, "mbti.career.auditor".localized, "mbti.career.manager".localized, "mbti.career.engineer".localized, "mbti.career.officer".localized, "mbti.career.banker".localized]
        case .ISFJ: return ["mbti.career.nurse".localized, "mbti.career.teacher".localized, "mbti.career.admin".localized, "mbti.career.hr".localized, "mbti.career.accountant".localized, "mbti.career.counselor".localized]
        case .ESTJ: return ["mbti.career.manager".localized, "mbti.career.officer".localized, "mbti.career.banker".localized, "mbti.career.lawyer".localized, "mbti.career.accountant".localized, "mbti.career.engineer".localized]
        case .ESFJ: return ["mbti.career.hr".localized, "mbti.career.nurse".localized, "mbti.career.teacher".localized, "mbti.career.sales".localized, "mbti.career.admin".localized, "mbti.career.eventplanner".localized]
        case .ISTP: return ["mbti.career.engineer".localized, "mbti.career.technician".localized, "mbti.career.pilot".localized, "mbti.career.analyst".localized, "mbti.career.programmer".localized, "mbti.career.athlete".localized]
        case .ISFP: return ["mbti.career.designer".localized, "mbti.career.artist".localized, "mbti.career.nurse".localized, "mbti.career.chef".localized, "mbti.career.performer".localized, "mbti.career.teacher".localized]
        case .ESTP: return ["mbti.career.sales".localized, "mbti.career.entrepreneur".localized, "mbti.career.marketer".localized, "mbti.career.athlete".localized, "mbti.career.pilot".localized, "mbti.career.manager".localized]
        case .ESFP: return ["mbti.career.performer".localized, "mbti.career.sales".localized, "mbti.career.teacher".localized, "mbti.career.eventplanner".localized, "mbti.career.marketer".localized, "mbti.career.designer".localized]
        }
    }
    
    // 核心优势
    var strengths: [String] {
        let key = "mbti.type.\(self.rawValue.lowercased()).strengths"
        return (1...4).map { "\(key).\($0)".localized }
    }
    
    // 潜在挑战
    var challenges: [String] {
        let key = "mbti.type.\(self.rawValue.lowercased()).challenges"
        return (1...3).map { "\(key).\($0)".localized }
    }
    
    // 职场表现
    var workplaceStyle: String {
        "mbti.type.\(self.rawValue.lowercased()).workplace".localized
    }
    
    // 人际关系
    var relationships: String {
        "mbti.type.\(self.rawValue.lowercased()).relationships".localized
    }
    
    // 成长建议
    var growthAdvice: [String] {
        let key = "mbti.type.\(self.rawValue.lowercased()).growth"
        return (1...3).map { "\(key).\($0)".localized }
    }
    
    // 求职策略建议
    var jobSearchAdvice: String {
        switch self {
        case .INTJ: return "利用你的战略思维，提前研究目标公司的发展方向和痛点，在求职信中展示你能为公司带来的长期价值。"
        case .INTP: return "准备好展示你解决复杂问题的案例，技术岗位面试时可以主动分享你的思考过程和创新方案。"
        case .ENTJ: return "发挥你的领导力优势，在简历中突出你带领团队达成目标的经历，展示你的决策能力和执行力。"
        case .ENTP: return "展示你的创新思维和适应能力，准备多个不同角度的解决方案，让面试官看到你的思维广度。"
        case .INFJ: return "在求职中强调你对公司使命和价值观的认同，展示你理解他人需求并提供帮助的能力。"
        case .INFP: return "寻找与你价值观契合的公司，在面试中真诚表达你对工作意义的追求和创造性贡献。"
        case .ENFJ: return "利用你的人际网络，通过内推获得机会，面试时展示你激励团队和培养人才的经历。"
        case .ENFP: return "展示你的热情和创意，准备生动的故事来说明你如何在工作中创造积极影响。"
        case .ISTJ: return "准备详实的工作成果数据，展示你的可靠性和执行力，强调你对流程和质量的把控能力。"
        case .ISFJ: return "强调你的服务意识和团队协作能力，准备具体案例说明你如何支持团队和照顾细节。"
        case .ESTJ: return "展示你的组织管理能力和项目经验，用数据说明你带来的效率提升和成果。"
        case .ESFJ: return "发挥你的人际优势，在面试中展示你的团队协调能力和客户服务经验。"
        case .ISTP: return "准备技术实操案例，展示你解决实际问题的能力，强调你的动手能力和冷静应对能力。"
        case .ISFP: return "准备作品集展示你的创意和审美，在面试中表达你对工作细节和品质的追求。"
        case .ESTP: return "展示你的行动力和应变能力，准备你快速解决问题和抓住机会的案例。"
        case .ESFP: return "发挥你的社交魅力，在面试中展示你的热情和感染力，强调你创造积极氛围的能力。"
        }
    }
    
    // 面试技巧建议
    var interviewAdvice: String {
        switch self {
        case .INTJ: return "面试时注意展示你的亲和力，避免显得过于冷漠。可以适当分享你对团队合作的看法。"
        case .INTP: return "提前准备好结构化的回答，避免过于发散。面试时注意与面试官保持眼神交流。"
        case .ENTJ: return "注意倾听面试官的问题，避免过于强势。展示你愿意接受反馈和持续学习的态度。"
        case .ENTP: return "控制好回答的长度，避免跑题。展示你能够专注完成项目的能力。"
        case .INFJ: return "自信地表达你的观点，不要过于谦虚。准备好具体的成就案例来支撑你的能力。"
        case .INFP: return "提前准备好应对压力面试的策略，保持冷静。用具体数据和案例支撑你的回答。"
        case .ENFJ: return "注意不要过度承诺，实事求是地介绍你的能力。展示你也能独立完成工作的一面。"
        case .ENFP: return "保持专注，避免过于兴奋而偏离主题。准备好具体的成果数据来证明你的能力。"
        case .ISTJ: return "面试时可以适当展示你的灵活性，说明你能够适应变化。多分享你的想法和见解。"
        case .ISFJ: return "自信地展示你的成就，不要过于谦虚。准备好主动提问的问题清单。"
        case .ESTJ: return "注意倾听，给面试官充分的表达空间。展示你也能接受不同意见的开放态度。"
        case .ESFJ: return "准备好应对批评性问题的策略，保持专业。展示你独立思考和决策的能力。"
        case .ISTP: return "面试时多表达你的想法，不要过于沉默。准备好展示你团队合作的经历。"
        case .ISFP: return "提前准备好自我介绍和常见问题的回答，增强自信。主动展示你的作品和成就。"
        case .ESTP: return "面试时注意控制节奏，给出深思熟虑的回答。展示你也能进行长期规划的能力。"
        case .ESFP: return "保持专业，避免过于随意。准备好具体的工作成果来证明你的能力。"
        }
    }
    
    // 职业规划建议
    var careerPlanAdvice: String {
        switch self {
        case .INTJ: return "适合走专家路线或管理路线，建议在某一领域深耕，逐步承担更大的战略规划责任。"
        case .INTP: return "适合技术专家路线，建议持续学习新技术，可以考虑技术架构师或研究员方向。"
        case .ENTJ: return "天生的领导者，建议积累管理经验，向高管或创业方向发展。"
        case .ENTP: return "适合创新和咨询类工作，建议在多个领域积累经验，可以考虑创业或咨询顾问。"
        case .INFJ: return "适合需要洞察力和同理心的工作，建议在咨询、教育或人力资源领域发展。"
        case .INFP: return "适合创意和价值驱动的工作，建议在写作、设计或心理咨询领域深耕。"
        case .ENFJ: return "适合人才培养和团队管理，建议向培训、人力资源或教育管理方向发展。"
        case .ENFP: return "适合需要创意和人际互动的工作，建议在市场营销、公关或创意产业发展。"
        case .ISTJ: return "适合需要精确和可靠的工作，建议在财务、审计或项目管理领域深耕。"
        case .ISFJ: return "适合服务和支持类工作，建议在医疗、教育或行政管理领域发展。"
        case .ESTJ: return "适合运营和管理工作，建议积累管理经验，向运营总监或总经理方向发展。"
        case .ESFJ: return "适合需要人际协调的工作，建议在人力资源、客户服务或活动策划领域发展。"
        case .ISTP: return "适合技术和实操类工作，建议在工程、技术或数据分析领域深耕。"
        case .ISFP: return "适合创意和审美相关工作，建议在设计、艺术或用户体验领域发展。"
        case .ESTP: return "适合需要快速决策和行动的工作，建议在销售、创业或项目管理领域发展。"
        case .ESFP: return "适合需要表现力和人际互动的工作，建议在销售、娱乐或活动策划领域发展。"
        }
    }
    
    // 类型所属分组
    var group: MBTIGroup {
        switch self {
        case .INTJ, .INTP, .ENTJ, .ENTP: return .analyst
        case .INFJ, .INFP, .ENFJ, .ENFP: return .diplomat
        case .ISTJ, .ISFJ, .ESTJ, .ESFJ: return .sentinel
        case .ISTP, .ISFP, .ESTP, .ESFP: return .explorer
        }
    }
    
    // 类型颜色
    var color: Color {
        group.color
    }
    
    // 类型图标
    var icon: String {
        switch self {
        case .INTJ: return "brain.head.profile"
        case .INTP: return "lightbulb"
        case .ENTJ: return "crown"
        case .ENTP: return "bubble.left.and.bubble.right"
        case .INFJ: return "heart.circle"
        case .INFP: return "leaf"
        case .ENFJ: return "person.3"
        case .ENFP: return "sparkles"
        case .ISTJ: return "checkmark.shield"
        case .ISFJ: return "heart.fill"
        case .ESTJ: return "building.2"
        case .ESFJ: return "hand.raised"
        case .ISTP: return "wrench.and.screwdriver"
        case .ISFP: return "paintpalette"
        case .ESTP: return "bolt"
        case .ESFP: return "star"
        }
    }
}

// MARK: - MBTI 分组

enum MBTIGroup {
    case analyst   // 分析师
    case diplomat  // 外交官
    case sentinel  // 守卫者
    case explorer  // 探险家
    
    var name: String {
        switch self {
        case .analyst: return "mbti.group.analyst".localized
        case .diplomat: return "mbti.group.diplomat".localized
        case .sentinel: return "mbti.group.sentinel".localized
        case .explorer: return "mbti.group.explorer".localized
        }
    }
    
    var color: Color {
        switch self {
        case .analyst: return Color(hex: "88619A")   // 紫色
        case .diplomat: return Color(hex: "33A474")  // 绿色
        case .sentinel: return Color(hex: "4298B4")  // 蓝色
        case .explorer: return Color(hex: "E4AE3A")  // 黄色
        }
    }
}

// MARK: - MBTI 测评结果

struct MBTIResult: Codable, Identifiable {
    var id: UUID = UUID()
    let type: String  // MBTI 类型字符串，如 "INTJ"
    let eScore: Int   // E 维度得分
    let iScore: Int   // I 维度得分
    let sScore: Int   // S 维度得分
    let nScore: Int   // N 维度得分
    let tScore: Int   // T 维度得分
    let fScore: Int   // F 维度得分
    let jScore: Int   // J 维度得分
    let pScore: Int   // P 维度得分
    let testDate: Date
    
    var mbtiType: MBTIType? {
        MBTIType(rawValue: type)
    }
    
    // 各维度百分比
    var ePercentage: Double { Double(eScore) / Double(eScore + iScore) * 100 }
    var iPercentage: Double { Double(iScore) / Double(eScore + iScore) * 100 }
    var sPercentage: Double { Double(sScore) / Double(sScore + nScore) * 100 }
    var nPercentage: Double { Double(nScore) / Double(sScore + nScore) * 100 }
    var tPercentage: Double { Double(tScore) / Double(tScore + fScore) * 100 }
    var fPercentage: Double { Double(fScore) / Double(tScore + fScore) * 100 }
    var jPercentage: Double { Double(jScore) / Double(jScore + pScore) * 100 }
    var pPercentage: Double { Double(pScore) / Double(jScore + pScore) * 100 }
}
