//
//  ApplicationFunnelView.swift
//  JobPal
//
//  求职漏斗模块 - 阶段式漏斗结构
//  阶段：意愿清单 → 已投递 → 有反馈 → 收到面试 → 完成面试 → 已录用
//

import SwiftUI

struct ApplicationFunnelView: View {
    let stat: JobStat
    
    // 漏斗阶段数据 - 新的阶段式结构
    private var funnelStages: [FunnelStage] {
        var stages: [FunnelStage] = []
        
        // 1. 意愿清单
        stages.append(FunnelStage(
            title: "analytics.funnel.wishlist".localized,
            count: stat.funnelWishlistTotal,
            color: Color(hex: "007AFF")
        ))
        
        // 2. 已投递
        stages.append(FunnelStage(
            title: "analytics.funnel.applied".localized,
            count: stat.funnelAppliedTotal,
            color: Color(hex: "FF9500")
        ))
        
        // 3. 有反馈（收到面试 + 收到拒绝）
        stages.append(FunnelStage(
            title: "analytics.funnel.feedback".localized,
            count: stat.funnelFeedbackTotal,
            color: Color(hex: "5856D6")
        ))
        
        // 4. 收到面试
        stages.append(FunnelStage(
            title: "analytics.funnel.gotinterview".localized,
            count: stat.funnelGotInterviewTotal,
            color: Color(hex: "AF52DE")
        ))
        
        // 5. 完成面试
        stages.append(FunnelStage(
            title: "analytics.funnel.completed".localized,
            count: stat.funnelCompletedInterviewTotal,
            color: Color(hex: "FF2D55")
        ))
        
        // 6. 已录用
        stages.append(FunnelStage(
            title: "analytics.funnel.offer".localized,
            count: stat.funnelOfferTotal,
            color: Color(hex: "34C759")
        ))
        
        return stages
    }
    
    // 计算宽度比例
    // 在 30% ~ 100% 范围内按比例映射
    private func calculateWidthRatio(count: Int, maxCount: Int) -> CGFloat {
        let minRatio: CGFloat = 0.30  // 最小30%
        let maxRatio: CGFloat = 1.0   // 最大100%
        let range = maxRatio - minRatio  // 70%的可变范围
        
        // 如果数量为0，显示最小宽度
        if count == 0 || maxCount == 0 {
            return minRatio
        }
        
        // 计算实际比例 (0.0 ~ 1.0)
        let actualRatio = CGFloat(count) / CGFloat(maxCount)
        
        // 映射到 30% ~ 100% 范围
        // count = maxCount 时返回 100%
        // count = 0 时返回 30%
        return minRatio + (actualRatio * range)
    }
    
    // 计算转化率
    private func calculateRate(from: Int, to: Int) -> Double {
        guard from > 0 else { return 0 }
        return Double(to) / Double(from) * 100
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // 标题
            HStack {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 18))
                    .foregroundColor(Color(hex: "007AFF"))
                
                Text("analytics.funnel.title".localized)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
                
                Spacer()
            }
            
            // 漏斗步骤 - 可滚动
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    let maxCount = funnelStages.first?.count ?? 1
                    
                    ForEach(Array(funnelStages.enumerated()), id: \.offset) { index, stage in
                        // 漏斗步骤
                        FunnelStepView(
                            title: stage.title,
                            count: stage.count,
                            color: stage.color,
                            widthRatio: index == 0 ? 1.0 : calculateWidthRatio(count: stage.count, maxCount: maxCount),
                            isFirst: index == 0
                        )
                        
                        // 转化率箭头（除了最后一个）
                        if index < funnelStages.count - 1 {
                            let nextStage = funnelStages[index + 1]
                            FunnelArrowView(rate: calculateRate(from: stage.count, to: nextStage.count))
                        }
                    }
                }
            }
            .frame(maxHeight: 500) // 限制最大高度，超出可滚动
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 4, x: 0, y: 2)
    }
}

// 漏斗阶段数据模型
struct FunnelStage {
    let title: String
    let count: Int
    let color: Color
}

// MARK: - 漏斗步骤视图
struct FunnelStepView: View {
    let title: String
    let count: Int
    let color: Color
    let widthRatio: CGFloat
    let isFirst: Bool
    
    var body: some View {
        GeometryReader { geometry in
            // 确保最小宽度为30%
            let effectiveRatio = max(widthRatio, 0.30)
            let targetWidth = geometry.size.width * effectiveRatio
            // 计算左右两边的空白，使漏斗居中
            let sideSpace = (geometry.size.width - targetWidth) / 2
            
            HStack(spacing: 0) {
                Spacer()
                    .frame(width: sideSpace)
                
                ZStack {
                    // 漏斗形状背景
                    RoundedRectangle(cornerRadius: 8)
                        .fill(
                            LinearGradient(
                                colors: [color.opacity(0.8), color.opacity(0.6)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: targetWidth, height: 44)
                    
                    // 内容
                    HStack {
                        Text(title)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.white)
                        
                        Spacer()
                        
                        Text("\(count)")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 12)
                    .frame(width: targetWidth)
                }
                
                Spacer()
                    .frame(width: sideSpace)
            }
        }
        .frame(height: 44)
    }
}

// MARK: - 漏斗箭头视图
struct FunnelArrowView: View {
    let rate: Double
    
    var rateColor: Color {
        if rate >= 60 {
            return Color(hex: "34C759") // 绿色 - 高转化
        } else if rate >= 30 {
            return Color(hex: "FF9500") // 黄色 - 中等
        } else {
            return Color(hex: "FF3B30") // 红色 - 低转化
        }
    }
    
    var body: some View {
        HStack {
            Spacer()
            
            VStack(spacing: 2) {
                Image(systemName: "arrow.down")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(Color.secondaryText.opacity(0.5))
                
                HStack(spacing: 4) {
                    if rate >= 60 {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 10))
                    } else if rate < 30 && rate > 0 {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 10))
                    }
                    
                    Text(String(format: "%.0f%%", rate))
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundColor(rateColor)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(rateColor.opacity(0.1))
                .cornerRadius(10)
            }
            
            Spacer()
        }
        .frame(height: 36)
    }
}
