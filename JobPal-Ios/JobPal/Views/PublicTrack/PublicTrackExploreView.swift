import SwiftUI

struct PublicTrackExploreView: View {
    @EnvironmentObject var dataManager: DataManager

    @State private var searchText = ""
    @State private var selectedCategory: PublicOpportunityCategory?
    @State private var selectedOpportunity: PublicOpportunity?

    private var categories: [PublicOpportunityCategory] {
        PublicOpportunityCategory.allCases
    }

    private var filteredOpportunities: [PublicOpportunity] {
        dataManager.publicOpportunities
            .filter { opportunity in
                let categoryMatch = selectedCategory == nil || opportunity.category == selectedCategory
                let keyword = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
                let queryMatch: Bool
                if keyword.isEmpty {
                    queryMatch = true
                } else {
                    let lower = keyword.lowercased()
                    queryMatch =
                        opportunity.title.lowercased().contains(lower) ||
                        opportunity.organizationName.lowercased().contains(lower) ||
                        opportunity.city.lowercased().contains(lower) ||
                        opportunity.region.lowercased().contains(lower) ||
                        opportunity.majorRequirement.lowercased().contains(lower)
                }
                return categoryMatch && queryMatch
            }
            .sorted { lhs, rhs in
                let lhsFollowed = dataManager.isFollowing(opportunityId: lhs.id)
                let rhsFollowed = dataManager.isFollowing(opportunityId: rhs.id)
                if lhsFollowed != rhsFollowed {
                    return lhsFollowed && !rhsFollowed
                }
                let lhsDeadline = lhs.applyEndDate ?? .distantFuture
                let rhsDeadline = rhs.applyEndDate ?? .distantFuture
                return lhsDeadline < rhsDeadline
            }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    PublicCategoryChip(title: "全部", isActive: selectedCategory == nil) {
                        selectedCategory = nil
                    }
                    ForEach(categories) { category in
                        PublicCategoryChip(title: category.displayName, isActive: selectedCategory == category) {
                            selectedCategory = category
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }

            ScrollView {
                VStack(spacing: 14) {
                    if filteredOpportunities.isEmpty {
                        PublicTrackExploreEmptyState()
                    } else {
                        ForEach(filteredOpportunities) { opportunity in
                            Button(action: {
                                selectedOpportunity = opportunity
                            }) {
                                PublicOpportunityCard(
                                    opportunity: opportunity,
                                    isFollowed: dataManager.isFollowing(opportunityId: opportunity.id),
                                    onToggleFollow: {
                                        dataManager.togglePublicOpportunityFollow(opportunity)
                                    }
                                )
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 120)
            }
        }
        .background(Color.background)
        .navigationBarHidden(true)
        .sheet(item: $selectedOpportunity) { opportunity in
            NavigationView {
                PublicOpportunityDetailView(opportunity: opportunity)
                    .environmentObject(dataManager)
            }
        }
    }

    private var header: some View {
        VStack(spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("考公探索")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(Color.primaryText)
                    Text("这里更适合补充和筛选记录，首页仍然是你真正管理岗位的地方。")
                        .font(.system(size: 13))
                        .foregroundColor(Color.secondaryText)
                }
                Spacer()
            }

            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(Color.secondaryText)
                    TextField("搜索岗位、单位、地区、专业", text: $searchText)
                        .font(.system(size: 15))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
                .background(Color.secondaryBackground)
                .cornerRadius(12)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 6)
    }
}

private struct PublicCategoryChip: View {
    let title: String
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(isActive ? .white : Color.primaryText)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(isActive ? Color(hex: "B42318") : Color.secondaryBackground)
                .cornerRadius(999)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

private struct PublicOpportunityCard: View {
    let opportunity: PublicOpportunity
    let isFollowed: Bool
    let onToggleFollow: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(opportunity.title)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(Color.primaryText)
                    Text("\(opportunity.organizationName) · \(opportunity.city)")
                        .font(.system(size: 13))
                        .foregroundColor(Color.secondaryText)
                }
                Spacer()
                Button(action: onToggleFollow) {
                    Image(systemName: isFollowed ? "bookmark.fill" : "bookmark")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(isFollowed ? Color(hex: "B42318") : Color.secondaryText)
                        .frame(width: 36, height: 36)
                        .background(Color.background)
                        .clipShape(Circle())
                }
                .buttonStyle(PlainButtonStyle())
            }

            HStack(spacing: 8) {
                ExplorePill(text: opportunity.category.displayName, color: opportunity.category.tintColor)
                ExplorePill(text: opportunity.educationRequirement, color: Color(hex: "0A84FF"))
                if let headcount = opportunity.headcount {
                    ExplorePill(text: "招 \(headcount) 人", color: Color(hex: "34C759"))
                }
            }

            Text(opportunity.majorRequirement)
                .font(.system(size: 13))
                .foregroundColor(Color.secondaryText)
                .lineLimit(2)

            HStack {
                if let applyEndDate = opportunity.applyEndDate {
                    Label("报名截止 \(formattedDate(applyEndDate))", systemImage: "calendar.badge.exclamationmark")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Color(hex: "FF3B30"))
                }
                Spacer()
                if let examDate = opportunity.writtenExamDate {
                    Text("笔试 \(formattedDate(examDate))")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Color.primaryText)
                }
            }
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(18)
    }

    private func formattedDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "M月d日"
        return formatter.string(from: date)
    }
}

private struct ExplorePill: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(color.opacity(0.12))
            .cornerRadius(999)
    }
}

private struct PublicTrackExploreEmptyState: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 34))
                .foregroundColor(Color(hex: "B42318"))
            Text("没有找到匹配的岗位记录")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Color.primaryText)
            Text("可以换个地区、单位或专业关键词试试，或者先回首页新增一条记录。")
                .font(.system(size: 13))
                .foregroundColor(Color.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
    }
}
