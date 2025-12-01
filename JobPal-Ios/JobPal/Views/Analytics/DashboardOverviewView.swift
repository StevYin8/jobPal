//
//  DashboardOverviewView.swift
//  JobPal
//
//  求职总览 Dashboard - 方案A改版
//  包含四个子组件：活跃度评分、7日行为摘要、即将到来事项、一句话总结
//

import SwiftUI

// MARK: - 主视图：求职总览 Dashboard
struct DashboardOverviewView: View {
    let stat: JobStat
    let upcomingInterview: Interview?
    let upcomingJob: Job?
    var onInterviewTap: (() -> Void)?
    
    var body: some View {
        VStack(spacing: 12) {
            // 模块1：求职活跃度评分卡片
            ActivityScoreCardView(stat: stat)
            
            // 模块2：求职行为摘要（过去7天）- 横向三列
            WeeklySummaryView(stat: stat)
        }
    }
}

// MARK: - 模块1：求职活跃度评分卡片
struct ActivityScoreCardView: View {
    let stat: JobStat
    @State private var animatedScore: Int = 0
    @State private var showScoreInfo = false
    
    // 基于PRD的活跃度评分计算
    private var activityScore: Int {
        stat.activityScore
    }
    
    private var scoreColor: Color {
        if activityScore >= 70 {
            return Color(hex: "34C759") // 绿色
        } else if activityScore >= 40 {
            return Color(hex: "FF9500") // 橙色
        } else {
            return Color(hex: "FF3B30") // 红色
        }
    }
    
    private var scoreDescription: String {
        if activityScore >= 90 {
            return "dashboard.score.excellent".localized
        } else if activityScore >= 70 {
            return "dashboard.score.good".localized
        } else if activityScore >= 40 {
            return "dashboard.score.moderate".localized
        } else {
            return "dashboard.score.needimprove".localized
        }
    }
    
    var body: some View {
        HStack(spacing: 16) {
            // 评分圆环
            ZStack {
                // 背景圆环
                Circle()
                    .stroke(Color.gray.opacity(0.2), lineWidth: 10)
                    .frame(width: 80, height: 80)
                
                // 进度圆环
                Circle()
                    .trim(from: 0, to: CGFloat(animatedScore) / 100)
                    .stroke(
                        LinearGradient(
                            colors: [scoreColor, scoreColor.opacity(0.6)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        style: StrokeStyle(lineWidth: 10, lineCap: .round)
                    )
                    .frame(width: 80, height: 80)
                    .rotationEffect(.degrees(-90))
                
                // 评分数字
                VStack(spacing: 0) {
                    Text("\(animatedScore)")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(scoreColor)
                    
                    Text("dashboard.score.unit".localized)
                        .font(.system(size: 10))
                        .foregroundColor(Color.secondaryText)
                }
            }
            
            // 评分信息
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 14))
                        .foregroundColor(scoreColor)
                    
                    Text("dashboard.activity.score".localized)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(Color.primaryText)
                    
                    // 评分规则按钮
                    Button(action: {
                        showScoreInfo = true
                    }) {
                        Image(systemName: "info.circle")
                            .font(.system(size: 14))
                            .foregroundColor(Color.secondaryText)
                    }
                }
                
                Text(scoreDescription)
                    .font(.system(size: 13))
                    .foregroundColor(Color.secondaryText)
                    .lineLimit(2)
                
                // 周变化
                if stat.lastWeekAppliedCount > 0 || stat.lastWeekInterviewCount > 0 {
                    HStack(spacing: 4) {
                        Image(systemName: stat.weeklyScoreChange >= 0 ? "arrow.up.right" : "arrow.down.right")
                            .font(.system(size: 12))
                        
                        Text(String(format: "%.0f%%", abs(stat.weeklyScoreChange)) + " " + "analytics.vs.last.week".localized)
                            .font(.system(size: 12))
                    }
                    .foregroundColor(stat.weeklyScoreChange >= 0 ? Color(hex: "34C759") : Color(hex: "FF3B30"))
                }
            }
            
            Spacer()
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 4, x: 0, y: 2)
        .onAppear {
            withAnimation(.easeOut(duration: 1.0)) {
                animatedScore = activityScore
            }
        }
        .sheet(isPresented: $showScoreInfo) {
            ScoreInfoSheet()
        }
    }
}

// MARK: - 评分规则说明 Sheet
struct ScoreInfoSheet: View {
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // 标题说明
                    Text("dashboard.score.info.desc".localized)
                        .font(.system(size: 15))
                        .foregroundColor(Color.secondaryText)
                        .padding(.bottom, 8)
                    
                    // 加分项
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Image(systemName: "plus.circle.fill")
                                .foregroundColor(Color(hex: "34C759"))
                            Text("dashboard.score.info.plus".localized)
                                .font(.system(size: 16, weight: .semibold))
                        }
                        
                        ScoreRuleRow(action: "dashboard.score.rule.apply".localized, points: "+10")
                        ScoreRuleRow(action: "dashboard.score.rule.reply".localized, points: "+10")
                        ScoreRuleRow(action: "dashboard.score.rule.interview".localized, points: "+20")
                        ScoreRuleRow(action: "dashboard.score.rule.offer".localized, points: "+30")
                        ScoreRuleRow(action: "dashboard.score.rule.streak".localized, points: "+5")
                    }
                    .padding(16)
                    .background(Color(hex: "34C759").opacity(0.1))
                    .cornerRadius(12)
                    
                    // 减分项
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Image(systemName: "minus.circle.fill")
                                .foregroundColor(Color(hex: "FF3B30"))
                            Text("dashboard.score.info.minus".localized)
                                .font(.system(size: 16, weight: .semibold))
                        }
                        
                        ScoreRuleRow(action: "dashboard.score.rule.inactive".localized, points: "-10")
                    }
                    .padding(16)
                    .background(Color(hex: "FF3B30").opacity(0.1))
                    .cornerRadius(12)
                    
                    // 评分等级说明
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Image(systemName: "chart.bar.fill")
                                .foregroundColor(Color(hex: "007AFF"))
                            Text("dashboard.score.info.levels".localized)
                                .font(.system(size: 16, weight: .semibold))
                        }
                        
                        ScoreLevelRow(range: "90+", desc: "dashboard.score.excellent".localized, color: Color(hex: "34C759"))
                        ScoreLevelRow(range: "70-89", desc: "dashboard.score.good".localized, color: Color(hex: "34C759"))
                        ScoreLevelRow(range: "40-69", desc: "dashboard.score.moderate".localized, color: Color(hex: "FF9500"))
                        ScoreLevelRow(range: "<40", desc: "dashboard.score.needimprove".localized, color: Color(hex: "FF3B30"))
                    }
                    .padding(16)
                    .background(Color(hex: "007AFF").opacity(0.1))
                    .cornerRadius(12)
                    
                    Spacer(minLength: 40)
                }
                .padding(20)
            }
            .background(Color.background)
            .navigationTitle("dashboard.score.info.title".localized)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("common.close".localized) {
                        dismiss()
                    }
                }
            }
        }
    }
}

struct ScoreRuleRow: View {
    let action: String
    let points: String
    
    var body: some View {
        HStack {
            Text(action)
                .font(.system(size: 14))
                .foregroundColor(Color.primaryText)
            Spacer()
            Text(points)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(points.hasPrefix("+") ? Color(hex: "34C759") : Color(hex: "FF3B30"))
        }
    }
}

struct ScoreLevelRow: View {
    let range: String
    let desc: String
    let color: Color
    
    var body: some View {
        HStack {
            Text(range)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(color)
                .frame(width: 50, alignment: .leading)
            Text(desc)
                .font(.system(size: 14))
                .foregroundColor(Color.primaryText)
            Spacer()
        }
    }
}

// MARK: - 模块2：求职行为摘要（过去7天）- 参考图2的四列均分布局
struct WeeklySummaryView: View {
    let stat: JobStat
    
    var body: some View {
        VStack(spacing: 0) {
            // 标题行
            HStack {
                Image(systemName: "calendar.badge.clock")
                    .font(.system(size: 14))
                    .foregroundColor(Color(hex: "007AFF"))
                
                Text("dashboard.weekly.summary.title".localized)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(Color.primaryText)
                
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 12)
            
            // 四列统计数据 - 均分布局
            HStack(spacing: 0) {
                // 投递
                DashboardStatColumn(
                    icon: "paperplane.fill",
                    color: Color(hex: "FF9500"),
                    count: stat.thisWeekAppliedCount,
                    label: "dashboard.weekly.applied.short".localized
                )
                
                // 收到面试
                DashboardStatColumn(
                    icon: "person.2.fill",
                    color: Color(hex: "007AFF"),
                    count: stat.thisWeekInterviewCount,
                    label: "dashboard.weekly.interviews.short".localized
                )
                
                // 完成面试
                DashboardStatColumn(
                    icon: "checkmark.circle.fill",
                    color: Color(hex: "34C759"),
                    count: stat.thisWeekCompletedInterviewCount,
                    label: "dashboard.weekly.completed.short".localized
                )
            }
            .padding(.bottom, 14)
        }
        .frame(maxWidth: .infinity)
        .background(Color.secondaryBackground)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 4, x: 0, y: 2)
    }
}

// 统计列项（Dashboard专用）- 上下两行布局：图标+数字 / 标签
struct DashboardStatColumn: View {
    let icon: String
    let color: Color
    let count: Int
    let label: String
    
    var body: some View {
        VStack(spacing: 4) {
            // 第一行：图标 + 数字
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 14))
                    .foregroundColor(color)
                
                Text("\(count)")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(Color.primaryText)
            }
            
            // 第二行：标签
            Text(label)
                .font(.system(size: 12))
                .foregroundColor(Color.secondaryText)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - 模块3：下一步待办 / 面试提醒
struct UpcomingEventView: View {
    let interview: Interview?
    let job: Job?
    var onTap: (() -> Void)?
    
    private var dateFormatter: DateFormatter {
        let formatter = DateFormatter()
        let actualLanguage = LanguageManager.shared.actualLanguage
        formatter.locale = Locale(identifier: actualLanguage.rawValue)
        if actualLanguage == .chinese {
            formatter.dateFormat = "M月d日"
        } else {
            formatter.dateFormat = "MMM d"
        }
        return formatter
    }
    
    var body: some View {
        Button(action: {
            onTap?()
        }) {
            HStack(spacing: 12) {
                // 图标
                ZStack {
                    Circle()
                        .fill(interview != nil ? Color(hex: "007AFF").opacity(0.12) : Color(hex: "FF9500").opacity(0.12))
                        .frame(width: 40, height: 40)
                    
                    Image(systemName: interview != nil ? "calendar" : "lightbulb.fill")
                        .font(.system(size: 16))
                        .foregroundColor(interview != nil ? Color(hex: "007AFF") : Color(hex: "FF9500"))
                }
                
                VStack(alignment: .leading, spacing: 4) {
                    Text("dashboard.upcoming.title".localized)
                        .font(.system(size: 12))
                        .foregroundColor(Color.secondaryText)
                    
                    if let interview = interview, let job = job {
                        Text("\(job.companyName) \(interview.typeDisplayName)")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(Color.primaryText)
                            .lineLimit(1)
                        
                        Text("\(dateFormatter.string(from: interview.date)) · \(interview.startTime)")
                            .font(.system(size: 12))
                            .foregroundColor(Color.secondaryText)
                    } else {
                        Text("dashboard.upcoming.empty".localized)
                            .font(.system(size: 14))
                            .foregroundColor(Color.primaryText)
                    }
                }
                
                Spacer()
                
                if interview != nil {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12))
                        .foregroundColor(Color.secondaryText)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.secondaryBackground)
            .cornerRadius(16)
            .shadow(color: Color.black.opacity(0.05), radius: 4, x: 0, y: 2)
        }
        .buttonStyle(PlainButtonStyle())
        .disabled(interview == nil)
    }
}

// MARK: - 模块4：求职一句话总结
struct JobSummaryView: View {
    let stat: JobStat
    
    private var summaryText: String {
        // 规则1：有录用
        if stat.offerCount > 0 {
            return "dashboard.summary.has.offer".localized
        }
        
        // 规则2：有进入后期面试（面试中的职位）
        if stat.interviewingCount > 0 {
            return String(format: "dashboard.summary.interviewing".localized, stat.interviewingCount)
        }
        
        // 规则3：有面试记录但没有面试中的职位
        if stat.interviewCount > 0 {
            return "dashboard.summary.has.interviews".localized
        }
        
        // 规则4：有申请但没有面试
        if stat.appliedCount > 0 {
            return "dashboard.summary.applied.only".localized
        }
        
        // 规则5：只有意愿清单
        if stat.wishlistCount > 0 {
            return "dashboard.summary.wishlist.only".localized
        }
        
        // 默认
        return "dashboard.summary.start".localized
    }
    
    private var summaryIcon: String {
        if stat.offerCount > 0 {
            return "party.popper.fill"
        } else if stat.interviewingCount > 0 {
            return "flame.fill"
        } else if stat.interviewCount > 0 {
            return "hand.thumbsup.fill"
        } else if stat.appliedCount > 0 {
            return "paperplane.fill"
        } else {
            return "sparkles"
        }
    }
    
    private var summaryColor: Color {
        if stat.offerCount > 0 {
            return Color(hex: "34C759")
        } else if stat.interviewingCount > 0 {
            return Color(hex: "FF9500")
        } else {
            return Color(hex: "007AFF")
        }
    }
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: summaryIcon)
                .font(.system(size: 16))
                .foregroundColor(summaryColor)
            
            Text(summaryText)
                .font(.system(size: 14))
                .foregroundColor(Color.primaryText)
                .lineLimit(2)
            
            Spacer()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [summaryColor.opacity(0.08), summaryColor.opacity(0.03)],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
        .cornerRadius(16)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(summaryColor.opacity(0.2), lineWidth: 1)
        )
    }
}
