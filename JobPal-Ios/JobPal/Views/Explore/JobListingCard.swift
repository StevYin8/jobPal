//
//  JobListingCard.swift
//  JobPal
//
//  职位卡片组件 - 展示职位列表项
//

import SwiftUI

struct JobListingCard: View {
    let job: JobListingItem
    var showMatchScore: Bool = false
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 12) {
                // 顶部：职位名称和薪资/匹配度
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(job.title)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(Color.primaryText)
                            .lineLimit(1)
                        
                        Text(job.company)
                            .font(.system(size: 14))
                            .foregroundColor(Color.secondaryText)
                            .lineLimit(1)
                    }
                    
                    Spacer()
                    
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(job.formattedSalary)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(Color.primaryAccent)
                        
                        // 匹配度标签（使用后端返回的分数）
                        if showMatchScore, let score = job.matchScore, score >= 40 {
                            matchScoreBadge(level: job.matchLevel)
                        }
                    }
                }
                
                // 中间：标签区域
                HStack(spacing: 6) {
                    // 城市（精致标签样式）
                    if let cityText = job.formattedCity {
                        HStack(spacing: 3) {
                            Image(systemName: "mappin.circle.fill")
                                .font(.system(size: 10))
                            Text(cityText)
                                .font(.system(size: 11, weight: .medium))
                        }
                        .foregroundColor(Color(hex: "5B7FA3"))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color(hex: "5B7FA3").opacity(0.1))
                        .cornerRadius(10)
                    }
                    
                    // 远程标签
                    if job.isRemote {
                        TagView(text: "远程", style: .highlight)
                    }
                    
                    // 技能标签（最多显示2个）
                    if let tags = job.tags {
                        ForEach(tags.prefix(2), id: \.self) { tag in
                            TagView(text: tag, style: .secondary)
                        }
                    }
                    
                    Spacer()
                }
                
                // 底部：发布时间和来源
                HStack {
                    // 发布时间
                    if !job.formattedPubDate.isEmpty {
                        HStack(spacing: 4) {
                            Image(systemName: "clock")
                                .font(.system(size: 11))
                            Text(job.formattedPubDate)
                                .font(.system(size: 12))
                        }
                        .foregroundColor(Color.tertiaryText)
                    }
                    
                    Spacer()
                    
                    // 来源标签
                    SourceTag(source: job.source, displayName: job.sourceDisplayName, color: job.sourceColor)
                }
            }
            .padding(16)
            .background(Color.secondaryBackground)
            .cornerRadius(12)
            .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 2)
        }
        .buttonStyle(PlainButtonStyle())
    }
    
    // MARK: - 匹配度标签
    private func matchScoreBadge(level: MatchLevel) -> some View {
        HStack(spacing: 3) {
            Image(systemName: matchScoreIcon(level))
                .font(.system(size: 9))
            Text(level.displayName)
                .font(.system(size: 10, weight: .medium))
        }
        .foregroundColor(Color(hex: level.color))
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(Color(hex: level.color).opacity(0.1))
        .cornerRadius(6)
    }
    
    private func matchScoreIcon(_ level: MatchLevel) -> String {
        switch level {
        case .excellent: return "star.fill"
        case .good: return "hand.thumbsup.fill"
        case .fair: return "equal.circle.fill"
        case .low: return "arrow.down.circle.fill"
        }
    }
}

// MARK: - 标签样式
enum TagStyle {
    case primary
    case secondary
    case highlight
}

// MARK: - 通用标签组件
struct TagView: View {
    let text: String
    let style: TagStyle
    
    var body: some View {
        Text(text)
            .font(.system(size: 11))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(backgroundColor)
            .foregroundColor(textColor)
            .cornerRadius(4)
    }
    
    private var backgroundColor: Color {
        switch style {
        case .primary:
            return Color.primaryAccent.opacity(0.15)
        case .secondary:
            return Color.tertiaryBackground
        case .highlight:
            return Color.success.opacity(0.15)
        }
    }
    
    private var textColor: Color {
        switch style {
        case .primary:
            return Color.primaryAccent
        case .secondary:
            return Color.secondaryText
        case .highlight:
            return Color.success
        }
    }
}

// MARK: - 来源标签组件
struct SourceTag: View {
    let source: String
    let displayName: String
    let color: String
    
    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(Color(hex: color))
                .frame(width: 6, height: 6)
            
            Text(displayName)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(Color(hex: color))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color(hex: color).opacity(0.1))
        .cornerRadius(4)
    }
}

// MARK: - Preview
struct JobListingCard_Previews: PreviewProvider {
    static var previews: some View {
        VStack(spacing: 12) {
            JobListingCard(
                job: JobListingItem(
                    id: 1,
                    title: "高级 iOS 开发工程师",
                    company: "字节跳动",
                    city: ["北京"],
                    salaryMin: 30000,
                    salaryMax: 50000,
                    salaryRaw: nil,
                    salaryCurrency: "CNY",
                    isRemote: false,
                    tags: ["Swift", "SwiftUI", "Objective-C"],
                    skills: ["Swift", "SwiftUI"],
                    source: "boss",
                    url: "https://example.com",
                    pubDate: Date().addingTimeInterval(-3600 * 24),
                    createdAt: Date().addingTimeInterval(-3600 * 24),
                    matchScore: 85.0,
                    scoreDetails: nil,
                    cityPriority: 0
                ),
                showMatchScore: true,
                onTap: {}
            )
            
            JobListingCard(
                job: JobListingItem(
                    id: 2,
                    title: "全栈工程师",
                    company: "创业公司",
                    city: ["上海", "杭州"],
                    salaryMin: 25000,
                    salaryMax: 40000,
                    salaryRaw: nil,
                    salaryCurrency: "CNY",
                    isRemote: true,
                    tags: ["React", "Node.js"],
                    skills: nil,
                    source: "v2ex",
                    url: "https://example.com",
                    pubDate: Date().addingTimeInterval(-3600 * 2),
                    createdAt: Date().addingTimeInterval(-3600 * 2),
                    matchScore: 65.0,
                    scoreDetails: nil,
                    cityPriority: 1
                ),
                showMatchScore: true,
                onTap: {}
            )
        }
        .padding()
        .background(Color.background)
    }
}
