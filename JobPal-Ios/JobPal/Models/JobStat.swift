//
//  JobStat.swift
//  JobPal
//
//  数据分析统计模型
//

import Foundation

// 每日统计数据
struct DailyStat: Identifiable {
    let id = UUID()
    let date: Date
    let applyCount: Int
    let interviewCount: Int
    
    var dateString: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM/dd"
        return formatter.string(from: date)
    }
    
    var weekdayString: String {
        let formatter = DateFormatter()
        let actualLanguage = LanguageManager.shared.actualLanguage
        formatter.locale = Locale(identifier: actualLanguage.rawValue)
        formatter.dateFormat = "E"
        return formatter.string(from: date)
    }
}

// 面试轮次统计
struct InterviewRoundStat: Identifiable {
    let id = UUID()
    let round: Int          // 轮次编号 (1, 2, 3...)
    let count: Int          // 该轮次的职位数量
    
    var displayName: String {
        return String(format: "analytics.funnel.round".localized, round)
    }
}

// 求职统计数据
struct JobStat {
    let wishlistCount: Int      // 愿望清单数
    let appliedCount: Int       // 已申请数
    let repliedCount: Int       // 已回复数（收到面试/反馈）
    let interviewingCount: Int  // 面试中数
    let interviewCount: Int     // 面试次数
    let offerCount: Int         // Offer数
    let rejectedCount: Int      // 已中止数
    let interviewedRejectedCount: Int  // 已中止但有面试记录的数量
    let weeklyApplied: [DailyStat]      // 最近7天申请数据
    let weeklyInterviews: [DailyStat]   // 最近7天面试数据
    
    // 面试轮次统计（动态生成）
    let interviewRoundStats: [InterviewRoundStat]
    
    // 上周数据用于对比
    let lastWeekAppliedCount: Int
    let lastWeekInterviewCount: Int
    let lastWeekOfferCount: Int
    
    // MARK: - 漏斗累计数量（用于漏斗显示）
    // 新的阶段式漏斗：意愿清单 → 已投递 → 有反馈 → 收到面试 → 完成面试 → 已录用
    
    // 漏斗第1层：愿望清单总数（包括已转化的）
    var funnelWishlistTotal: Int {
        return wishlistCount + appliedCount  // 愿望清单 + 已申请 = 曾经加入愿望清单的总数
    }
    
    // 漏斗第2层：已投递总数
    var funnelAppliedTotal: Int {
        return appliedCount  // 所有已申请的职位
    }
    
    // 漏斗第3层：有反馈总数（收到面试 + 收到拒绝）
    var funnelFeedbackTotal: Int {
        return repliedCount  // 所有收到回复的职位（包括面试和拒绝）
    }
    
    // 漏斗第4层：收到面试（有至少一个面试记录的职位）
    var funnelGotInterviewTotal: Int {
        return interviewingCount + offerCount + interviewedRejectedCount
    }
    
    // 漏斗第5层：完成面试（面试状态为已完成的职位数）
    var funnelCompletedInterviewTotal: Int = 0
    
    // 漏斗第6层：已录用总数
    var funnelOfferTotal: Int {
        return offerCount
    }
    
    // 旧的属性保留兼容
    var funnelRepliedTotal: Int {
        return repliedCount
    }
    
    var funnelInterviewingTotal: Int {
        return interviewingCount + offerCount + interviewedRejectedCount
    }
    
    // MARK: - 转化率计算
    
    // 愿望清单 → 已申请 转化率
    var wishlistToAppliedRate: Double {
        guard funnelWishlistTotal > 0 else { return 0 }
        return Double(funnelAppliedTotal) / Double(funnelWishlistTotal) * 100
    }
    
    // 已申请 → 回复 转化率
    var appliedToRepliedRate: Double {
        guard funnelAppliedTotal > 0 else { return 0 }
        return Double(funnelRepliedTotal) / Double(funnelAppliedTotal) * 100
    }
    
    // 回复 → 面试 转化率
    var repliedToInterviewRate: Double {
        guard funnelRepliedTotal > 0 else { return 0 }
        return Double(funnelInterviewingTotal) / Double(funnelRepliedTotal) * 100
    }
    
    // 面试 → Offer 转化率
    var interviewToOfferRate: Double {
        guard funnelInterviewingTotal > 0 else { return 0 }
        return Double(funnelOfferTotal) / Double(funnelInterviewingTotal) * 100
    }
    
    // MARK: - 求职评分计算
    // 评分 = (回复率 * 30) + (面试率 * 40) + (offer率 * 30)
    
    var responseRate: Double {
        guard appliedCount > 0 else { return 0 }
        return Double(repliedCount) / Double(appliedCount)
    }
    
    var interviewRate: Double {
        guard repliedCount > 0 else { return 0 }
        return Double(interviewCount) / Double(repliedCount)
    }
    
    var offerRate: Double {
        guard interviewCount > 0 else { return 0 }
        return Double(offerCount) / Double(interviewCount)
    }
    
    var jobProgressScore: Int {
        let score = (responseRate * 30) + (min(interviewRate, 1.0) * 40) + (offerRate * 30)
        return min(Int(score * 100), 100)
    }
    
    // MARK: - 周对比变化
    
    var weeklyAppliedChange: Double {
        let thisWeekCount = weeklyApplied.reduce(0) { $0 + $1.applyCount }
        guard lastWeekAppliedCount > 0 else {
            return thisWeekCount > 0 ? 100 : 0
        }
        return Double(thisWeekCount - lastWeekAppliedCount) / Double(lastWeekAppliedCount) * 100
    }
    
    var weeklyInterviewChange: Double {
        let thisWeekCount = weeklyInterviews.reduce(0) { $0 + $1.interviewCount }
        guard lastWeekInterviewCount > 0 else {
            return thisWeekCount > 0 ? 100 : 0
        }
        return Double(thisWeekCount - lastWeekInterviewCount) / Double(lastWeekInterviewCount) * 100
    }
    
    var weeklyScoreChange: Double {
        // 简化计算：基于申请和面试的综合变化
        return (weeklyAppliedChange + weeklyInterviewChange) / 2
    }
    
    // MARK: - 洞察规则判断
    
    // 回复率是否偏低 (< 30%)
    var isResponseRateLow: Bool {
        return appliedCount >= 3 && responseRate < 0.3
    }
    
    // 面试推进是否慢 (面试→offer < 20%)
    var isInterviewProgressSlow: Bool {
        return interviewCount >= 3 && offerRate < 0.2
    }
    
    // 本周申请是否不足 (<= 2)
    var isWeeklyApplyInsufficient: Bool {
        let thisWeekCount = weeklyApplied.reduce(0) { $0 + $1.applyCount }
        return thisWeekCount <= 2
    }
    
    // 趋势是否下降 (下降超过50%)
    var isTrendDecreasing: Bool {
        return weeklyAppliedChange < -50 || weeklyInterviewChange < -50
    }
    
    // 是否有数据
    var hasData: Bool {
        return wishlistCount > 0 || appliedCount > 0 || interviewCount > 0 || offerCount > 0
    }
    
    // 本周申请总数
    var thisWeekAppliedCount: Int {
        return weeklyApplied.reduce(0) { $0 + $1.applyCount }
    }
    
    // 本周面试总数
    var thisWeekInterviewCount: Int {
        return weeklyInterviews.reduce(0) { $0 + $1.interviewCount }
    }
    
    // 本周完成的面试数（用于Dashboard显示）
    var thisWeekCompletedInterviewCount: Int {
        return thisWeekCompletedInterviews
    }
    
    // 30天内完成的面试数（用于活跃度评分）
    var last30DaysCompletedInterviewCount: Int = 0
    
    // 30天内新增投递数
    var last30DaysAppliedCount: Int = 0
    
    // 30天内收到回复数
    var last30DaysRepliedCount: Int = 0
    
    // 30天内新增Offer数
    var last30DaysOfferCount: Int = 0
    
    // 本周完成的面试数
    var thisWeekCompletedInterviews: Int = 0
    
    // 是否有连续投递（连续3天以上有投递）
    var hasConsecutiveApplies: Bool = false
    
    // 是否一周无操作
    var isInactiveForWeek: Bool = false
    
    // MARK: - 求职活跃度评分（基于PRD权重）
    // 评分因素：
    // - 新增投递: +10
    // - 收到回复: +10
    // - 完成一次面试: +20
    // - 成功录用: +30
    // - 无操作一周: -10
    // - 连续新增记录: +5
    
    var activityScore: Int {
        var score = 0
        
        // 新增投递 +10 (每个投递，最多计算5个)
        score += min(last30DaysAppliedCount, 5) * 10
        
        // 收到回复 +10 (每个回复，最多计算3个)
        score += min(last30DaysRepliedCount, 3) * 10
        
        // 完成面试 +20 (每次面试，最多计算3次)
        score += min(last30DaysCompletedInterviewCount, 3) * 20
        
        // 成功录用 +30 (每个offer)
        score += last30DaysOfferCount * 30
        
        // 连续新增记录 +5
        if hasConsecutiveApplies {
            score += 5
        }
        
        // 无操作一周 -10
        if isInactiveForWeek {
            score -= 10
        }
        
        // 确保分数在0-100之间
        return max(0, min(score, 100))
    }
}

// MARK: - 洞察类型
enum InsightType: Identifiable {
    case lowResponseRate
    case slowInterviewProgress
    case insufficientApply
    case decreasingTrend
    case goodProgress
    
    var id: String {
        switch self {
        case .lowResponseRate: return "lowResponseRate"
        case .slowInterviewProgress: return "slowInterviewProgress"
        case .insufficientApply: return "insufficientApply"
        case .decreasingTrend: return "decreasingTrend"
        case .goodProgress: return "goodProgress"
        }
    }
    
    var icon: String {
        switch self {
        case .lowResponseRate: return "envelope.badge.shield.half.filled"
        case .slowInterviewProgress: return "tortoise.fill"
        case .insufficientApply: return "arrow.down.circle.fill"
        case .decreasingTrend: return "chart.line.downtrend.xyaxis"
        case .goodProgress: return "checkmark.circle.fill"
        }
    }
    
    var color: String {
        switch self {
        case .lowResponseRate: return "FF9500"
        case .slowInterviewProgress: return "FF3B30"
        case .insufficientApply: return "FF9500"
        case .decreasingTrend: return "FF3B30"
        case .goodProgress: return "34C759"
        }
    }
}

// MARK: - 行动建议类型
enum ActionType: Identifiable {
    case addApplication
    case reviewInterview
    case checkResume
    case viewWishlist
    
    var id: String {
        switch self {
        case .addApplication: return "addApplication"
        case .reviewInterview: return "reviewInterview"
        case .checkResume: return "checkResume"
        case .viewWishlist: return "viewWishlist"
        }
    }
    
    var icon: String {
        switch self {
        case .addApplication: return "plus.circle.fill"
        case .reviewInterview: return "doc.text.magnifyingglass"
        case .checkResume: return "doc.fill"
        case .viewWishlist: return "star.fill"
        }
    }
    
    var color: String {
        switch self {
        case .addApplication: return "007AFF"
        case .reviewInterview: return "5856D6"
        case .checkResume: return "FF9500"
        case .viewWishlist: return "34C759"
        }
    }
}

/// Counts and destinations share the same record selection. No inferred funnel history.
struct LocalAnalyticsSnapshot {
    enum Filter: Hashable {
        case all, stage(ApplicationStage), withInterview, completedInterview
        case appliedDay(Date), interviewDay(Date)
    }
    let jobs: [Job]
    let interviews: [Interview]
    let calendar: Calendar
    let today: Date

    init(jobs: [Job], interviews: [Interview], now: Date = Date(), calendar: Calendar = .current) {
        self.jobs = jobs.filter { !$0.isArchived }
        let ids = Set(self.jobs.map(\.id))
        self.interviews = interviews.filter { ids.contains($0.jobId) && $0.status != .canceled }
        self.calendar = calendar
        self.today = calendar.startOfDay(for: now)
    }

    var days: [Date] { (0..<7).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) } }
    func records(_ filter: Filter) -> [Job] {
        let ids: Set<UUID>?
        switch filter {
        case .withInterview: ids = Set(interviews.map(\.jobId))
        case .completedInterview: ids = Set(interviews.filter { $0.status == .completed }.map(\.jobId))
        case .interviewDay(let date): ids = Set(interviews.filter { calendar.isDate($0.date, inSameDayAs: date) }.map(\.jobId))
        default: ids = nil
        }
        return jobs.filter { job in
            if let ids { return ids.contains(job.id) }
            switch filter {
            case .stage(let stage): return job.detailedStage == stage
            case .appliedDay(let date): return job.applicationDate.map { calendar.isDate($0, inSameDayAs: date) } ?? false
            default: return true
            }
        }
    }
    func interviewCount(on day: Date) -> Int { interviews.filter { calendar.isDate($0.date, inSameDayAs: day) }.count }
}
