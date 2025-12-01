//
//  OverviewSummaryView.swift
//  JobPal
//
//  求职总览模块
//

import SwiftUI

struct OverviewSummaryView: View {
    let stat: JobStat
    
    var body: some View {
        VStack(spacing: 16) {
            // 求职评分卡片
            ScoreCardView(stat: stat)
            
            // 统计数据 - 横向紧凑布局
            StatsRowView(stat: stat)
        }
    }
}

// MARK: - 统计数据横向布局
struct StatsRowView: View {
    let stat: JobStat
    
    var body: some View {
        HStack(spacing: 0) {
            // 已申请
            CompactStatItem(
                value: stat.appliedCount,
                title: "analytics.applied.count".localized,
                icon: "paperplane.fill",
                color: Color(hex: "FF9500")
            )
            
            StatDivider()
            
            // 已回复
            CompactStatItem(
                value: stat.repliedCount,
                title: "analytics.replied.count".localized,
                icon: "envelope.open.fill",
                color: Color(hex: "5856D6")
            )
            
            StatDivider()
            
            // 面试次数
            CompactStatItem(
                value: stat.interviewCount,
                title: "analytics.interview.count".localized,
                icon: "person.2.fill",
                color: Color(hex: "007AFF")
            )
            
            StatDivider()
            
            // 已录用
            CompactStatItem(
                value: stat.offerCount,
                title: "analytics.offer.count".localized,
                icon: "checkmark.seal.fill",
                color: Color(hex: "34C759")
            )
        }
        .padding(.vertical, 12)
        .background(Color.secondaryBackground)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 4, x: 0, y: 2)
    }
}

// MARK: - 紧凑统计项（两行布局：图标+数值 / 标题）
struct CompactStatItem: View {
    let value: Int
    let title: String
    let icon: String
    let color: Color
    
    @State private var animatedValue: Int = 0
    
    var body: some View {
        VStack(spacing: 6) {
            // 第一行：图标 + 数值
            HStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(color.opacity(0.12))
                        .frame(width: 28, height: 28)
                    
                    Image(systemName: icon)
                        .font(.system(size: 12))
                        .foregroundColor(color)
                }
                
                Text("\(animatedValue)")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(Color.primaryText)
            }
            
            // 第二行：标题
            Text(title)
                .font(.system(size: 11))
                .foregroundColor(Color.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .onAppear {
            withAnimation(.easeOut(duration: 0.8)) {
                animatedValue = value
            }
        }
    }
}

// MARK: - 分隔线
struct StatDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.gray.opacity(0.15))
            .frame(width: 1, height: 50)
    }
}

// MARK: - 求职评分卡片
struct ScoreCardView: View {
    let stat: JobStat
    @State private var animatedScore: Int = 0
    
    var body: some View {
        HStack(spacing: 20) {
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
                    
                    Text("analytics.score".localized)
                        .font(.system(size: 10))
                        .foregroundColor(Color.secondaryText)
                }
            }
            
            // 评分信息
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: "target")
                        .font(.system(size: 14))
                        .foregroundColor(scoreColor)
                    
                    Text("analytics.job.score".localized)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(Color.primaryText)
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
                animatedScore = stat.jobProgressScore
            }
        }
    }
    
    private var scoreColor: Color {
        if stat.jobProgressScore >= 70 {
            return Color(hex: "34C759")
        } else if stat.jobProgressScore >= 40 {
            return Color(hex: "FF9500")
        } else {
            return Color(hex: "FF3B30")
        }
    }
    
    private var scoreDescription: String {
        if stat.jobProgressScore >= 70 {
            return "analytics.score.excellent".localized
        } else if stat.jobProgressScore >= 40 {
            return "analytics.score.good".localized
        } else {
            return "analytics.score.needimprove".localized
        }
    }
}

