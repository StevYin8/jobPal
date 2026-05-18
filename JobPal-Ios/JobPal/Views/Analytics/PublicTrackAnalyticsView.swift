import SwiftUI

struct PublicTrackAnalyticsView: View {
    @EnvironmentObject var dataManager: DataManager

    private var opportunities: [PublicOpportunity] {
        dataManager.activePublicOpportunities
    }

    private var archivedCount: Int {
        dataManager.getArchivedPublicOpportunities().count
    }

    private var upcomingEvents: [PublicTimelineEvent] {
        dataManager.getUpcomingPublicTimelineEvents(daysAhead: 14)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                titleRow
                overviewCard
                categoryCard
                timelineCard
                suggestionCard
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 120)
        }
        .background(Color.background)
        .navigationTitle("考公分析")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var titleRow: some View {
        HStack {
            Text("考公分析")
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(Color.primaryText)
            Spacer()
        }
    }

    private var overviewCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("记录概览")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(Color.primaryText)
            HStack(spacing: 10) {
                metric(title: "在跟岗位", value: "\(opportunities.count)", color: Color(hex: "B42318"))
                metric(title: "已归档", value: "\(archivedCount)", color: Color(hex: "8E8E93"))
                metric(title: "近 14 天节点", value: "\(upcomingEvents.count)", color: Color(hex: "0A84FF"))
            }
        }
        .padding(18)
        .background(Color.secondaryBackground)
        .cornerRadius(18)
    }

    private var categoryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("岗位类别分布")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(Color.primaryText)

            ForEach(PublicOpportunityCategory.allCases) { category in
                let count = opportunities.filter { $0.category == category }.count
                HStack {
                    Text(category.displayName)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(Color.primaryText)
                    Spacer()
                    Text("\(count)")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(category.tintColor)
                }
                .padding(14)
                .background(Color.cardBackground)
                .cornerRadius(14)
            }
        }
        .padding(18)
        .background(Color.secondaryBackground)
        .cornerRadius(18)
    }

    private var timelineCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("临近节点")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(Color.primaryText)

            if upcomingEvents.isEmpty {
                Text("接下来 14 天暂无关键节点。")
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
            } else {
                ForEach(Array(upcomingEvents.prefix(5))) { event in
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(event.title)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(Color.primaryText)
                            Text(formattedDate(event.date))
                                .font(.system(size: 13))
                                .foregroundColor(Color.secondaryText)
                        }
                        Spacer()
                    }
                    .padding(14)
                    .background(Color.cardBackground)
                    .cornerRadius(14)
                }
            }
        }
        .padding(18)
        .background(Color.secondaryBackground)
        .cornerRadius(18)
    }

    private var suggestionCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("跟进建议")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(Color.primaryText)
            Text(summaryText)
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)
                .lineSpacing(4)
        }
        .padding(18)
        .background(Color.secondaryBackground)
        .cornerRadius(18)
    }

    private func metric(title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(value)
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(color)
            Text(title)
                .font(.system(size: 12))
                .foregroundColor(Color.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.cardBackground)
        .cornerRadius(14)
    }

    private var summaryText: String {
        if opportunities.isEmpty {
            return "先新增岗位记录，后面这里会告诉你哪类岗位最多、哪些时间最密、哪里最该优先跟。"
        }
        if upcomingEvents.count >= 3 {
            return "最近节点比较密集，建议优先按报名截止时间排序处理，避免临近截止遗漏。"
        }
        return "当前岗位数量不多，适合继续补充更多备选岗位，避免只押单一类别。"
    }

    private func formattedDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "M月d日 HH:mm"
        return formatter.string(from: date)
    }
}
