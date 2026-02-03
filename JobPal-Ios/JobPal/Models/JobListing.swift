//
//  JobListing.swift
//  JobPal
//
//  职位列表数据模型 - 用于从后端获取的职位信息
//

import Foundation

/// 职位列表项（列表展示用）
struct JobListingItem: Identifiable, Codable {
    let id: Int
    let title: String
    let company: String
    let city: [String]?
    let salaryMin: Int?
    let salaryMax: Int?
    let salaryRaw: String?
    let salaryCurrency: String?
    let isRemote: Bool
    let tags: [String]?
    let skills: [String]?
    let source: String
    let url: String
    let pubDate: Date?
    let createdAt: Date?
    
    // 列表快速预览字段（提高卡片信息密度）
    let experienceRequired: String?   // 经验要求
    let educationRequired: String?    // 学历要求
    let companySize: String?          // 公司规模
    
    // 智能排序相关字段（后端返回）
    let matchScore: Double?           // 匹配分数 (0-100)
    let scoreDetails: ScoreDetails?   // 分数详情
    let cityPriority: Int?            // 城市优先级 (0=目标城市, 1=远程, 2=其他城市)
    let matchReasons: [String]?       // 匹配原因列表，如: ["薪资匹配", "城市匹配"]
    
    enum CodingKeys: String, CodingKey {
        case id, title, company, city, tags, skills, source, url
        case salaryMin = "salary_min"
        case salaryMax = "salary_max"
        case salaryRaw = "salary_raw"
        case salaryCurrency = "salary_currency"
        case isRemote = "is_remote"
        case pubDate = "pub_date"
        case createdAt = "created_at"
        case experienceRequired = "experience_required"
        case educationRequired = "education_required"
        case companySize = "company_size"
        case matchScore = "match_score"
        case scoreDetails = "score_details"
        case cityPriority = "city_priority"
        case matchReasons = "match_reasons"
    }
    
    /// 匹配等级（基于后端返回的分数）
    var matchLevel: MatchLevel {
        guard let score = matchScore else { return .low }
        if score >= 80 { return .excellent }
        if score >= 60 { return .good }
        if score >= 40 { return .fair }
        return .low
    }
    
    /// 是否是目标城市或远程
    var isTargetCityOrRemote: Bool {
        guard let priority = cityPriority else { return true }
        return priority <= 1  // 0=目标城市, 1=远程
    }
}

/// 分数详情（后端返回）
struct ScoreDetails: Codable {
    let relevance: Double?    // 相关性分数
    let match: Double?        // 匹配度分数
    let freshness: Double?    // 新鲜度分数
    let quality: Double?      // 质量分数
    let cityPenalty: Int?     // 城市惩罚分
    
    enum CodingKeys: String, CodingKey {
        case relevance, match, freshness, quality
        case cityPenalty = "city_penalty"
    }
}

// 注意：MatchLevel 定义在 JobMatchingService.swift 中，避免重复定义

extension JobListingItem {
    
    /// 格式化城市显示（多个城市用 / 分隔）
    var formattedCity: String? {
        guard let cities = city, !cities.isEmpty else { return nil }
        return cities.joined(separator: " / ")
    }
    
    /// 格式化薪资显示
    var formattedSalary: String {
        if let raw = salaryRaw, !raw.isEmpty {
            return raw
        }
        
        let currency = salaryCurrency ?? "CNY"
        
        if let min = salaryMin, let max = salaryMax {
            switch currency {
            case "USD":
                // 美金直接显示
                if min == max {
                    return "$\(min)"
                }
                return "$\(min)-$\(max)"
            case "EUR":
                // 欧元直接显示
                if min == max {
                    return "€\(min)"
                }
                return "€\(min)-€\(max)"
            default:
                // 人民币除以1000显示为K
                if min == max {
                    return "\(min / 1000)K"
                }
                return "\(min / 1000)K-\(max / 1000)K"
            }
        } else if let min = salaryMin {
            switch currency {
            case "USD":
                return "$\(min)+"
            case "EUR":
                return "€\(min)+"
            default:
                return "\(min / 1000)K+"
            }
        } else if let max = salaryMax {
            switch currency {
            case "USD":
                return "≤$\(max)"
            case "EUR":
                return "≤€\(max)"
            default:
                return "≤\(max / 1000)K"
            }
        }
        return "面议"
    }
    
    /// 来源显示名称
    var sourceDisplayName: String {
        switch source.lowercased() {
        case "v2ex": return "V2EX"
        case "eleduck": return "电鸭"
        case "guopin": return "国聘"
        case "boss": return "Boss直聘"
        case "lagou": return "拉勾"
        case "zhipin": return "智联"
        case "liepin": return "猎聘"
        default: return source.capitalized
        }
    }
    
    /// 来源标签颜色
    var sourceColor: String {
        switch source.lowercased() {
        case "v2ex": return "4A90A4"
        case "eleduck": return "D4A84B"  // 电鸭柔和金色（降低饱和度，更高级感）
        case "guopin": return "D32F2F"  // 国聘红色（央国企主题色）
        case "boss": return "00BFA5"
        case "lagou": return "11BE6C"
        case "zhipin": return "2D8CF0"
        case "liepin": return "FF6B35"
        default: return "8E8E93"
        }
    }
    
    /// 发布时间格式化（如果 pubDate 为空则使用 createdAt）
    var formattedPubDate: String {
        // 优先使用 pubDate，如果为空则使用 createdAt
        let date = pubDate ?? createdAt
        guard let date = date else { return "" }
        
        let now = Date()
        let calendar = Calendar.current
        let components = calendar.dateComponents([.day, .hour, .minute], from: date, to: now)
        
        if let days = components.day, days > 0 {
            if days == 1 { return "昨天" }
            if days < 7 { return "\(days)天前" }
            if days < 30 { return "\(days / 7)周前" }
            return "\(days / 30)月前"
        } else if let hours = components.hour, hours > 0 {
            return "\(hours)小时前"
        } else if let minutes = components.minute, minutes > 0 {
            return "\(minutes)分钟前"
        }
        return "刚刚"
    }
}

/// 职位详情（完整信息）
struct JobListingDetail: Identifiable, Codable {
    let id: Int
    let title: String
    let company: String
    let city: [String]?
    let district: String?
    let salaryMin: Int?
    let salaryMax: Int?
    let salaryMonths: Int?
    let salaryRaw: String?
    let salaryCurrency: String?
    let description: String?
    let requirements: String?
    let benefits: String?
    let companyIntro: String?
    let jobRequirements: String?
    let jobResponsibilities: String?
    let companySize: String?
    let companyIndustry: String?
    let companyStage: String?
    let experienceRequired: String?
    let educationRequired: String?
    let jobType: String?
    let isRemote: Bool
    let tags: [String]?
    let skills: [String]?
    let source: String
    let url: String
    let publisherName: String?
    let publisherTitle: String?
    let pubDate: Date?
    let isActive: Bool
    let viewCount: Int
    let applyCount: Int
    let createdAt: Date?
    let contactEmail: String?
    let contactPhone: String?
    let contactWechat: String?
    let applicationUrl: String?
    let companyAddress: String?
    
    enum CodingKeys: String, CodingKey {
        case id, title, company, city, district, description, requirements, benefits
        case tags, skills, source, url
        case salaryMin = "salary_min"
        case salaryMax = "salary_max"
        case salaryMonths = "salary_months"
        case salaryRaw = "salary_raw"
        case salaryCurrency = "salary_currency"
        case companyIntro = "company_intro"
        case jobRequirements = "job_requirements"
        case jobResponsibilities = "job_responsibilities"
        case companySize = "company_size"
        case companyIndustry = "company_industry"
        case companyStage = "company_stage"
        case experienceRequired = "experience_required"
        case educationRequired = "education_required"
        case jobType = "job_type"
        case isRemote = "is_remote"
        case publisherName = "publisher_name"
        case publisherTitle = "publisher_title"
        case pubDate = "pub_date"
        case isActive = "is_active"
        case viewCount = "view_count"
        case applyCount = "apply_count"
        case createdAt = "created_at"
        case contactEmail = "contact_email"
        case contactPhone = "contact_phone"
        case contactWechat = "contact_wechat"
        case applicationUrl = "application_url"
        case companyAddress = "company_address"
    }
    
    /// 格式化城市显示
    var formattedCity: String? {
        guard let cities = city, !cities.isEmpty else { return nil }
        return cities.joined(separator: " / ")
    }
    
    /// 格式化薪资显示
    var formattedSalary: String {
        if let raw = salaryRaw, !raw.isEmpty {
            return raw
        }
        
        let currency = salaryCurrency ?? "CNY"
        let months = salaryMonths ?? 12
        
        if let min = salaryMin, let max = salaryMax {
            switch currency {
            case "USD":
                // 美金直接显示
                if min == max {
                    return "$\(min)"
                }
                return "$\(min)-$\(max)"
            case "EUR":
                // 欧元直接显示
                if min == max {
                    return "€\(min)"
                }
                return "€\(min)-€\(max)"
            default:
                // 人民币除以1000显示为K，并显示薪资月数
                if min == max {
                    return "\(min / 1000)K · \(months)薪"
                }
                return "\(min / 1000)K-\(max / 1000)K · \(months)薪"
            }
        } else if let min = salaryMin {
            switch currency {
            case "USD":
                return "$\(min)+"
            case "EUR":
                return "€\(min)+"
            default:
                return "\(min / 1000)K+"
            }
        } else if let max = salaryMax {
            switch currency {
            case "USD":
                return "≤$\(max)"
            case "EUR":
                return "≤€\(max)"
            default:
                return "≤\(max / 1000)K"
            }
        }
        return "面议"
    }
    
    /// 来源显示名称
    var sourceDisplayName: String {
        switch source.lowercased() {
        case "v2ex": return "V2EX"
        case "eleduck": return "电鸭"
        case "guopin": return "国聘"
        case "boss": return "Boss直聘"
        case "lagou": return "拉勾"
        case "zhipin": return "智联"
        case "liepin": return "猎聘"
        default: return source.capitalized
        }
    }
    
    /// 完整地址
    var fullLocation: String {
        var parts: [String] = []
        if let cities = city, !cities.isEmpty { 
            parts.append(cities.joined(separator: " / ")) 
        }
        if let district = district { parts.append(district) }
        return parts.joined(separator: " · ")
    }
    
    /// 是否为 V2EX 来源
    var isV2EX: Bool {
        return source.lowercased() == "v2ex"
    }
    
    /// 是否有联系方式（district 为空字符串时不显示地址）
    var hasContactInfo: Bool {
        let hasEmail = contactEmail != nil
        let hasPhone = contactPhone != nil
        let hasWechat = contactWechat != nil
        let hasAppUrl = applicationUrl != nil
        
        // 只有当 district 不为 nil 且不为空字符串时，才认为有地址信息
        let hasAddress = companyAddress != nil && 
                        district != nil && 
                        !(district?.trimmingCharacters(in: .whitespaces).isEmpty ?? true)
        
        return hasEmail || hasPhone || hasWechat || hasAppUrl || hasAddress
    }
}

/// 职位列表响应
struct JobListResponse: Codable {
    let total: Int
    let page: Int
    let pageSize: Int
    let items: [JobListingItem]
    
    // 智能排序额外信息
    let hasMoreInCity: Bool?      // 目标城市是否还有更多职位
    let otherCityCount: Int?      // 其他城市职位数量
    
    enum CodingKeys: String, CodingKey {
        case total, page, items
        case pageSize = "page_size"
        case hasMoreInCity = "has_more_in_city"
        case otherCityCount = "other_city_count"
    }
}

/// 职位统计响应
struct JobStatsResponse: Codable {
    let totalJobs: Int
    let activeJobs: Int
    let jobsBySource: [String: Int]
    let jobsByCity: [String: Int]
    let avgSalaryMin: Double?
    let avgSalaryMax: Double?
    let remoteJobs: Int
    let lastUpdated: Date?
    
    enum CodingKeys: String, CodingKey {
        case totalJobs = "total_jobs"
        case activeJobs = "active_jobs"
        case jobsBySource = "jobs_by_source"
        case jobsByCity = "jobs_by_city"
        case avgSalaryMin = "avg_salary_min"
        case avgSalaryMax = "avg_salary_max"
        case remoteJobs = "remote_jobs"
        case lastUpdated = "last_updated"
    }
}

/// 筛选参数
struct JobSearchFilter {
    var keyword: String = ""
    var city: String?
    var source: String?
    var salaryMin: Int?
    var salaryMax: Int?
    var isRemote: Bool?
    var days: Int = 30
    
    var isEmpty: Bool {
        keyword.isEmpty && city == nil && source == nil && 
        salaryMin == nil && salaryMax == nil && isRemote == nil
    }
    
    mutating func reset() {
        keyword = ""
        city = nil
        source = nil
        salaryMin = nil
        salaryMax = nil
        isRemote = nil
        days = 30
    }
}
