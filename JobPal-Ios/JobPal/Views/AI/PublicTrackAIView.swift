import SwiftUI

struct PublicTrackAIView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var query = ""

    private var upcomingEvents: [PublicTimelineEvent] {
        Array(dataManager.getUpcomingPublicTimelineEvents(daysAhead: 14).prefix(6))
    }

    private var focusOpportunities: [PublicOpportunity] {
        Array(dataManager.activePublicOpportunities.prefix(5))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                headerCard
                quickActionsCard
                focusCard
                timelineCard
                askCard
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 120)
        }
        .background(Color.background)
        .navigationTitle("AI 考公助手")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("帮你盯岗位、盯时间、盯偏好")
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(Color.primaryText)
            Text("你只需要告诉 AI 目标地区、单位和岗位，剩下的筛选、提醒和跟进建议交给它。")
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Color.secondaryBackground)
        .cornerRadius(18)
    }

    private var quickActionsCard: some View {
        sectionCard(title: "快捷动作") {
            actionChip("帮我筛出快截止岗位")
            actionChip("给我看最近 7 天节点")
            actionChip("总结我当前偏好")
            actionChip("帮我做一份岗位优先级")
        }
    }

    private var focusCard: some View {
        sectionCard(title: "重点关注") {
            if focusOpportunities.isEmpty {
                Text("先新增岗位，AI 才能帮你排序和提醒。")
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
            } else {
                ForEach(focusOpportunities) { opportunity in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(opportunity.title)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(Color.primaryText)
                            Spacer()
                            Text(opportunity.category.displayName)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(opportunity.category.tintColor)
                        }
                        Text("\(opportunity.organizationName) · \(opportunity.city)")
                            .font(.system(size: 13))
                            .foregroundColor(Color.secondaryText)
                    }
                    .padding(14)
                    .background(Color.cardBackground)
                    .cornerRadius(14)
                }
            }
        }
    }

    private var timelineCard: some View {
        sectionCard(title: "最近节点") {
            if upcomingEvents.isEmpty {
                Text("暂无临近节点，AI 会在你新增时间后开始提示。")
                    .font(.system(size: 14))
                    .foregroundColor(Color.secondaryText)
            } else {
                ForEach(upcomingEvents) { event in
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(event.title)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(Color.primaryText)
                            Text("\(event.type.displayName) · \(formattedDate(event.date))")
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
    }

    private var askCard: some View {
        sectionCard(title: "直接问我") {
            TextField("例如：帮我判断这个岗位值不值得投", text: $query)
                .padding(14)
                .background(Color.cardBackground)
                .cornerRadius(14)
            Text("后续这里可以接入岗位解析、偏好匹配和节点提醒生成。")
                .font(.system(size: 12))
                .foregroundColor(Color.secondaryText)
        }
    }

    private func sectionCard<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Color.secondaryText)
            content()
        }
    }

    private func actionChip(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(Color.primaryText)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color.secondaryBackground)
            .cornerRadius(999)
    }

    private func formattedDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "M月d日 HH:mm"
        return formatter.string(from: date)
    }
}
