//
//  TrendChartView.swift
//  JobPal
//
//  趋势图模块
//

import SwiftUI

struct TrendChartView: View {
    let stat: JobStat
    @State private var selectedTab: Int = 0
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // 标题和切换
            HStack {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.system(size: 18))
                    .foregroundColor(Color(hex: "007AFF"))
                
                Text("analytics.trend.title".localized)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
                
                Spacer()
                
                // 切换按钮
                HStack(spacing: 0) {
                    TabButton(
                        title: "analytics.trend.apply".localized,
                        isSelected: selectedTab == 0,
                        action: { selectedTab = 0 }
                    )
                    
                    TabButton(
                        title: "analytics.trend.interview".localized,
                        isSelected: selectedTab == 1,
                        action: { selectedTab = 1 }
                    )
                }
                .background(Color.tertiaryBackground)
                .cornerRadius(8)
            }
            
            // 图表区域
            if selectedTab == 0 {
                LineChartView(
                    data: stat.weeklyApplied,
                    valueKeyPath: \.applyCount,
                    color: Color(hex: "FF9500"),
                    title: "analytics.trend.apply.count".localized
                )
            } else {
                LineChartView(
                    data: stat.weeklyInterviews,
                    valueKeyPath: \.interviewCount,
                    color: Color(hex: "007AFF"),
                    title: "analytics.trend.interview.count".localized
                )
            }
            
            // 统计摘要
            HStack(spacing: 16) {
                TrendSummaryItem(
                    title: "analytics.trend.total".localized,
                    value: selectedTab == 0 ? stat.thisWeekAppliedCount : stat.thisWeekInterviewCount,
                    color: selectedTab == 0 ? Color(hex: "FF9500") : Color(hex: "007AFF")
                )
                
                TrendSummaryItem(
                    title: "analytics.trend.daily.avg".localized,
                    value: selectedTab == 0 
                        ? (stat.weeklyApplied.isEmpty ? 0 : stat.thisWeekAppliedCount / max(stat.weeklyApplied.count, 1))
                        : (stat.weeklyInterviews.isEmpty ? 0 : stat.thisWeekInterviewCount / max(stat.weeklyInterviews.count, 1)),
                    color: Color.secondaryText
                )
                
                Spacer()
            }
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 4, x: 0, y: 2)
    }
}

// MARK: - 切换按钮
struct TabButton: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(isSelected ? .white : Color.secondaryText)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(isSelected ? Color(hex: "007AFF") : Color.clear)
                .cornerRadius(6)
        }
    }
}

// MARK: - 折线图视图
struct LineChartView: View {
    let data: [DailyStat]
    let valueKeyPath: KeyPath<DailyStat, Int>
    let color: Color
    let title: String
    
    @State private var animationProgress: CGFloat = 0
    
    private var maxValue: Int {
        max(data.map { $0[keyPath: valueKeyPath] }.max() ?? 1, 1)
    }
    
    var body: some View {
        VStack(spacing: 8) {
            // 图表
            GeometryReader { geometry in
                let width = geometry.size.width
                let height = geometry.size.height - 30
                let stepX = data.isEmpty ? width : width / CGFloat(max(data.count - 1, 1))
                
                ZStack {
                    // 背景网格线
                    VStack(spacing: 0) {
                        ForEach(0..<4) { i in
                            Divider()
                                .background(Color.gray.opacity(0.2))
                            if i < 3 {
                                Spacer()
                            }
                        }
                    }
                    .frame(height: height)
                    
                    // 折线和数据点
                    if !data.isEmpty {
                        // 填充区域
                        Path { path in
                            path.move(to: CGPoint(x: 0, y: height))
                            
                            for (index, item) in data.enumerated() {
                                let x = CGFloat(index) * stepX
                                let value = CGFloat(item[keyPath: valueKeyPath])
                                let y = height - (value / CGFloat(maxValue)) * height * animationProgress
                                
                                if index == 0 {
                                    path.addLine(to: CGPoint(x: x, y: y))
                                } else {
                                    path.addLine(to: CGPoint(x: x, y: y))
                                }
                            }
                            
                            path.addLine(to: CGPoint(x: CGFloat(data.count - 1) * stepX, y: height))
                            path.closeSubpath()
                        }
                        .fill(
                            LinearGradient(
                                colors: [color.opacity(0.3), color.opacity(0.05)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        
                        // 折线
                        Path { path in
                            for (index, item) in data.enumerated() {
                                let x = CGFloat(index) * stepX
                                let value = CGFloat(item[keyPath: valueKeyPath])
                                let y = height - (value / CGFloat(maxValue)) * height * animationProgress
                                
                                if index == 0 {
                                    path.move(to: CGPoint(x: x, y: y))
                                } else {
                                    path.addLine(to: CGPoint(x: x, y: y))
                                }
                            }
                        }
                        .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        
                        // 数据点
                        ForEach(Array(data.enumerated()), id: \.offset) { index, item in
                            let x = CGFloat(index) * stepX
                            let value = CGFloat(item[keyPath: valueKeyPath])
                            let y = height - (value / CGFloat(maxValue)) * height * animationProgress
                            
                            Circle()
                                .fill(Color.secondaryBackground)
                                .frame(width: 8, height: 8)
                                .overlay(
                                    Circle()
                                        .stroke(color, lineWidth: 2)
                                )
                                .position(x: x, y: y)
                        }
                    }
                    
                    // X轴标签
                    HStack(spacing: 0) {
                        ForEach(Array(data.enumerated()), id: \.offset) { index, item in
                            Text(item.weekdayString)
                                .font(.system(size: 10))
                                .foregroundColor(Color.secondaryText)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .position(x: width / 2, y: height + 15)
                }
            }
            .frame(height: 150)
            .onAppear {
                withAnimation(.easeOut(duration: 1.0)) {
                    animationProgress = 1.0
                }
            }
        }
    }
}

// MARK: - 趋势摘要项
struct TrendSummaryItem: View {
    let title: String
    let value: Int
    let color: Color
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 12))
                .foregroundColor(Color.secondaryText)
            
            Text("\(value)")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(color)
        }
    }
}
