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
