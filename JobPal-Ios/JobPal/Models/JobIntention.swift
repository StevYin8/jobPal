//
//  JobIntention.swift
//  JobPal
//
//  求职意向模型 - 与鸿蒙版本保持一致
//

import Foundation

// 求职类型
enum JobType: String, Codable, CaseIterable {
    case fullTime = "full_time"
    case partTime = "part_time"
    case internship = "internship"
    case freelance = "freelance"
    
    var displayName: String {
        switch self {
        case .fullTime: return "job.type.fulltime".localized
        case .partTime: return "job.type.parttime".localized
        case .internship: return "job.type.internship".localized
        case .freelance: return "job.type.freelance".localized
        }
    }
}

// 工作经验
enum WorkExperience: String, Codable, CaseIterable {
    case student = "student"           // 在校生
    case fresh = "fresh"               // 应届生
    case junior = "junior"             // 1-3年
    case mid = "mid"                   // 3-5年
    case senior = "senior"             // 5-10年
    case expert = "expert"             // 10年以上
    
    var displayName: String {
        switch self {
        case .student: return "job.exp.student".localized
        case .fresh: return "job.exp.fresh".localized
        case .junior: return "job.exp.junior".localized
        case .mid: return "job.exp.mid".localized
        case .senior: return "job.exp.senior".localized
        case .expert: return "job.exp.expert".localized
        }
    }
    
    /// 用于匹配算法的年限范围
    var yearsRange: (min: Int, max: Int) {
        switch self {
        case .student: return (0, 0)
        case .fresh: return (0, 1)
        case .junior: return (1, 3)
        case .mid: return (3, 5)
        case .senior: return (5, 10)
        case .expert: return (10, 99)
        }
    }
}

// 学历要求
enum EducationLevel: String, Codable, CaseIterable {
    case highSchool = "high_school"    // 高中
    case associate = "associate"       // 大专
    case bachelor = "bachelor"         // 本科
    case master = "master"             // 硕士
    case phd = "phd"                   // 博士
    case unlimited = "unlimited"       // 不限
    
    var displayName: String {
        switch self {
        case .highSchool: return "job.edu.highschool".localized
        case .associate: return "job.edu.associate".localized
        case .bachelor: return "job.edu.bachelor".localized
        case .master: return "job.edu.master".localized
        case .phd: return "job.edu.phd".localized
        case .unlimited: return "job.edu.unlimited".localized
        }
    }
}

// 薪资范围
struct SalaryRange: Codable, Equatable {
    var min: Int
    var max: Int
    
    init(min: Int = 0, max: Int = 0) {
        self.min = min
        self.max = max
    }
    
    var displayText: String {
        if min == 0 && max == 0 {
            return "job.salary.negotiable".localized
        }
        return "\(min)-\(max)K"
    }
    
    static let presets: [SalaryRange] = [
        SalaryRange(min: 0, max: 0),
        SalaryRange(min: 3, max: 5),
        SalaryRange(min: 5, max: 10),
        SalaryRange(min: 10, max: 15),
        SalaryRange(min: 15, max: 20),
        SalaryRange(min: 20, max: 25),
        SalaryRange(min: 25, max: 30),
        SalaryRange(min: 30, max: 40),
        SalaryRange(min: 40, max: 50),
        SalaryRange(min: 50, max: 100)
    ]
}

enum JobSearchAvailability: String, Codable, CaseIterable, Identifiable {
    case looking, open, paused

    var id: String { rawValue }
    var title: String { "tracker.design.intention.availability.\(rawValue)".localized }
}

// 求职意向
struct JobIntention: Identifiable, Codable, Equatable {
    var id: UUID
    var jobType: JobType
    var workCities: [String]
    var position: String
    var salaryRange: SalaryRange
    var industries: [String]
    var experience: WorkExperience  // 工作经验
    var education: EducationLevel   // 学历要求
    var createdAt: Date
    var updatedAt: Date
    var searchAvailability: JobSearchAvailability?
    
    // 兼容旧版本的 expectedSalary 字段
    var expectedSalary: String {
        salaryRange.displayText
    }
    
    init(
        id: UUID = UUID(),
        jobType: JobType = .fullTime,
        workCities: [String] = [],
        position: String = "",
        salaryRange: SalaryRange = SalaryRange(),
        industries: [String] = [],
        experience: WorkExperience = .junior,  // 默认1-3年
        education: EducationLevel = .bachelor,  // 默认本科
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.jobType = jobType
        self.workCities = workCities
        self.position = position
        self.salaryRange = salaryRange
        self.industries = industries
        self.experience = experience
        self.education = education
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
    
    /// 创建空的求职意向
    static func empty() -> JobIntention {
        JobIntention()
    }
    
    /// 检查是否有效（岗位名称不为空）
    var isValid: Bool {
        !position.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    
    /// 是否有任何内容设置
    var hasAnyContent: Bool {
        !position.isEmpty || !workCities.isEmpty || 
        (salaryRange.min > 0 || salaryRange.max > 0) || !industries.isEmpty
    }
}

// 预设城市列表
struct JobIntentionPresets {
    static let cities: [String] = [
        "远程",  // 远程工作选项放在最前面
        "北京", "上海", "广州", "深圳", "杭州", "成都", "南京", "武汉", "西安", "苏州",
        "天津", "重庆", "长沙", "郑州", "东莞", "青岛", "宁波", "厦门", "福州", "合肥",
        "佛山", "无锡", "大连", "沈阳", "哈尔滨", "济南", "珠海", "中山", "惠州", "昆明"
    ]
    
    static let industries: [String] = [
        "互联网/IT", "金融", "教育培训", "医疗健康", "房地产", "制造业",
        "电商", "游戏", "广告传媒", "文化娱乐", "物流运输", "餐饮", "零售",
        "汽车", "能源", "农业", "政府/非营利", "法律", "咨询"
    ]
    
    static let maxCities = 3
    static let maxIndustries = 2
}
