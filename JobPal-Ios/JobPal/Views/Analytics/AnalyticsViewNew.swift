//
//  AnalyticsViewNew.swift
//  JobPal
//
//  数据分析页面 - 重构版
//

import SwiftUI

struct AnalyticsViewNew: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var showAddJobView = false
    @State private var showInterviewStats = false
    @State private var selectedJobForInterview: Job? = nil
    @State private var showJobDetail = false
    @Binding var selectedTab: Int
    
    // 计算统计数据
    private var jobStat: JobStat {
        calculateJobStat()
    }
    
    // 获取即将到来的面试（未来最近的一场）
    private var upcomingInterview: Interview? {
        let now = Date()
        let archivedJobIds = Set(dataManager.jobs.filter { $0.isArchived }.map { $0.id })
        return dataManager.interviews
            .filter { !archivedJobIds.contains($0.jobId) && $0.date > now && $0.status == .scheduled }
            .sorted { $0.date < $1.date }
            .first
    }
    
    // 获取即将到来面试对应的职位
    private var upcomingInterviewJob: Job? {
        guard let interview = upcomingInterview else { return nil }
        return dataManager.jobs.first { $0.id == interview.jobId }
    }
    
    var body: some View {
        if dataManager.currentMode == .publicTrack {
            PublicTrackAnalyticsView()
                .environmentObject(dataManager)
        } else {
        ZStack {
            Color.background
                .ignoresSafeArea(.all, edges: .bottom)
            
            ScrollView {
                VStack(spacing: 16) {
                    // 标题
                    HStack {
                        Text("analytics.page.title".localized)
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(Color.primaryText)
                        
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    
                    if jobStat.hasData {
                        // 模块1：求职总览 Dashboard（方案A改版）
                        DashboardOverviewView(
                            stat: jobStat,
                            upcomingInterview: upcomingInterview,
                            upcomingJob: upcomingInterviewJob,
                            onInterviewTap: {
                                if let job = upcomingInterviewJob {
                                    selectedJobForInterview = job
                                    showJobDetail = true
                                }
                            }
                        )
                        .padding(.horizontal, 16)
                        
                        // 模块2：面试统计入口
                        InterviewStatsEntryCard(showInterviewStats: $showInterviewStats)
                            .padding(.horizontal, 16)
                        
                        // 模块3：求职漏斗
                        ApplicationFunnelView(stat: jobStat)
                            .padding(.horizontal, 16)

                        if TrackerFeatureFlags.releaseCAdvancedOrganization && dataManager.isSubscriptionActive {
                            AdvancedConversionDimensionsView(jobs: dataManager.jobs, resumes: dataManager.resumes)
                                .padding(.horizontal, 16)
                        }
                        
                        // 模块4：趋势图
                        TrendChartView(stat: jobStat)
                            .padding(.horizontal, 16)
                        
                        // 模块5：求职洞察
                        InsightsView(stat: jobStat)
                            .padding(.horizontal, 16)
                        
                        // 模块6：下一步行动建议
                        NextStepsView(
                            stat: jobStat,
                            showAddJobView: $showAddJobView,
                            selectedTab: $selectedTab
                        )
                        .padding(.horizontal, 16)
                    } else {
                        // 空状态
                        EmptyAnalyticsView(showAddJobView: $showAddJobView)
                            .padding(.horizontal, 16)
                    }
                    
                    // 底部间距
                    Spacer(minLength: 120)
                }
                .padding(.top, 8)
            }
        }
        .sheet(isPresented: $showAddJobView) {
            NavigationView {
                AddJobView()
                    .environmentObject(dataManager)
            }
        }
        .sheet(isPresented: $showInterviewStats) {
            NavigationView {
                InterviewStatsView()
                    .environmentObject(dataManager)
            }
        }
        .refreshOnLanguageChange()
        .sheet(isPresented: $showJobDetail) {
            if let job = selectedJobForInterview {
                NavigationView {
                    JobDetailView(job: job)
                        .environmentObject(dataManager)
                }
            }
        }
        }
    }
    
    // MARK: - 计算统计数据
    private func calculateJobStat() -> JobStat {
        // 过滤已归档的职位，归档数据不参与统计
        let jobs = dataManager.jobs.filter { !$0.isArchived }
        // 过滤已归档职位的面试记录
        let archivedJobIds = Set(dataManager.jobs.filter { $0.isArchived }.map { $0.id })
        let interviews = dataManager.interviews.filter { !archivedJobIds.contains($0.jobId) }
        
        // 漏斗统计 - 累计逻辑
        // 愿望清单：仅 wishlist 状态
        let wishlistCount = jobs.filter { $0.status == .wishlist }.count
        
        // 已申请：所有非 wishlist 的职位（已经提交申请的）
        let appliedJobs = jobs.filter { $0.status != .wishlist }
        let appliedCount = appliedJobs.count
        
        // 已回复/有反馈：有面试记录的职位，或状态为 interviewing/offer/rejected
        let repliedJobs = appliedJobs.filter { job in
            let hasInterview = interviews.contains { $0.jobId == job.id }
            return hasInterview || job.status == .interviewing || job.status == .offer || job.status == .rejected
        }
        let repliedCount = repliedJobs.count
        
        // 面试中：当前状态为 interviewing 的职位
        let interviewingCount = jobs.filter { $0.status == .interviewing }.count
        
        // 已录用：状态为 offer 的职位
        let offerCount = jobs.filter { $0.status == .offer }.count
        
        // 已中止
        let rejectedCount = jobs.filter { $0.status == .rejected }.count
        
        // 已中止但有面试记录的职位数量
        let interviewedRejectedCount = jobs.filter { job in
            job.status == .rejected && interviews.contains { $0.jobId == job.id }
        }.count
        
        // 面试次数（用于评分计算）
        let interviewCount = interviews.count
        
        // 计算最近7天的数据
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        
        var weeklyApplied: [DailyStat] = []
        var weeklyInterviews: [DailyStat] = []
        
        for dayOffset in (0..<7).reversed() {
            guard let date = calendar.date(byAdding: .day, value: -dayOffset, to: today) else { continue }
            let nextDate = calendar.date(byAdding: .day, value: 1, to: date) ?? date
            
            // 当天申请数
            let applyCount = jobs.filter { job in
                guard let appDate = job.applicationDate else { return false }
                return appDate >= date && appDate < nextDate
            }.count
            
            // 当天面试数
            let interviewDayCount = interviews.filter { interview in
                let interviewDate = calendar.startOfDay(for: interview.date)
                return interviewDate == date
            }.count
            
            weeklyApplied.append(DailyStat(date: date, applyCount: applyCount, interviewCount: 0))
            weeklyInterviews.append(DailyStat(date: date, applyCount: 0, interviewCount: interviewDayCount))
        }
        
        // 计算上周数据
        var lastWeekAppliedCount = 0
        var lastWeekInterviewCount = 0
        
        for dayOffset in 7..<14 {
            guard let date = calendar.date(byAdding: .day, value: -dayOffset, to: today) else { continue }
            let nextDate = calendar.date(byAdding: .day, value: 1, to: date) ?? date
            
            lastWeekAppliedCount += jobs.filter { job in
                guard let appDate = job.applicationDate else { return false }
                return appDate >= date && appDate < nextDate
            }.count
            
            lastWeekInterviewCount += interviews.filter { interview in
                let interviewDate = calendar.startOfDay(for: interview.date)
                return interviewDate == date
            }.count
        }
        
        // 计算面试轮次统计
        let interviewRoundStats = calculateInterviewRoundStats(jobs: jobs, interviews: interviews)
        
        // ========== 新增：计算活跃度评分相关数据 ==========
        
        // 30天前的日期
        guard let thirtyDaysAgo = calendar.date(byAdding: .day, value: -30, to: today) else {
            return createJobStat(
                wishlistCount: wishlistCount, appliedCount: appliedCount, repliedCount: repliedCount,
                interviewingCount: interviewingCount, interviewCount: interviewCount, offerCount: offerCount,
                rejectedCount: rejectedCount, interviewedRejectedCount: interviewedRejectedCount,
                weeklyApplied: weeklyApplied, weeklyInterviews: weeklyInterviews,
                interviewRoundStats: interviewRoundStats, lastWeekAppliedCount: lastWeekAppliedCount,
                lastWeekInterviewCount: lastWeekInterviewCount
            )
        }
        
        // 30天内新增投递数
        let last30DaysAppliedCount = jobs.filter { job in
            guard let appDate = job.applicationDate else { return false }
            return appDate >= thirtyDaysAgo
        }.count
        
        // 30天内收到回复数（有面试记录或状态变更的职位）
        let last30DaysRepliedCount = jobs.filter { job in
            guard let appDate = job.applicationDate, appDate >= thirtyDaysAgo else { return false }
            let hasInterview = interviews.contains { $0.jobId == job.id }
            return hasInterview || job.status == .interviewing || job.status == .offer || job.status == .rejected
        }.count
        
        // 30天内完成的面试数
        let last30DaysCompletedInterviewCount = interviews.filter { interview in
            interview.date >= thirtyDaysAgo && interview.status == .completed
        }.count
        
        // 30天内新增Offer数
        let last30DaysOfferCount = jobs.filter { job in
            job.status == .offer && (job.statusUpdatedAt ?? job.createdAt) >= thirtyDaysAgo
        }.count
        
        // 本周完成的面试数
        guard let sevenDaysAgo = calendar.date(byAdding: .day, value: -7, to: today) else {
            return createJobStat(
                wishlistCount: wishlistCount, appliedCount: appliedCount, repliedCount: repliedCount,
                interviewingCount: interviewingCount, interviewCount: interviewCount, offerCount: offerCount,
                rejectedCount: rejectedCount, interviewedRejectedCount: interviewedRejectedCount,
                weeklyApplied: weeklyApplied, weeklyInterviews: weeklyInterviews,
                interviewRoundStats: interviewRoundStats, lastWeekAppliedCount: lastWeekAppliedCount,
                lastWeekInterviewCount: lastWeekInterviewCount
            )
        }
        
        let thisWeekCompletedInterviews = interviews.filter { interview in
            interview.date >= sevenDaysAgo && interview.status == .completed
        }.count
        
        // 检查是否有连续投递（连续3天以上有投递）
        var consecutiveDays = 0
        var maxConsecutiveDays = 0
        for i in 0..<7 {
            guard let date = calendar.date(byAdding: .day, value: -i, to: today) else { continue }
            let nextDate = calendar.date(byAdding: .day, value: 1, to: date) ?? date
            
            let hasApply = jobs.contains { job in
                guard let appDate = job.applicationDate else { return false }
                return appDate >= date && appDate < nextDate
            }
            
            if hasApply {
                consecutiveDays += 1
                maxConsecutiveDays = max(maxConsecutiveDays, consecutiveDays)
            } else {
                consecutiveDays = 0
            }
        }
        let hasConsecutiveApplies = maxConsecutiveDays >= 3
        
        // 检查是否一周无操作
        let thisWeekApplyCount = weeklyApplied.reduce(0) { $0 + $1.applyCount }
        let thisWeekInterviewCount = weeklyInterviews.reduce(0) { $0 + $1.interviewCount }
        let isInactiveForWeek = thisWeekApplyCount == 0 && thisWeekInterviewCount == 0
        
        // 创建包含活跃度数据的JobStat
        var stat = JobStat(
            wishlistCount: wishlistCount,
            appliedCount: appliedCount,
            repliedCount: repliedCount,
            interviewingCount: interviewingCount,
            interviewCount: interviewCount,
            offerCount: offerCount,
            rejectedCount: rejectedCount,
            interviewedRejectedCount: interviewedRejectedCount,
            weeklyApplied: weeklyApplied,
            weeklyInterviews: weeklyInterviews,
            interviewRoundStats: interviewRoundStats,
            lastWeekAppliedCount: lastWeekAppliedCount,
            lastWeekInterviewCount: lastWeekInterviewCount,
            lastWeekOfferCount: 0
        )
        
        // 设置活跃度评分相关数据
        stat.last30DaysAppliedCount = last30DaysAppliedCount
        stat.last30DaysRepliedCount = last30DaysRepliedCount
        stat.last30DaysCompletedInterviewCount = last30DaysCompletedInterviewCount
        stat.last30DaysOfferCount = last30DaysOfferCount
        stat.thisWeekCompletedInterviews = thisWeekCompletedInterviews
        stat.hasConsecutiveApplies = hasConsecutiveApplies
        stat.isInactiveForWeek = isInactiveForWeek
        
        // 计算完成面试的职位数（用于漏斗）
        // 统计有至少一个已完成面试记录的职位数
        let completedInterviewJobIds = Set(interviews.filter { $0.status == .completed }.map { $0.jobId })
        stat.funnelCompletedInterviewTotal = completedInterviewJobIds.count
        
        return stat
    }
    
    // 辅助函数：创建基础JobStat
    private func createJobStat(
        wishlistCount: Int, appliedCount: Int, repliedCount: Int,
        interviewingCount: Int, interviewCount: Int, offerCount: Int,
        rejectedCount: Int, interviewedRejectedCount: Int,
        weeklyApplied: [DailyStat], weeklyInterviews: [DailyStat],
        interviewRoundStats: [InterviewRoundStat], lastWeekAppliedCount: Int,
        lastWeekInterviewCount: Int
    ) -> JobStat {
        return JobStat(
            wishlistCount: wishlistCount,
            appliedCount: appliedCount,
            repliedCount: repliedCount,
            interviewingCount: interviewingCount,
            interviewCount: interviewCount,
            offerCount: offerCount,
            rejectedCount: rejectedCount,
            interviewedRejectedCount: interviewedRejectedCount,
            weeklyApplied: weeklyApplied,
            weeklyInterviews: weeklyInterviews,
            interviewRoundStats: interviewRoundStats,
            lastWeekAppliedCount: lastWeekAppliedCount,
            lastWeekInterviewCount: lastWeekInterviewCount,
            lastWeekOfferCount: 0
        )
    }
    
    // 计算面试轮次统计
    private func calculateInterviewRoundStats(jobs: [Job], interviews: [Interview]) -> [InterviewRoundStat] {
        // 按职位分组面试记录
        let interviewsByJob = Dictionary(grouping: interviews) { $0.jobId }
        
        // 计算每个职位的最大面试轮次
        var roundCounts: [Int: Int] = [:] // round -> count
        
        for (_, jobInterviews) in interviewsByJob {
            // 按日期排序，确定轮次
            let sortedInterviews = jobInterviews.sorted { $0.date < $1.date }
            let maxRound = sortedInterviews.count
            
            // 该职位达到了第 maxRound 轮，意味着它经历了 1, 2, ..., maxRound 轮
            for round in 1...maxRound {
                roundCounts[round, default: 0] += 1
            }
        }
        
        // 转换为数组并排序
        let stats = roundCounts.map { InterviewRoundStat(round: $0.key, count: $0.value) }
            .sorted { $0.round < $1.round }
        
        return stats
    }
}

// MARK: - 空状态视图
struct EmptyAnalyticsView: View {
    @Binding var showAddJobView: Bool
    
    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            
            // 图标
            ZStack {
                Circle()
                    .fill(Color(hex: "007AFF").opacity(0.1))
                    .frame(width: 100, height: 100)
                
                Image(systemName: "chart.bar.doc.horizontal")
                    .font(.system(size: 40))
                    .foregroundColor(Color(hex: "007AFF"))
            }
            
            // 文字
            VStack(spacing: 8) {
                Text("analytics.empty.title".localized)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(Color.primaryText)
                
                Text("analytics.empty.subtitle".localized)
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
                    .multilineTextAlignment(.center)
            }
            
            // 按钮
            Button(action: {
                showAddJobView = true
            }) {
                HStack {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 16))
                    
                    Text("analytics.empty.add.job".localized)
                        .font(.system(size: 16, weight: .medium))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .background(Color(hex: "007AFF"))
                .cornerRadius(12)
            }
            
            Spacer()
        }
        .frame(minHeight: 400)
    }
}

// MARK: - 面试统计入口卡片

struct InterviewStatsEntryCard: View {
    @Binding var showInterviewStats: Bool
    
    var body: some View {
        Button(action: {
            showInterviewStats = true
        }) {
            HStack(spacing: 16) {
                // 图标
                ZStack {
                    Circle()
                        .fill(Color(hex: "007AFF").opacity(0.15))
                        .frame(width: 50, height: 50)
                    
                    Image(systemName: "chart.bar.xaxis")
                        .font(.system(size: 22))
                        .foregroundColor(Color(hex: "007AFF"))
                }
                
                // 文字内容
                VStack(alignment: .leading, spacing: 4) {
                    Text("interview.stats.entry.title".localized)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(Color.primaryText)
                    
                    Text("interview.stats.entry.subtitle".localized)
                        .font(.system(size: 13))
                        .foregroundColor(Color.secondaryText)
                        .lineLimit(2)
                }
                
                Spacer()
                
                // 箭头
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Color.tertiaryText)
            }
            .padding(16)
            .background(Color.secondaryBackground)
            .cornerRadius(16)
            .shadow(color: Color.black.opacity(0.05), radius: 4, x: 0, y: 2)
        }
        .buttonStyle(PlainButtonStyle())
    }
}
