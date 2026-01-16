//
//  JobMatchingService.swift
//  JobPal
//
//  职位匹配算法服务 - 根据用户求职意向智能匹配职位
//

import Foundation

/// 匹配结果
struct JobMatchResult: Identifiable {
    let id: Int
    let job: JobListingItem
    let matchScore: Double          // 总匹配分数 (0-100)
    let cityMatch: Bool             // 城市是否匹配
    let positionScore: Double       // 岗位匹配度 (0-100)
    let salaryScore: Double         // 薪资匹配度 (0-100)
    let matchDetails: MatchDetails  // 匹配详情
    
    /// 匹配等级
    var matchLevel: MatchLevel {
        if matchScore >= 80 { return .excellent }
        if matchScore >= 60 { return .good }
        if matchScore >= 40 { return .fair }
        return .low
    }
}

/// 匹配等级
enum MatchLevel: String {
    case excellent = "excellent"  // 优秀匹配 80+
    case good = "good"            // 良好匹配 60-79
    case fair = "fair"            // 一般匹配 40-59
    case low = "low"              // 较低匹配 <40
    
    var displayName: String {
        switch self {
        case .excellent: return "极佳匹配"
        case .good: return "良好匹配"
        case .fair: return "一般匹配"
        case .low: return "匹配度低"
        }
    }
    
    var color: String {
        switch self {
        case .excellent: return "34C759"  // 绿色
        case .good: return "007AFF"       // 蓝色
        case .fair: return "FF9500"       // 橙色
        case .low: return "8E8E93"        // 灰色
        }
    }
}

/// 匹配详情
struct MatchDetails {
    let cityMatched: Bool
    let positionKeywords: [String]   // 匹配到的岗位关键词
    let salaryInRange: Bool
    let salaryDiff: Int?             // 薪资差距（K）
}

/// 职位匹配服务
class JobMatchingService {
    static let shared = JobMatchingService()
    
    private init() {}
    
    // MARK: - 权重配置
    
    /// 城市匹配权重 - 强制匹配，不匹配则大幅降低分数
    private let cityWeight: Double = 40.0
    
    /// 岗位匹配权重 - 高权重
    private let positionWeight: Double = 40.0
    
    /// 薪资匹配权重 - 较低权重（大部分人可谈）
    private let salaryWeight: Double = 20.0
    
    // MARK: - 岗位关键词映射
    
    /// 岗位关键词同义词/相关词映射
    private let positionKeywordMap: [String: [String]] = [
        // 开发类
        "ios": ["ios", "swift", "objective-c", "苹果", "apple", "移动开发", "客户端"],
        "android": ["android", "安卓", "kotlin", "java", "移动开发", "客户端"],
        "前端": ["前端", "frontend", "web", "vue", "react", "angular", "javascript", "typescript", "h5", "小程序"],
        "后端": ["后端", "backend", "java", "python", "go", "golang", "php", "node", "服务端", "服务器"],
        "全栈": ["全栈", "fullstack", "full-stack", "前后端"],
        "java": ["java", "spring", "springboot", "后端", "服务端"],
        "python": ["python", "django", "flask", "fastapi", "后端", "数据"],
        "go": ["go", "golang", "后端", "云原生"],
        "c++": ["c++", "cpp", "c语言", "嵌入式", "底层"],
        "rust": ["rust", "系统编程"],
        
        // 数据类
        "数据分析": ["数据分析", "data analyst", "bi", "数据运营", "数据挖掘"],
        "数据工程": ["数据工程", "data engineer", "etl", "数据仓库", "大数据"],
        "算法": ["算法", "机器学习", "深度学习", "ai", "人工智能", "nlp", "cv", "推荐"],
        
        // 产品/设计类
        "产品经理": ["产品经理", "pm", "product manager", "产品", "需求"],
        "ui设计": ["ui", "ux", "设计师", "视觉设计", "交互设计", "界面设计"],
        
        // 运维/测试类
        "运维": ["运维", "devops", "sre", "系统管理", "linux"],
        "测试": ["测试", "qa", "质量", "自动化测试", "测试开发"],
        
        // 管理类
        "技术总监": ["技术总监", "cto", "技术负责人", "架构师"],
        "项目经理": ["项目经理", "项目管理", "pmo"],
        "团队leader": ["leader", "主管", "经理", "负责人", "团队管理"]
    ]
    
    // MARK: - 公开方法
    
    /// 计算职位匹配结果
    /// - Parameters:
    ///   - jobs: 职位列表
    ///   - intention: 用户求职意向
    /// - Returns: 排序后的匹配结果
    func matchJobs(_ jobs: [JobListingItem], with intention: JobIntention?) -> [JobMatchResult] {
        guard let intention = intention, intention.hasAnyContent else {
            // 没有求职意向，返回原始顺序，匹配分数为0
            return jobs.map { job in
                JobMatchResult(
                    id: job.id,
                    job: job,
                    matchScore: 0,
                    cityMatch: true,
                    positionScore: 0,
                    salaryScore: 0,
                    matchDetails: MatchDetails(
                        cityMatched: true,
                        positionKeywords: [],
                        salaryInRange: true,
                        salaryDiff: nil
                    )
                )
            }
        }
        
        // 计算每个职位的匹配分数
        var results = jobs.map { job in
            calculateMatch(job: job, intention: intention)
        }
        
        // 按匹配分数降序排序
        results.sort { $0.matchScore > $1.matchScore }
        
        return results
    }
    
    /// 筛选并排序职位（用于换一批功能）
    /// - Parameters:
    ///   - jobs: 职位列表
    ///   - intention: 用户求职意向
    ///   - excludeIds: 要排除的职位ID
    ///   - batchSize: 每批数量
    /// - Returns: 新的一批职位
    func getNextBatch(
        from jobs: [JobListingItem],
        with intention: JobIntention?,
        excludeIds: Set<Int>,
        batchSize: Int = 20
    ) -> [JobMatchResult] {
        // 过滤掉已展示的职位
        let filteredJobs = jobs.filter { !excludeIds.contains($0.id) }
        
        // 计算匹配并排序
        let matched = matchJobs(filteredJobs, with: intention)
        
        // 返回指定数量
        return Array(matched.prefix(batchSize))
    }
    
    // MARK: - 私有方法
    
    /// 计算单个职位的匹配分数
    private func calculateMatch(job: JobListingItem, intention: JobIntention) -> JobMatchResult {
        // 1. 城市匹配（强制匹配）
        let cityMatch = calculateCityMatch(job: job, intention: intention)
        
        // 2. 岗位匹配
        let (positionScore, matchedKeywords) = calculatePositionMatch(job: job, intention: intention)
        
        // 3. 薪资匹配
        let (salaryScore, salaryInRange, salaryDiff) = calculateSalaryMatch(job: job, intention: intention)
        
        // 4. 计算总分
        var totalScore: Double = 0
        
        // 城市匹配是强制条件
        if cityMatch {
            totalScore += cityWeight
        } else {
            // 城市不匹配，总分大幅降低（只给10%的城市分）
            totalScore += cityWeight * 0.1
        }
        
        // 岗位分数
        totalScore += positionScore * (positionWeight / 100.0)
        
        // 薪资分数
        totalScore += salaryScore * (salaryWeight / 100.0)
        
        let matchDetails = MatchDetails(
            cityMatched: cityMatch,
            positionKeywords: matchedKeywords,
            salaryInRange: salaryInRange,
            salaryDiff: salaryDiff
        )
        
        return JobMatchResult(
            id: job.id,
            job: job,
            matchScore: min(100, totalScore),
            cityMatch: cityMatch,
            positionScore: positionScore,
            salaryScore: salaryScore,
            matchDetails: matchDetails
        )
    }
    
    /// 计算城市匹配
    private func calculateCityMatch(job: JobListingItem, intention: JobIntention) -> Bool {
        // 如果用户没有设置城市偏好，视为匹配
        guard !intention.workCities.isEmpty else { return true }
        
        // 如果职位没有城市信息，视为不匹配
        guard let jobCities = job.city, !jobCities.isEmpty else { return false }
        
        // 远程工作视为匹配任何城市
        if job.isRemote { return true }
        
        // 检查职位的任一城市是否在用户偏好列表中
        for jobCity in jobCities {
            let normalizedJobCity = normalizeCity(jobCity)
            
            for preferredCity in intention.workCities {
                let normalizedPreferred = normalizeCity(preferredCity)
                if normalizedJobCity.contains(normalizedPreferred) ||
                   normalizedPreferred.contains(normalizedJobCity) {
                    return true
                }
            }
        }
        
        return false
    }
    
    /// 标准化城市名称
    private func normalizeCity(_ city: String) -> String {
        var normalized = city.lowercased()
        // 移除常见后缀
        let suffixes = ["市", "省", "区", "县"]
        for suffix in suffixes {
            if normalized.hasSuffix(suffix) {
                normalized = String(normalized.dropLast(suffix.count))
            }
        }
        return normalized
    }
    
    /// 计算岗位匹配度
    private func calculatePositionMatch(job: JobListingItem, intention: JobIntention) -> (Double, [String]) {
        // 如果用户没有设置岗位偏好，返回中等分数
        guard !intention.position.isEmpty else { return (50, []) }
        
        let userPosition = intention.position.lowercased()
        let jobTitle = job.title.lowercased()
        let jobTags = job.tags?.map { $0.lowercased() } ?? []
        
        var matchedKeywords: [String] = []
        var score: Double = 0
        
        // 1. 直接匹配（最高分）
        if jobTitle.contains(userPosition) || userPosition.contains(jobTitle) {
            score = 100
            matchedKeywords.append(intention.position)
            return (score, matchedKeywords)
        }
        
        // 2. 关键词匹配
        // 获取用户岗位的相关关键词
        var userKeywords: Set<String> = [userPosition]
        for (key, synonyms) in positionKeywordMap {
            if userPosition.contains(key) || synonyms.contains(where: { userPosition.contains($0) }) {
                userKeywords.formUnion(synonyms)
            }
        }
        
        // 检查职位标题和标签中的关键词匹配
        var matchCount = 0
        for keyword in userKeywords {
            if jobTitle.contains(keyword) {
                matchCount += 2  // 标题匹配权重更高
                matchedKeywords.append(keyword)
            }
            for tag in jobTags {
                if tag.contains(keyword) || keyword.contains(tag) {
                    matchCount += 1
                    if !matchedKeywords.contains(keyword) {
                        matchedKeywords.append(keyword)
                    }
                }
            }
        }
        
        // 根据匹配数量计算分数
        if matchCount >= 4 {
            score = 90
        } else if matchCount >= 3 {
            score = 75
        } else if matchCount >= 2 {
            score = 60
        } else if matchCount >= 1 {
            score = 40
        } else {
            score = 10
        }
        
        return (score, matchedKeywords)
    }

    
    /// 计算薪资匹配度
    private func calculateSalaryMatch(job: JobListingItem, intention: JobIntention) -> (Double, Bool, Int?) {
        // 如果用户没有设置薪资偏好，返回满分
        let userMin = intention.salaryRange.min
        let userMax = intention.salaryRange.max
        
        if userMin == 0 && userMax == 0 {
            return (100, true, nil)
        }
        
        // 如果职位没有薪资信息，返回中等分数
        guard let jobMin = job.salaryMin, let jobMax = job.salaryMax else {
            return (60, true, nil)  // 面议的职位给中等分数
        }
        
        // 转换为K单位
        let jobMinK = jobMin / 1000
        let jobMaxK = jobMax / 1000
        
        // 计算薪资范围重叠度
        let overlapMin = max(userMin, jobMinK)
        let overlapMax = min(userMax, jobMaxK)
        
        if overlapMin <= overlapMax {
            // 有重叠，计算重叠比例
            let userRange = max(1, userMax - userMin)
            let overlapRange = overlapMax - overlapMin
            let overlapRatio = Double(overlapRange) / Double(userRange)
            
            // 重叠越多分数越高
            let score = 60 + overlapRatio * 40
            return (score, true, nil)
        } else {
            // 没有重叠，计算差距
            var diff: Int
            var score: Double
            
            if jobMinK > userMax {
                // 职位薪资高于期望
                diff = jobMinK - userMax
                // 高于期望也可以接受，但分数略低
                score = max(30, 60 - Double(diff) * 2)
            } else {
                // 职位薪资低于期望
                diff = userMin - jobMaxK
                // 低于期望，分数更低
                score = max(10, 50 - Double(diff) * 3)
            }
            
            return (score, false, diff)
        }
    }
}

// MARK: - 扩展 JobListingItem 支持匹配显示

extension JobListingItem {
    /// 创建带匹配信息的副本
    func withMatchResult(_ result: JobMatchResult) -> JobListingItemWithMatch {
        JobListingItemWithMatch(item: self, matchResult: result)
    }
}

/// 带匹配信息的职位项
struct JobListingItemWithMatch: Identifiable {
    let item: JobListingItem
    let matchResult: JobMatchResult
    
    var id: Int { item.id }
    
    /// 匹配分数显示文本
    var matchScoreText: String {
        String(format: "%.0f%%", matchResult.matchScore)
    }
    
    /// 是否显示匹配标签
    var shouldShowMatchBadge: Bool {
        matchResult.matchScore > 0
    }
}
