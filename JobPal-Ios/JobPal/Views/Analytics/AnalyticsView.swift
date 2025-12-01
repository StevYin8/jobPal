import SwiftUI

struct AnalyticsView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var showChart = true  // 添加状态变量来控制图表/列表显示
    
    // 计算统计数据
    private var totalJobs: Int {
        return dataManager.jobs.count
    }
    
    private var totalInterviews: Int {
        return dataManager.getActiveInterviews().count
    }
    
    private var offerRate: Double {
        let offerCount = dataManager.jobs.filter { $0.status == .offer }.count
        return totalJobs > 0 ? Double(offerCount) / Double(totalJobs) * 100 : 0
    }
    
    private var responseRate: Double {
        let respondedCount = dataManager.jobs.filter { $0.status != .wishlist }.count
        return totalJobs > 0 ? Double(respondedCount) / Double(totalJobs) * 100 : 0
    }
    
    private var statusDistribution: [JobStatusDistribution] {
        var distribution: [JobStatusDistribution] = []
        
        for status in JobStatus.allCases {
            let count = dataManager.jobs.filter { $0.status == status }.count
            let percentage = totalJobs > 0 ? Double(count) / Double(totalJobs) * 100 : 0
            
            distribution.append(JobStatusDistribution(
                status: status,
                count: count,
                percentage: percentage
            ))
        }
        
        return distribution.sorted { $0.count > $1.count }
    }
    
    private var interviewTypesDistribution: [InterviewTypeDistribution] {
        var distribution: [InterviewTypeDistribution] = []
        var customInterviewTypes = [String: Int]() // 保存自定义类型及其数量
        
        let activeInterviews = dataManager.getActiveInterviews()
        
        // 统计标准类型
        for type in InterviewType.allCases {
            let count = activeInterviews.filter { $0.type == type && $0.customTypeName.isEmpty }.count
            if count > 0 {
                distribution.append(InterviewTypeDistribution(
                    id: UUID(),
                    type: type,
                    typeName: type.rawValue,
                    count: count,
                    percentage: Double(count) / Double(activeInterviews.count) * 100
                ))
            }
        }
        
        // 统计自定义类型
        for interview in activeInterviews {
            let typeName = interview.customTypeName
            if !typeName.isEmpty {
                customInterviewTypes[typeName] = (customInterviewTypes[typeName] ?? 0) + 1
            }
        }
        
        // 自定义类型的颜色列表（与内置类型颜色不同）
        let customColors: [Color] = [
            Color(hex: "8B5CF6"), // 紫色
            Color(hex: "EC4899"), // 粉色
            Color(hex: "14B8A6"), // 青绿色
            Color(hex: "F59E0B"), // 琥珀色
            Color(hex: "6366F1"), // 靛蓝色
            Color(hex: "10B981"), // 绿松石色
            Color(hex: "EF4444")  // 红色
        ]
        
        // 添加自定义类型分布
        var colorIndex = 0
        for (name, count) in customInterviewTypes {
            distribution.append(InterviewTypeDistribution(
                id: UUID(),
                type: InterviewType.video, // 使用video作为默认类型
                typeName: name,
                isCustomType: true,
                customColor: customColors[colorIndex % customColors.count], // 分配自定义颜色
                count: count,
                percentage: Double(count) / Double(activeInterviews.count) * 100
            ))
            colorIndex += 1
        }
        
        return distribution.sorted { $0.count > $1.count }
    }
    
    var body: some View {
        ZStack {
            Color.background
                .ignoresSafeArea(.all, edges: .bottom)
            
            ScrollView {
                VStack(spacing: 0) {
                    // 标题
                    HStack {
                        Text(LocalizedStrings.analyticsTitle.localized)
                            .font(.system(size: 22, weight: .bold))
                        
                        Spacer()
                    }
                    .padding(16)
                    .padding(.top, 8)
                    
                    // 摘要卡片
                    HStack(spacing: 12) {
                        // 职位数卡片
                        VStack(spacing: 8) {
                            Text("\(totalJobs)")
                                .font(.system(size: 24, weight: .bold))
                                .foregroundColor(Color.primaryText)
                            
                            Text(LocalizedStrings.analyticsJobCount.localized)
                                .font(.system(size: 14))
                                .foregroundColor(Color.secondaryText)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(16)
                        .background(Color.secondaryBackground)
                        .cornerRadius(12)
                        .shadow(color: Color.black.opacity(0.05), radius: 2, x: 0, y: 1)
                        
                        // 面试数卡片
                        VStack(spacing: 8) {
                            Text("\(totalInterviews)")
                                .font(.system(size: 24, weight: .bold))
                                .foregroundColor(Color.primaryText)
                            
                            Text(LocalizedStrings.analyticsInterviewCount.localized)
                                .font(.system(size: 14))
                                .foregroundColor(Color.secondaryText)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(16)
                        .background(Color.secondaryBackground)
                        .cornerRadius(12)
                        .shadow(color: Color.black.opacity(0.05), radius: 2, x: 0, y: 1)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                    
                    // 响应率和录用率
                    HStack(spacing: 12) {
                        // 响应率卡片
                        VStack(spacing: 8) {
                            Text(String(format: "%.1f%%", responseRate))
                                .font(.system(size: 24, weight: .bold))
                                .foregroundColor(Color.primaryText)
                            
                            Text(LocalizedStrings.analyticsResponseRate.localized)
                                .font(.system(size: 14))
                                .foregroundColor(Color.secondaryText)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(16)
                        .background(Color.secondaryBackground)
                        .cornerRadius(12)
                        .shadow(color: Color.black.opacity(0.05), radius: 2, x: 0, y: 1)
                        
                        // 录用率卡片
                        VStack(spacing: 8) {
                            Text(String(format: "%.1f%%", offerRate))
                                .font(.system(size: 24, weight: .bold))
                                .foregroundColor(Color.primaryText)
                            
                            Text(LocalizedStrings.analyticsOfferRate.localized)
                                .font(.system(size: 14))
                                .foregroundColor(Color.secondaryText)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(16)
                        .background(Color.secondaryBackground)
                        .cornerRadius(12)
                        .shadow(color: Color.black.opacity(0.05), radius: 2, x: 0, y: 1)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                    
                    ProgressDistributionView(distributions: statusDistribution, maxCount: totalJobs)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                    
                    // 面试类型图表
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Text(LocalizedStrings.analyticsInterviewDistribution.localized)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(Color.primaryText)
                            
                            Spacer()
                            
                            HStack(spacing: 8) {
                                Button(action: {
                                    withAnimation(.easeInOut(duration: 0.3)) {
                                        showChart = true
                                    }
                                }) {
                                Text(LocalizedStrings.analyticsChart.localized)
                                    .font(.system(size: 12))
                                    .padding(.vertical, 4)
                                    .padding(.horizontal, 8)
                                        .background(showChart ? Color(hex: "0088FF") : Color.tertiaryBackground)
                                        .foregroundColor(showChart ? .white : Color.secondaryText)
                                    .cornerRadius(4)
                                }
                                
                                Button(action: {
                                    withAnimation(.easeInOut(duration: 0.3)) {
                                        showChart = false
                                    }
                                }) {
                                Text(LocalizedStrings.analyticsList.localized)
                                    .font(.system(size: 12))
                                    .padding(.vertical, 4)
                                    .padding(.horizontal, 8)
                                        .background(!showChart ? Color(hex: "0088FF") : Color.tertiaryBackground)
                                        .foregroundColor(!showChart ? .white : Color.secondaryText)
                                    .cornerRadius(4)
                                }
                            }
                        }
                        
                        // 饼图或列表视图
                        if totalInterviews > 0 {
                            if showChart {
                                // 饼图视图
                            HStack {
                                // 圆形图表
                                ZStack {
                                    Circle()
                                        .trim(from: 0, to: 1)
                                        .stroke(Color.gray.opacity(0.2), lineWidth: 25)
                                        .frame(width: 150, height: 150)
                                    
                                    ForEach(0..<interviewTypesDistribution.count, id: \.self) { index in
                                        let item = interviewTypesDistribution[index]
                                        let startAngle = getStartAngle(for: index)
                                        let endAngle = startAngle + item.percentage / 100 * 360
                                        
                                        Circle()
                                            .trim(from: startAngle / 360, to: endAngle / 360)
                                                .stroke(item.color.opacity(0.6), lineWidth: 25)
                                            .rotationEffect(.degrees(-90))
                                            .frame(width: 150, height: 150)
                                    }
                                    
                                        // 中心文字
                                        VStack {
                                            Text("\(totalInterviews)")
                                                .font(.system(size: 24, weight: .bold))
                                                .foregroundColor(Color.primaryText.opacity(0.7))
                                            
                                            Text(LocalizedStrings.analyticsInterviews.localized)
                                                .font(.system(size: 14))
                                                .foregroundColor(Color.secondaryText.opacity(0.8))
                                        }
                                    }
                                
                                // 图例
                                    VStack(alignment: .leading, spacing: 8) {
                                    ForEach(interviewTypesDistribution) { item in
                                        HStack {
                                            Circle()
                                                    .fill(item.color.opacity(0.6))
                                                .frame(width: 12, height: 12)
                                            
                                            Text(item.displayName)
                                                .font(.system(size: 12))
                                                .foregroundColor(Color.primaryText)
                                            
                                            Spacer()
                                            
                                            Text("\(item.count) (\(Int(item.percentage))%)")
                                                .font(.system(size: 12))
                                                .foregroundColor(Color.secondaryText)
                                        }
                                    }
                                }
                                    .padding(.leading, 12)
                                }
                                .padding(.vertical, 16)
                                .padding(.horizontal, 8)
                                .frame(maxWidth: .infinity)
                            } else {
                                // 列表视图
                                VStack(spacing: 0) {
                                    ForEach(interviewTypesDistribution) { item in
                                        HStack {
                                            // 类型图标和颜色指示
                                            Circle()
                                                .fill(item.color.opacity(0.6))
                                                .frame(width: 12, height: 12)
                                            
                                            Text(item.displayName)
                                                .font(.system(size: 14))
                                                .foregroundColor(Color.primaryText)
                                                .padding(.leading, 8)
                                            
                                            Spacer()
                                            
                                            HStack(spacing: 4) {
                                                Text("\(item.count)\(LocalizedStrings.analyticsTimes.localized)")
                                                    .font(.system(size: 14, weight: .medium))
                                                    .foregroundColor(Color.primaryText)
                                                
                                                Text("(\(Int(item.percentage))%)")
                                                    .font(.system(size: 12))
                                                    .foregroundColor(Color.secondaryText)
                                            }
                            }
                                        .padding(.vertical, 12)
                                        .padding(.horizontal, 16)
                                        
                                        if item.id != interviewTypesDistribution.last?.id {
                                            Divider()
                                                .padding(.leading, 36)
                                        }
                                    }
                                }
                                .background(Color.secondaryBackground)
                                .cornerRadius(8)
                                .padding(.top, 8)
                            }
                        } else {
                            Text(LocalizedStrings.analyticsNoData.localized)
                                .font(.system(size: 14))
                                .foregroundColor(Color.secondaryText)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.vertical, 32)
                        }
                    }
                    .padding(16)
                    .background(Color.secondaryBackground)
                    .cornerRadius(12)
                    .shadow(color: Color.black.opacity(0.05), radius: 2, x: 0, y: 1)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                    
                    // 底部间距
                    Spacer(minLength: 120) // 增加底部间距给TabBar留空间
                }
            }
        }
        .refreshOnLanguageChange()
    }
    
    // 计算饼图的起始角度
    private func getStartAngle(for index: Int) -> Double {
        var totalPercentage = 0.0
        for i in 0..<index {
            totalPercentage += interviewTypesDistribution[i].percentage
        }
        return totalPercentage / 100 * 360
    }
}

// 职位状态分布模型
struct JobStatusDistribution: Identifiable {
    var id = UUID()
    var status: JobStatus
    var count: Int
    var percentage: Double
}

// 面试类型分布模型
struct InterviewTypeDistribution: Identifiable {
    var id = UUID()
    var type: InterviewType
    var typeName: String
    var isCustomType: Bool = false
    var customColor: Color? = nil
    var count: Int
    var percentage: Double
    
    // 显示名称
    var displayName: String {
        return typeName
    }
    
    // 获取颜色（自定义类型使用customColor，内置类型使用type.color）
    var color: Color {
        if isCustomType, let color = customColor {
            return color
        }
        return type.color
    }
}

// 进度条视图
struct ProgressBarView: View {
    var label: String
    var value: String
    var percentage: Double
    var color: Color
    
    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text(label)
                    .font(.system(size: 14))
                    .foregroundColor(Color.primaryText)
                
                Spacer()
                
                Text(value)
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
            }
            
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(Color.gray.opacity(0.2))
                    .frame(height: 8)
                    .cornerRadius(4)
                
                Rectangle()
                    .fill(color)
                    .frame(width: max(getProgressWidth(), 0), height: 8)
                    .cornerRadius(4)
            }
        }
    }
    
    private func getProgressWidth() -> CGFloat {
        return UIScreen.main.bounds.width - 32 - 32 - 32 * percentage / 100
    }
}

// 状态圆环视图
struct StatusCircleView: View {
    var status: JobStatus
    var count: Int
    
    // 获取更柔和的颜色
    private var softerColor: Color {
        // 将颜色透明度降低，使其更柔和
        return status.color.opacity(0.7)
    }
    
    var body: some View {
        VStack {
            ZStack {
                // 外圈 - 颜色更浅
                Circle()
                    .stroke(softerColor.opacity(0.12), lineWidth: 8)
                    .frame(width: 80, height: 80)
                
                // 内圈 - 颜色更柔和
                Circle()
                    .stroke(softerColor.opacity(0.25), lineWidth: 8)
                    .frame(width: 80, height: 80)
                    .mask(
                        Circle()
                            .trim(from: 0, to: min(CGFloat(count) / 10.0, 1.0))
                            .stroke(style: StrokeStyle(lineWidth: 8, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .frame(width: 80, height: 80)
                    )
                
                // 图标 - 颜色更柔和
                Image(systemName: status.icon)
                    .font(.system(size: 20))
                    .foregroundColor(softerColor)
                
                // 数字
                Text("\(count)")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Color.black.opacity(0.7))
                    .offset(y: 30)
            }
            
            Text(status.rawValue)
                .font(.system(size: 14))
                .foregroundColor(Color.gray.opacity(0.8))
                .padding(.top, 8)
        }
        .frame(height: 120)
    }
}

// 气泡图视图
struct BubbleChartView: View {
    var distributions: [JobStatusDistribution]
    
    // 计算最大值，用于确定比例
    private var maxCount: Int {
        distributions.map { $0.count }.max() ?? 1
    }
    
    // 根据状态数量确定布局方式
    private var columns: [GridItem] {
        let count = distributions.count
        if count <= 2 {
            return [GridItem(.flexible()), GridItem(.flexible())]
        } else if count <= 4 {
            return [GridItem(.flexible()), GridItem(.flexible())]
        } else {
            return [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]
        }
    }
    
    var body: some View {
        VStack(spacing: 16) {
            // 使用卡片式设计替代气泡图
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(distributions) { item in
                    StatusCardView(item: item, maxCount: maxCount)
                }
            }
            .padding(.vertical, 8)
            
            // 显示提示信息
            HStack(spacing: 6) {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: "0088FF").opacity(0.6))
                
                Text("卡片高亮显示状态占比")
                    .font(.system(size: 12))
                    .foregroundColor(.gray.opacity(0.8))
                
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
    }
}

// 状态卡片视图
struct StatusCardView: View {
    var item: JobStatusDistribution
    var maxCount: Int

    // 计算进度条长度比例
    private var progressRatio: CGFloat {
        if maxCount <= 0 {
            return 0.05
        }
        return max(CGFloat(item.count) / CGFloat(maxCount), 0.05)
    }

    // 根据布局确定列数
    private var columns: Int {
        let count = UIScreen.main.bounds.width > 380 ? 2 : 1
        return count
    }

    // MARK: - Extracted Views
    private var headerView: some View {
        HStack {
            HStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(item.status.color.opacity(0.15))
                        .frame(width: 36, height: 36)
                    Image(systemName: item.status.icon)
                        .font(.system(size: 15))
                        .foregroundColor(item.status.color)
                }
                Text(item.status.rawValue)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.black.opacity(0.8))
            }
            Spacer()
            Text("\(Int(item.percentage))%")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(Color.secondaryText)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.gray.opacity(0.1))
                .cornerRadius(10)
        }
    }

    private var countView: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("\(item.count)")
                .font(.system(size: 32, weight: .bold))
                .foregroundColor(item.status.color.opacity(0.9))
            Text("个")
                .font(.system(size: 14))
                .foregroundColor(Color.gray.opacity(0.8))
                .padding(.leading, 2)
            Spacer()
        }
        .padding(.vertical, 4)
    }

    private var progressBarView: some View {
        let barWidth = progressRatio * (UIScreen.main.bounds.width - 72) / CGFloat(columns)
        return ZStack(alignment: .leading) {
            Rectangle()
                .fill(Color.gray.opacity(0.1))
                .frame(height: 6)
                .cornerRadius(3)
            Rectangle()
                .fill(LinearGradient(
                    gradient: Gradient(colors: [
                        item.status.color.opacity(0.7),
                        item.status.color.opacity(0.5)
                    ]),
                    startPoint: .leading,
                    endPoint: .trailing
                ))
                .frame(width: barWidth, height: 6)
                .cornerRadius(3)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                headerView
                countView
                progressBarView
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.secondaryBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(item.status.color.opacity(0.1), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 2)
        }
    }
}

// MARK: - 申请进度分布自定义视图
struct ProgressDistributionView: View {
    var distributions: [JobStatusDistribution]
    var maxCount: Int

    // 改为两列布局，更符合手机屏幕宽度比例
    // 使用 .adaptive 确保每列宽度相等，防止单个卡片扩展
    private var gridItems: [GridItem] {
        [
            GridItem(.flexible(), spacing: 12),
            GridItem(.flexible(), spacing: 12)
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 标题样式优化
            Text(LocalizedStrings.analyticsProgressDistribution.localized)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(Color.primaryText)
                .padding(.bottom, 6)
            
            // 优化布局，使用2列网格
            LazyVGrid(columns: gridItems, alignment: .leading, spacing: 12) {
                ForEach(distributions) { item in
                    CompactStatusCardView(item: item, maxCount: maxCount)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 4, x: 0, y: 2)
    }
}

// 全新设计的紧凑型状态卡片
struct CompactStatusCardView: View {
    var item: JobStatusDistribution
    var maxCount: Int
    
    private var ratio: CGFloat {
        maxCount > 0 ? CGFloat(item.count) / CGFloat(maxCount) : 0
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 标题和图标采用水平布局，更加紧凑
            HStack(spacing: 8) {
                // 圆形状态图标，使用微妙的阴影
                ZStack {
                    Circle()
                        .fill(item.status.color.opacity(0.15))
                        .frame(width: 32, height: 32)
                    
                    Image(systemName: item.status.icon)
                        .font(.system(size: 14))
                        .foregroundColor(item.status.color)
                }
                
                // 右侧文本信息
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.status.displayName)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Color.primaryText)
                    
                    // 数字和百分比在同一行
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(item.count)")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(item.status.color)
                        
                        Text("(\(Int(item.percentage))%)")
                            .font(.system(size: 12))
                            .foregroundColor(Color.secondaryText)
                    }
                }
                
                Spacer(minLength: 0)
            }
            
            // 进度条设计优化，增加内部标签
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    // 背景条
                    Capsule()
                        .fill(Color.gray.opacity(0.1))
                        .frame(height: 6)
                    
                    // 前景进度条，使用渐变色增强视觉效果
                    Capsule()
                        .fill(
                            LinearGradient(
                                gradient: Gradient(colors: [
                                    item.status.color,
                                    item.status.color.opacity(0.7)
                                ]),
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(
                            width: max(geometry.size.width * CGFloat(ratio), 4),
                            height: 6
                        )
                }
            }
            .frame(height: 6)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.secondaryBackground)
                .shadow(color: Color.black.opacity(0.03), radius: 4, x: 0, y: 2)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(
                    Color.primary.opacity(0.1),
                    lineWidth: 0.5
                )
        )
    }
}

struct ProgressCardView: View {
    var item: JobStatusDistribution
    var maxCount: Int

    private var ratio: CGFloat {
        maxCount > 0 ? CGFloat(item.count) / CGFloat(maxCount) : 0
    }

    var body: some View {
        // 调整卡片内容，减小各元素尺寸，使整体更紧凑
        VStack(spacing: 8) {
            Circle()
                .fill(item.status.color.opacity(0.2))
                .frame(width: 40, height: 40)
                .overlay(
                    Image(systemName: item.status.icon)
                        .font(.system(size: 16))
                        .foregroundColor(item.status.color)
                )
            Text(item.status.rawValue)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(Color.primaryText)
            Text("\(item.count)")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(item.status.color)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.gray.opacity(0.2))
                    .frame(height: 6)
                Capsule()
                    .fill(item.status.color)
                    .frame(width: (UIScreen.main.bounds.width - 80) / 3 * ratio, height: 6)
                // 减小百分比文字大小，使进度条更紧凑
                Text("\(Int(item.percentage))%")
                    .font(.system(size: 10))
                    .foregroundColor(.white)
                    .offset(x: (UIScreen.main.bounds.width - 80) / 3 * ratio - 16)
            }
        }
    }
}

struct AnalyticsView_Previews: PreviewProvider {
    static var previews: some View {
        AnalyticsView()
            .environmentObject(DataManager())
    }
}

