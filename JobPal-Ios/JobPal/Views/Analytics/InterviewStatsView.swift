//
//  InterviewStatsView.swift
//  JobPal
//
//  面试统计页面
//

import SwiftUI

struct InterviewStatsView: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    
    // 计算面试统计数据
    private var stats: InterviewStats {
        calculateStats()
    }
    
    var body: some View {
        ZStack {
            Color.background
                .ignoresSafeArea()
            
            ScrollView {
                VStack(spacing: 16) {
                    if stats.totalInterviews > 0 {
                        // 模块1：面试概览
                        InterviewSummaryCard(stats: stats)
                        
                        // 模块2：面试类型统计
                        InterviewTypeChart(stats: stats)
                        
                        // 模块3：按公司统计
                        CompanyStatsView(stats: stats)
                        
                        // 模块4：按岗位统计
                        JobTitleStatsView(stats: stats)
                        
                        // 模块5：面试轮次表现
                        StagePerformanceView(stats: stats)
                        
                        // 模块6：时间趋势分析
                        InterviewTrendChart(stats: stats)
                    } else {
                        // 空状态
                        EmptyInterviewStatsView()
                    }
                    
                    Spacer(minLength: 40)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
        }
        .navigationTitle("interview.stats.title".localized)
        .navigationBarTitleDisplayMode(.inline)
    }
    
    // 计算统计数据
    private func calculateStats() -> InterviewStats {
        // 过滤已归档的职位，归档数据不参与统计
        let archivedJobIds = Set(dataManager.jobs.filter { $0.isArchived }.map { $0.id })
        let interviews = dataManager.interviews.filter { !archivedJobIds.contains($0.jobId) }
        let jobs = dataManager.jobs.filter { !$0.isArchived }
        
        // 总面试次数
        let totalInterviews = interviews.count
        
        // 通过次数（成功）
        let passCount = interviews.filter { $0.result == .success }.count
        
        // 失败次数
        let failCount = interviews.filter { $0.result == .failure }.count
        
        // 通过率
        let completedInterviews = interviews.filter { $0.result == .success || $0.result == .failure }
        let passRate = completedInterviews.isEmpty ? 0 : Double(passCount) / Double(completedInterviews.count) * 100
        
        // 最近一次面试
        let recentInterview = interviews.sorted { $0.date > $1.date }.first
        
        // 按类型统计
        var typeStats: [String: Int] = [:]
        for interview in interviews {
            let typeName = interview.typeDisplayName
            typeStats[typeName, default: 0] += 1
        }
        
        // 按公司统计
        var companyStats: [String: CompanyStat] = [:]
        for interview in interviews {
            let company = interview.companyName
            if companyStats[company] == nil {
                companyStats[company] = CompanyStat(company: company, interviewCount: 0, passCount: 0, hasOffer: false)
            }
            companyStats[company]?.interviewCount += 1
            if interview.result == .success {
                companyStats[company]?.passCount += 1
            }
        }
        // 检查是否有录用
        for job in jobs where job.status == .offer {
            if companyStats[job.companyName] != nil {
                companyStats[job.companyName]?.hasOffer = true
            }
        }
        
        // 按岗位统计
        var jobTitleStats: [String: JobTitleStat] = [:]
        for interview in interviews {
            let title = interview.jobTitle
            if jobTitleStats[title] == nil {
                jobTitleStats[title] = JobTitleStat(jobTitle: title, interviewCount: 0, passCount: 0)
            }
            jobTitleStats[title]?.interviewCount += 1
            if interview.result == .success {
                jobTitleStats[title]?.passCount += 1
            }
        }
        
        // 面试轮次统计（根据每个职位的面试顺序自动判断轮次）
        var stageStats: [String: StageStat] = [:]
        
        // 按职位分组面试记录
        var interviewsByJob: [UUID: [Interview]] = [:]
        for interview in interviews {
            interviewsByJob[interview.jobId, default: []].append(interview)
        }
        
        // 对每个职位的面试按日期排序，并分配轮次
        let stageNames = ["interview.stats.stage.round1".localized,
                          "interview.stats.stage.round2".localized,
                          "interview.stats.stage.round3".localized,
                          "interview.stats.stage.round4".localized,
                          "interview.stats.stage.round5".localized]
        
        for (_, jobInterviews) in interviewsByJob {
            // 按日期排序
            let sortedInterviews = jobInterviews.sorted { $0.date < $1.date }
            
            for (index, interview) in sortedInterviews.enumerated() {
                // 获取轮次名称（一面、二面、三面...）
                let stageName = index < stageNames.count ? stageNames[index] : "interview.stats.stage.roundN".localized(with: index + 1)
                
                if stageStats[stageName] == nil {
                    stageStats[stageName] = StageStat(stage: stageName, totalCount: 0, passCount: 0, order: index)
                }
                stageStats[stageName]?.totalCount += 1
                if interview.result == .success {
                    stageStats[stageName]?.passCount += 1
                }
            }
        }
        
        // 按月份统计趋势
        var monthlyStats: [MonthStat] = []
        let calendar = Calendar.current
        let now = Date()
        
        for monthOffset in (0..<6).reversed() {
            guard let monthDate = calendar.date(byAdding: .month, value: -monthOffset, to: now) else { continue }
            let month = calendar.component(.month, from: monthDate)
            let year = calendar.component(.year, from: monthDate)
            
            let monthInterviews = interviews.filter { interview in
                let interviewMonth = calendar.component(.month, from: interview.date)
                let interviewYear = calendar.component(.year, from: interview.date)
                return interviewMonth == month && interviewYear == year
            }
            
            let monthPassCount = monthInterviews.filter { $0.result == .success }.count
            
            monthlyStats.append(MonthStat(
                month: month,
                year: year,
                interviewCount: monthInterviews.count,
                passCount: monthPassCount
            ))
        }
        
        return InterviewStats(
            totalInterviews: totalInterviews,
            passCount: passCount,
            failCount: failCount,
            passRate: passRate,
            recentInterview: recentInterview,
            typeStats: typeStats.sorted { $0.value > $1.value }.map { TypeStat(type: $0.key, count: $0.value) },
            companyStats: companyStats.values.sorted { $0.interviewCount > $1.interviewCount },
            jobTitleStats: jobTitleStats.values.sorted { $0.interviewCount > $1.interviewCount },
            stageStats: stageStats.values.sorted { $0.order < $1.order },
            monthlyStats: monthlyStats
        )
    }
    
}


// MARK: - 数据模型

struct InterviewStats {
    let totalInterviews: Int
    let passCount: Int
    let failCount: Int
    let passRate: Double
    let recentInterview: Interview?
    let typeStats: [TypeStat]
    let companyStats: [CompanyStat]
    let jobTitleStats: [JobTitleStat]
    let stageStats: [StageStat]
    let monthlyStats: [MonthStat]
}

struct TypeStat: Identifiable {
    let id = UUID()
    let type: String
    let count: Int
}

struct CompanyStat: Identifiable {
    let id = UUID()
    let company: String
    var interviewCount: Int
    var passCount: Int
    var hasOffer: Bool
    
    var passRate: Double {
        interviewCount > 0 ? Double(passCount) / Double(interviewCount) * 100 : 0
    }
}

struct JobTitleStat: Identifiable {
    let id = UUID()
    let jobTitle: String
    var interviewCount: Int
    var passCount: Int
    
    var passRate: Double {
        interviewCount > 0 ? Double(passCount) / Double(interviewCount) * 100 : 0
    }
}

struct StageStat: Identifiable {
    let id = UUID()
    let stage: String
    var totalCount: Int
    var passCount: Int
    var order: Int = 0  // 轮次顺序
    
    var passRate: Double {
        totalCount > 0 ? Double(passCount) / Double(totalCount) * 100 : 0
    }
}

struct MonthStat: Identifiable {
    let id = UUID()
    let month: Int
    let year: Int
    let interviewCount: Int
    let passCount: Int
    
    var monthLabel: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: LanguageManager.shared.actualLanguage.rawValue)
        let monthNames = formatter.shortMonthSymbols ?? []
        if month > 0 && month <= monthNames.count {
            return monthNames[month - 1]
        }
        return "\(month)"
    }
}

// MARK: - 模块1：面试概览

struct InterviewSummaryCard: View {
    let stats: InterviewStats
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // 标题
            HStack {
                Image(systemName: "chart.bar.fill")
                    .font(.system(size: 18))
                    .foregroundColor(Color(hex: "007AFF"))
                
                Text("interview.stats.summary".localized)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
                
                Spacer()
            }
            
            // 统计数据
            HStack(spacing: 16) {
                StatItemView(
                    value: "\(stats.totalInterviews)",
                    label: "interview.stats.total".localized,
                    color: Color(hex: "007AFF")
                )
                
                StatItemView(
                    value: "\(stats.passCount)",
                    label: "interview.stats.passed".localized,
                    color: Color(hex: "34C759")
                )
                
                StatItemView(
                    value: String(format: "%.0f%%", stats.passRate),
                    label: "interview.stats.pass.rate".localized,
                    color: Color(hex: "FF9500")
                )
                
                StatItemView(
                    value: "\(stats.failCount)",
                    label: "interview.stats.failed".localized,
                    color: Color(hex: "FF3B30")
                )
            }
            
            // 最近一次面试
            if let recent = stats.recentInterview {
                Divider()
                
                HStack {
                    Image(systemName: "clock.fill")
                        .font(.system(size: 14))
                        .foregroundColor(Color.secondaryText)
                    
                    Text("interview.stats.recent".localized)
                        .font(.system(size: 14))
                        .foregroundColor(Color.secondaryText)
                    
                    Spacer()
                    
                    Text("\(formatDate(recent.date)) - \(recent.companyName)")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Color.primaryText)
                        .lineLimit(1)
                }
            }
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 4, x: 0, y: 2)
    }
    
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: LanguageManager.shared.actualLanguage.rawValue)
        formatter.dateFormat = LanguageManager.shared.actualLanguage == .chinese ? "M月d日" : "MMM d"
        return formatter.string(from: date)
    }
}

struct StatItemView: View {
    let value: String
    let label: String
    let color: Color
    
    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(color)
            
            Text(label)
                .font(.system(size: 11))
                .foregroundColor(Color.secondaryText)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - 模块2：面试类型统计

struct InterviewTypeChart: View {
    let stats: InterviewStats
    
    private let colors: [Color] = [
        Color(hex: "007AFF"),
        Color(hex: "FF9500"),
        Color(hex: "34C759"),
        Color(hex: "AF52DE"),
        Color(hex: "FF3B30"),
        Color(hex: "5856D6")
    ]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // 标题
            HStack {
                Image(systemName: "chart.pie.fill")
                    .font(.system(size: 18))
                    .foregroundColor(Color(hex: "AF52DE"))
                
                Text("interview.stats.type.title".localized)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
                
                Spacer()
            }
            
            if stats.typeStats.isEmpty {
                Text("interview.stats.no.data".localized)
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 20)
            } else {
                // 水平柱状图
                VStack(spacing: 12) {
                    ForEach(Array(stats.typeStats.prefix(6).enumerated()), id: \.element.id) { index, typeStat in
                        TypeBarView(
                            typeStat: typeStat,
                            maxCount: stats.typeStats.first?.count ?? 1,
                            color: colors[index % colors.count]
                        )
                    }
                }
            }
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 4, x: 0, y: 2)
    }
}

struct TypeBarView: View {
    let typeStat: TypeStat
    let maxCount: Int
    let color: Color
    
    var body: some View {
        HStack(spacing: 12) {
            Text(typeStat.type)
                .font(.system(size: 14))
                .foregroundColor(Color.primaryText)
                .frame(width: 80, alignment: .leading)
                .lineLimit(1)
            
            GeometryReader { geometry in
                let ratio = CGFloat(typeStat.count) / CGFloat(max(maxCount, 1))
                
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.gray.opacity(0.15))
                    
                    RoundedRectangle(cornerRadius: 4)
                        .fill(color)
                        .frame(width: geometry.size.width * ratio)
                }
            }
            .frame(height: 24)
            
            Text("\(typeStat.count)")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(color)
                .frame(width: 30, alignment: .trailing)
        }
    }
}

// MARK: - 模块3：按公司统计

struct CompanyStatsView: View {
    let stats: InterviewStats
    @State private var showAll = false
    
    private var displayedStats: [CompanyStat] {
        showAll ? Array(stats.companyStats) : Array(stats.companyStats.prefix(5))
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // 标题
            HStack {
                Image(systemName: "building.2.fill")
                    .font(.system(size: 18))
                    .foregroundColor(Color(hex: "FF9500"))
                
                Text("interview.stats.company.title".localized)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
                
                Spacer()
            }
            
            if stats.companyStats.isEmpty {
                Text("interview.stats.no.data".localized)
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 20)
            } else {
                VStack(spacing: 0) {
                    ForEach(displayedStats) { companyStat in
                        CompanyStatRow(stat: companyStat)
                        
                        if companyStat.id != displayedStats.last?.id {
                            Divider()
                                .padding(.leading, 16)
                        }
                    }
                }
                .background(Color.background)
                .cornerRadius(10)
                
                // 显示更多按钮
                if stats.companyStats.count > 5 {
                    Button(action: { showAll.toggle() }) {
                        HStack {
                            Spacer()
                            Text(showAll ? "interview.stats.show.less".localized : "interview.stats.show.more".localized)
                                .font(.system(size: 14))
                                .foregroundColor(Color(hex: "007AFF"))
                            Image(systemName: showAll ? "chevron.up" : "chevron.down")
                                .font(.system(size: 12))
                                .foregroundColor(Color(hex: "007AFF"))
                            Spacer()
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 4, x: 0, y: 2)
    }
}

struct CompanyStatRow: View {
    let stat: CompanyStat
    
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(stat.company)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(Color.primaryText)
                    .lineLimit(1)
                
                HStack(spacing: 8) {
                    Text("\(stat.interviewCount) " + "interview.stats.interviews".localized)
                        .font(.system(size: 12))
                        .foregroundColor(Color.secondaryText)
                    
                    if stat.hasOffer {
                        HStack(spacing: 2) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 10))
                            Text("interview.stats.offer".localized)
                                .font(.system(size: 11))
                        }
                        .foregroundColor(Color(hex: "34C759"))
                    }
                }
            }
            
            Spacer()
            
            Text(String(format: "%.0f%%", stat.passRate))
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(stat.passRate >= 50 ? Color(hex: "34C759") : Color(hex: "FF9500"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

// MARK: - 模块4：按岗位统计

struct JobTitleStatsView: View {
    let stats: InterviewStats
    @State private var showAll = false
    
    private var displayedStats: [JobTitleStat] {
        showAll ? Array(stats.jobTitleStats) : Array(stats.jobTitleStats.prefix(5))
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // 标题
            HStack {
                Image(systemName: "briefcase.fill")
                    .font(.system(size: 18))
                    .foregroundColor(Color(hex: "5856D6"))
                
                Text("interview.stats.jobtitle.title".localized)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
                
                Spacer()
            }
            
            if stats.jobTitleStats.isEmpty {
                Text("interview.stats.no.data".localized)
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 20)
            } else {
                VStack(spacing: 0) {
                    ForEach(displayedStats) { titleStat in
                        JobTitleStatRow(stat: titleStat)
                        
                        if titleStat.id != displayedStats.last?.id {
                            Divider()
                                .padding(.leading, 16)
                        }
                    }
                }
                .background(Color.background)
                .cornerRadius(10)
                
                // 显示更多按钮
                if stats.jobTitleStats.count > 5 {
                    Button(action: { showAll.toggle() }) {
                        HStack {
                            Spacer()
                            Text(showAll ? "interview.stats.show.less".localized : "interview.stats.show.more".localized)
                                .font(.system(size: 14))
                                .foregroundColor(Color(hex: "007AFF"))
                            Image(systemName: showAll ? "chevron.up" : "chevron.down")
                                .font(.system(size: 12))
                                .foregroundColor(Color(hex: "007AFF"))
                            Spacer()
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 4, x: 0, y: 2)
    }
}

struct JobTitleStatRow: View {
    let stat: JobTitleStat
    
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(stat.jobTitle)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(Color.primaryText)
                    .lineLimit(1)
                
                Text("\(stat.interviewCount) " + "interview.stats.interviews".localized + " / \(stat.passCount) " + "interview.stats.passed.short".localized)
                    .font(.system(size: 12))
                    .foregroundColor(Color.secondaryText)
            }
            
            Spacer()
            
            Text(String(format: "%.0f%%", stat.passRate))
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(stat.passRate >= 50 ? Color(hex: "34C759") : Color(hex: "FF9500"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

// MARK: - 模块5：面试轮次表现

struct StagePerformanceView: View {
    let stats: InterviewStats
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // 标题
            HStack {
                Image(systemName: "stairs")
                    .font(.system(size: 18))
                    .foregroundColor(Color(hex: "34C759"))
                
                Text("interview.stats.stage.title".localized)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
                
                Spacer()
            }
            
            if stats.stageStats.isEmpty {
                Text("interview.stats.stage.no.data".localized)
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 20)
            } else {
                VStack(spacing: 12) {
                    ForEach(stats.stageStats) { stageStat in
                        StageBarView(stat: stageStat)
                    }
                }
            }
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 4, x: 0, y: 2)
    }
}

struct StageBarView: View {
    let stat: StageStat
    
    private var barColor: Color {
        if stat.passRate >= 60 {
            return Color(hex: "34C759")
        } else if stat.passRate >= 30 {
            return Color(hex: "FF9500")
        } else {
            return Color(hex: "FF3B30")
        }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(stat.stage)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Color.primaryText)
                
                Spacer()
                
                Text(String(format: "%.0f%%", stat.passRate))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(barColor)
                
                Text("(\(stat.passCount)/\(stat.totalCount))")
                    .font(.system(size: 12))
                    .foregroundColor(Color.secondaryText)
            }
            
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.gray.opacity(0.15))
                    
                    RoundedRectangle(cornerRadius: 4)
                        .fill(barColor)
                        .frame(width: geometry.size.width * CGFloat(stat.passRate / 100))
                }
            }
            .frame(height: 8)
        }
    }
}

// MARK: - 模块6：时间趋势分析

struct InterviewTrendChart: View {
    let stats: InterviewStats
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // 标题
            HStack {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.system(size: 18))
                    .foregroundColor(Color(hex: "007AFF"))
                
                Text("interview.stats.trend.title".localized)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
                
                Spacer()
            }
            
            if stats.monthlyStats.allSatisfy({ $0.interviewCount == 0 }) {
                Text("interview.stats.no.data".localized)
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 20)
            } else {
                // 图例
                HStack(spacing: 16) {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(Color(hex: "007AFF"))
                            .frame(width: 8, height: 8)
                        Text("interview.stats.trend.interview".localized)
                            .font(.system(size: 12))
                            .foregroundColor(Color.secondaryText)
                    }
                    
                    HStack(spacing: 4) {
                        Circle()
                            .fill(Color(hex: "34C759"))
                            .frame(width: 8, height: 8)
                        Text("interview.stats.trend.passed".localized)
                            .font(.system(size: 12))
                            .foregroundColor(Color.secondaryText)
                    }
                    
                    Spacer()
                }
                
                // 简化的柱状图
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(stats.monthlyStats) { monthStat in
                        VStack(spacing: 4) {
                            // 数值
                            if monthStat.interviewCount > 0 {
                                Text("\(monthStat.interviewCount)")
                                    .font(.system(size: 10))
                                    .foregroundColor(Color(hex: "007AFF"))
                            }
                            
                            // 柱状图
                            ZStack(alignment: .bottom) {
                                // 面试次数柱
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(Color(hex: "007AFF").opacity(0.3))
                                    .frame(height: barHeight(for: monthStat.interviewCount))
                                
                                // 通过次数柱
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(Color(hex: "34C759"))
                                    .frame(height: barHeight(for: monthStat.passCount))
                            }
                            .frame(width: 36)
                            
                            // 月份标签
                            Text(monthStat.monthLabel)
                                .font(.system(size: 10))
                                .foregroundColor(Color.secondaryText)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 140)
            }
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 4, x: 0, y: 2)
    }
    
    private func barHeight(for count: Int) -> CGFloat {
        let maxCount = stats.monthlyStats.map { $0.interviewCount }.max() ?? 1
        let ratio = CGFloat(count) / CGFloat(max(maxCount, 1))
        return max(ratio * 100, count > 0 ? 8 : 0)
    }
}

// MARK: - 空状态视图

struct EmptyInterviewStatsView: View {
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 60))
                .foregroundColor(Color.gray.opacity(0.4))
            
            Text("interview.stats.empty.title".localized)
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(Color.primaryText)
            
            Text("interview.stats.empty.subtitle".localized)
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }
}

// MARK: - Preview

struct InterviewStatsView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationView {
            InterviewStatsView()
                .environmentObject(DataManager())
        }
    }
}
