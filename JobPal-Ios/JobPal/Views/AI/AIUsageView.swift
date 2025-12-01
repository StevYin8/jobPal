import SwiftUI

/// AI 使用情况视图
struct AIUsageView: View {
    @StateObject private var viewModel = AIViewModel()
    
    var body: some View {
        VStack(spacing: 16) {
            if let quota = viewModel.usageQuota {
                // 调用次数
                UsageProgressView(
                    title: "今日调用次数",
                    used: quota.callsUsed,
                    limit: quota.callsLimit,
                    icon: "sparkles"
                )
                
                // Token 使用量
                UsageProgressView(
                    title: "今日 Token 使用",
                    used: quota.tokensUsed,
                    limit: quota.tokensLimit,
                    icon: "text.word.spacing"
                )
                
                // Pro 状态
                if quota.isPro {
                    HStack {
                        Image(systemName: "crown.fill")
                            .foregroundColor(.yellow)
                        Text("Pro 会员")
                            .font(.subheadline)
                            .fontWeight(.medium)
                        Spacer()
                        Text("无限制")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding()
                    .background(Color.yellow.opacity(0.1))
                    .cornerRadius(12)
                }
            } else {
                // 加载中或加载失败
                HStack {
                    Spacer()
                    if viewModel.isLoading {
                        ProgressView()
                    } else {
                        VStack(spacing: 8) {
                            Image(systemName: "wifi.slash")
                                .font(.title2)
                                .foregroundColor(.secondary)
                            Text("无法获取使用情况")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Button("重试") {
                                Task {
                                    await viewModel.fetchUsageQuota()
                                }
                            }
                            .font(.caption)
                        }
                    }
                    Spacer()
                }
                .padding()
            }
        }
        .task {
            await viewModel.fetchUsageQuota()
        }
    }
}

/// 使用量进度视图
struct UsageProgressView: View {
    let title: String
    let used: Int
    let limit: Int
    let icon: String
    
    private var progress: Double {
        guard limit > 0 else { return 0 }
        return min(Double(used) / Double(limit), 1.0)
    }
    
    private var progressColor: Color {
        if progress >= 0.9 {
            return .red
        } else if progress >= 0.7 {
            return .orange
        } else {
            return .accentColor
        }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .foregroundColor(.accentColor)
                Text(title)
                    .font(.subheadline)
                Spacer()
                Text("\(used) / \(limit)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(Color.gray.opacity(0.2))
                        .frame(height: 6)
                        .cornerRadius(3)
                    
                    Rectangle()
                        .fill(progressColor)
                        .frame(width: geometry.size.width * progress, height: 6)
                        .cornerRadius(3)
                }
            }
            .frame(height: 6)
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }
}

/// AI 功能入口卡片
struct AIFeatureCard: View {
    let title: String
    let description: String
    let icon: String
    let color: Color
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundColor(color)
                    .frame(width: 44, height: 44)
                    .background(color.opacity(0.1))
                    .cornerRadius(12)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)
                        .foregroundColor(.primary)
                    Text(description)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .foregroundColor(.secondary)
            }
            .padding()
            .background(Color(.systemGray6))
            .cornerRadius(16)
        }
    }
}

#Preview {
    VStack(spacing: 16) {
        AIUsageView()
        
        AIFeatureCard(
            title: "智能解析 JD",
            description: "从职位描述自动提取信息",
            icon: "doc.text.magnifyingglass",
            color: .blue
        ) {}
        
        AIFeatureCard(
            title: "简历匹配分析",
            description: "分析简历与职位的匹配度",
            icon: "chart.bar.doc.horizontal",
            color: .green
        ) {}
    }
    .padding()
}
