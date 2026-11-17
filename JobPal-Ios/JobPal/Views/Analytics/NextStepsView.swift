//
//  NextStepsView.swift
//  JobPal
//
//  下一步行动建议模块
//

import SwiftUI

struct NextStepsView: View {
    @EnvironmentObject private var dataManager: DataManager
    @State private var showingCalendar = false
    @State private var showingResumes = false
    let stat: JobStat
    @Binding var showAddJobView: Bool
    @Binding var selectedTab: Int
    
    private var actions: [ActionType] {
        var result: [ActionType] = []
        
        // 情况一：申请少
        if stat.isWeeklyApplyInsufficient {
            result.append(.addApplication)
        }
        
        // 情况二：面试推进慢
        if stat.isInterviewProgressSlow {
            result.append(.reviewInterview)
        }
        
        // 情况三：回复率低
        if stat.isResponseRateLow {
            result.append(.checkResume)
        }
        
        // 情况四：有愿望清单但没申请
        if stat.wishlistCount > 0 && stat.appliedCount == 0 {
            result.append(.viewWishlist)
        }
        
        // 如果没有特定建议，默认显示添加申请
        if result.isEmpty {
            result.append(.addApplication)
        }
        
        // 最多显示3个
        return Array(result.prefix(3))
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // 标题
            HStack {
                Image(systemName: "arrow.right.circle.fill")
                    .font(.system(size: 18))
                    .foregroundColor(Color(hex: "34C759"))
                
                Text("analytics.nextsteps.title".localized)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Color.primaryText)
                
                Spacer()
            }
            
            // 行动按钮
            VStack(spacing: 12) {
                ForEach(actions) { action in
                    AnalyticsActionButton(action: action) {
                        handleAction(action)
                    }
                }
            }
        }
        .padding(16)
        .background(Color.secondaryBackground)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 4, x: 0, y: 2)
        .fullScreenCover(isPresented: $showingCalendar) {
            CalendarView().environmentObject(dataManager)
        }
        .sheet(isPresented: $showingResumes) {
            NavigationView {
                ResumeManagementView()
                    .environmentObject(dataManager)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("common.cancel".localized) { showingResumes = false }
                        }
                    }
            }
        }
    }
    
    private func handleAction(_ action: ActionType) {
        switch action {
        case .addApplication:
            showAddJobView = true
        case .reviewInterview:
            showingCalendar = true
        case .checkResume:
            showingResumes = true
        case .viewWishlist:
            selectedTab = 0 // 切换到首页
        }
    }
}

// MARK: - 行动按钮
struct AnalyticsActionButton: View {
    let action: ActionType
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                // 图标
                ZStack {
                    Circle()
                        .fill(Color(hex: action.color).opacity(0.15))
                        .frame(width: 40, height: 40)
                    
                    Image(systemName: action.icon)
                        .font(.system(size: 16))
                        .foregroundColor(Color(hex: action.color))
                }
                
                // 文字
                Text(actionTitle)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(Color.primaryText)
                
                Spacer()
                
                // 箭头
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Color.secondaryText)
            }
            .padding(12)
            .background(Color.tertiaryBackground)
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle())
    }
    
    private var actionTitle: String {
        switch action {
        case .addApplication:
            return "analytics.action.add.application".localized
        case .reviewInterview:
            return "analytics.action.review.interview".localized
        case .checkResume:
            return "analytics.action.check.resume".localized
        case .viewWishlist:
            return "analytics.action.view.wishlist".localized
        }
    }
}
