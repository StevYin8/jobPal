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
        List {
            if stats.totalInterviews == 0 {
                Section {
                    VStack(spacing: 16) {
                        JoJoIllustration(pose: .thinking, size: 112)
                        Text("interview.stats.empty.title".localized).font(.headline)
                        Text("interview.stats.empty.subtitle".localized).font(.body).foregroundStyle(Color.secondaryText)
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity).padding(.vertical, 24)
                }
            } else {
                Section {
                    valueRow("interview.stats.total".localized, value: String(stats.totalInterviews))
                    valueRow("interview.stats.passed".localized, value: String(stats.passCount))
                    valueRow("interview.stats.failed".localized, value: String(stats.failCount))
                    valueRow("interview.stats.pass.rate".localized, value: stats.passCount + stats.failCount == 0 ? "interview.stats.no.data".localized : String(format: "%.0f%%", stats.passRate))
                    if let recent = stats.recentInterview {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("interview.stats.recent".localized).font(.subheadline).foregroundStyle(Color.secondaryText)
                            Text(recent.companyName)
                            Text(recent.date.formatted(date: .abbreviated, time: .shortened)).font(.subheadline)
                        }
                    }
                } header: { Text("interview.stats.summary".localized) } footer: { Text("jojo.analytics.interview.scope".localized) }
                Section("interview.stats.type.title".localized) {
                    ForEach(stats.typeStats) { item in valueRow(item.type, value: String(item.count)) }
                }
                Section("interview.stats.company.title".localized) {
                    ForEach(stats.companyStats) { item in
                        groupRow(item.company, count: item.interviewCount, passed: item.passCount)
                        if item.hasOffer { Label("interview.stats.offer".localized, systemImage: "checkmark.seal") }
                    }
                }
                Section("interview.stats.jobtitle.title".localized) {
                    ForEach(stats.jobTitleStats) { item in groupRow(item.jobTitle, count: item.interviewCount, passed: item.passCount) }
                }
                Section("interview.stats.stage.title".localized) {
                    ForEach(stats.stageStats) { item in groupRow(item.stage, count: item.totalCount, passed: item.passCount) }
                }
                Section("interview.stats.trend.title".localized) {
                    ForEach(stats.monthlyStats) { item in groupRow("\(item.year) \(item.monthLabel)", count: item.interviewCount, passed: item.passCount) }
                }
            }
        }
        .listStyle(.insetGrouped)
        .monospacedDigit()
        .scrollContentBackground(.hidden).background(Color.background)
        .navigationTitle("interview.stats.title".localized)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func groupRow(_ name: String, count: Int, passed: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(name).font(.headline)
            Text(String(format: "jojo.analytics.interview.group".localized, count, passed))
                .font(.subheadline).foregroundStyle(Color.secondaryText)
        }.padding(.vertical, 4)
    }

    private func valueRow(_ title: String, value: String) -> some View {
        LabeledContent {
            Text(value).foregroundStyle(Color.secondaryText)
        } label: {
            Text(title).foregroundStyle(Color.primaryText)
        }
    }

    // 计算统计数据
    private func calculateStats() -> InterviewStats {
        // 过滤已归档的职位，归档数据不参与统计
        let activeJobIds = Set(dataManager.jobs.filter { !$0.isArchived }.map(\.id))
        let interviews = dataManager.interviews.filter { activeJobIds.contains($0.jobId) && $0.status != .canceled }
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

// MARK: - Preview

struct InterviewStatsView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationView {
            InterviewStatsView()
                .environmentObject(DataManager())
        }
    }
}
