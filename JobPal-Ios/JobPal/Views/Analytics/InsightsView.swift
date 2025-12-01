//
//  InsightsView.swift
//  JobPal
//
//  求职洞察模块
//

import SwiftUI

struct InsightsView: View {
    let stat: JobStat
    
    private var insights: [InsightType] {
        var result: [InsightType] = []
        
        // 规则1：回复率低
        if stat.isResponseRateLow {
            result.append(.lowResponseRate)
        }
        
        // 规则2：面试推进慢
        if stat.isInterviewProgressSlow {
            result.append(.slowInterviewProgress)
        }
        
        // 规则3：申请不足
        if stat.isWeeklyApplyInsufficient {
            result.append(.insufficientApply)
        }
        
        // 规则4：趋势下降
        if stat.isTrendDecreasing {
            result.append(.decreasingTrend)
        }
        
        // 如果没有问题，显示正面反馈
        if result.isEmpty && stat.hasData {
            result.append(.goodProgress)
        }
        
        // 最多显示3条
        return Array(result.prefix(3))
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // 标题
            HStack {
                Image(systemName: "lightbulb.fill")
                    .font(.system(size: 18))
                    .foregroundColor(Color(hex: "FF9500"))
                
                Text("analytics.insights.title".localized)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
                
                Spacer()
            }
            
            if insights.isEmpty {
                // 无数据状态
                HStack {
                    Spacer()
                    VStack(spacing: 12) {
                        Image(systemName: "chart.bar.doc.horizontal")
                            .font(.system(size: 40))
                            .foregroundColor(Color.secondaryText.opacity(0.5))
                        
                        Text("analytics.insights.nodata".localized)
                            .font(.system(size: 14))
                            .foregroundColor(Color.secondaryText)
                    }
                    .padding(.vertical, 24)
                    Spacer()
                }
            } else {
                // 洞察列表
                VStack(spacing: 12) {
                    ForEach(insights) { insight in
                        InsightCardView(insight: insight, stat: stat)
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

// MARK: - 洞察卡片
struct InsightCardView: View {
    let insight: InsightType
    let stat: JobStat
    
    var body: some View {
        HStack(spacing: 12) {
            // 图标
            ZStack {
                Circle()
                    .fill(Color(hex: insight.color).opacity(0.15))
                    .frame(width: 40, height: 40)
                
                Image(systemName: insight.icon)
                    .font(.system(size: 18))
                    .foregroundColor(Color(hex: insight.color))
            }
            
            // 内容
            VStack(alignment: .leading, spacing: 4) {
                Text(insightTitle)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Color.primaryText)
                
                Text(insightDescription)
                    .font(.system(size: 13))
                    .foregroundColor(Color.secondaryText)
                    .lineLimit(2)
            }
            
            Spacer()
        }
        .padding(12)
        .background(Color(hex: insight.color).opacity(0.05))
        .cornerRadius(12)
    }
    
    private var insightTitle: String {
        switch insight {
        case .lowResponseRate:
            return "analytics.insight.low.response.title".localized
        case .slowInterviewProgress:
            return "analytics.insight.slow.progress.title".localized
        case .insufficientApply:
            return "analytics.insight.insufficient.apply.title".localized
        case .decreasingTrend:
            return "analytics.insight.decreasing.title".localized
        case .goodProgress:
            return "analytics.insight.good.title".localized
        }
    }
    
    private var insightDescription: String {
        switch insight {
        case .lowResponseRate:
            return "analytics.insight.low.response.desc".localized
        case .slowInterviewProgress:
            return "analytics.insight.slow.progress.desc".localized
        case .insufficientApply:
            return "analytics.insight.insufficient.apply.desc".localized
        case .decreasingTrend:
            return "analytics.insight.decreasing.desc".localized
        case .goodProgress:
            return "analytics.insight.good.desc".localized
        }
    }
}
