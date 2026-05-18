//
//  JobExploreView.swift
//  JobPal
//
//  职位探索页面 - 智能匹配职位信息
//
//  重要说明：
//  - 排序完全由后端处理，前端只展示
//  - 匹配分数由后端计算并返回
//

import SwiftUI

struct JobExploreView: View {
    @EnvironmentObject var dataManager: DataManager
    @StateObject private var viewModel = JobExploreViewModel()
    @StateObject private var savedJobsService = SavedJobsService.shared
    @ObservedObject private var profileManager = UserProfileManager.shared
    @ObservedObject private var authService = AuthService.shared
    @State private var searchText = ""
    @State private var selectedJobId: Int?
    @State private var showingJobDetail = false
    @State private var showingSavedJobs = false
    @State private var showingJobIntentionEdit = false
    @State private var hasAppeared = false // 标记是否首次出现
    @FocusState private var isSearchFocused: Bool
    
    var body: some View {
        if dataManager.currentMode == .publicTrack {
            PublicTrackExploreView()
                .environmentObject(dataManager)
        } else {
        ZStack {
            Color.background
                .ignoresSafeArea(.all, edges: .bottom)
                .onTapGesture {
                    isSearchFocused = false
                    viewModel.clearSuggestionPanel()
                }
            
            VStack(spacing: 0) {
                // 搜索栏
                searchBar

                if !viewModel.searchSuggestions.isEmpty && !searchText.isEmpty {
                    suggestionPanel
                }

                if viewModel.hasSearchFeedback {
                    searchFeedbackPanel
                }
                
                // 求职意向区域
                jobIntentionSection
                
                // 职位列表或状态视图
                contentView
            }
            
            // 刷新成功提示
            if let message = viewModel.refreshSuccessMessage {
                VStack {
                    HStack {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                        Text(message)
                            .font(.system(size: 14))
                            .foregroundColor(Color.primaryText)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(Color.cardBackground)
                    .cornerRadius(8)
                    .shadow(color: Color.black.opacity(0.1), radius: 4, x: 0, y: 2)
                    .padding(.top, 60)
                    
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .animation(.spring(), value: viewModel.refreshSuccessMessage)
            }
        }
        .navigationBarHidden(true)
        .sheet(isPresented: $viewModel.showFilterSheet) {
            JobFilterSheet(viewModel: viewModel)
        }
        .sheet(isPresented: $showingJobIntentionEdit) {
            NavigationView {
                JobIntentionEditView()
            }
        }
        .background(
            Group {
                NavigationLink(
                    destination: Group {
                        if let jobId = selectedJobId {
                            JobListingDetailView(jobId: jobId)
                        }
                    },
                    isActive: $showingJobDetail
                ) {
                    EmptyView()
                }
                .hidden()
                
                NavigationLink(
                    destination: SavedJobsView(),
                    isActive: $showingSavedJobs
                ) {
                    EmptyView()
                }
                .hidden()
            }
        )
        .refreshOnLanguageChange()
        .onAppear {
            // 只在首次出现时加载，避免从详情页返回时重新加载导致滚动位置丢失
            guard !hasAppeared else { return }
            hasAppeared = true
            Task {
                await savedJobsService.refresh()
                if authService.isLoggedIn {
                    await profileManager.loadJobIntentionFromServer()
                }
            }
        }
        }
    }
    
    // MARK: - 搜索栏
    private var searchBar: some View {
        HStack(spacing: 12) {
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.gray)
                    .padding(.leading, 12)
                
                TextField("explore.search.placeholder".localized, text: $searchText)
                    .padding(.vertical, 12)
                    .focused($isSearchFocused)
                    .submitLabel(.search)
                    .onSubmit {
                        isSearchFocused = false
                        viewModel.clearSuggestionPanel()
                    }
                    .onChange(of: searchText) { newValue in
                        viewModel.search(keyword: newValue)
                    }
                
                if !searchText.isEmpty {
                    Button(action: {
                        searchText = ""
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.gray)
                    }
                    .padding(.trailing, 8)
                }
            }
            .background(Color.divider)
            .cornerRadius(10)
            
            savedButton
            filterButton
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
    
    private var suggestionPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(viewModel.searchSuggestions.prefix(8)) { suggestion in
                        Button(action: {
                            searchText = suggestion.text
                            isSearchFocused = false
                            viewModel.applySuggestion(suggestion)
                        }) {
                            HStack(spacing: 6) {
                                Image(systemName: iconName(for: suggestion.type))
                                    .font(.system(size: 11))
                                Text(suggestion.text)
                                    .font(.system(size: 12, weight: .medium))
                                    .lineLimit(1)
                            }
                            .foregroundColor(Color.primaryText)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(Color.secondaryBackground)
                            .cornerRadius(10)
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.bottom, 8)
    }

    private var searchFeedbackPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let feedback = viewModel.searchFeedbackMessage, !feedback.isEmpty {
                Text(feedback)
                    .font(.system(size: 12))
                    .foregroundColor(Color.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !viewModel.searchFeedbackChips.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(viewModel.searchFeedbackChips, id: \.self) { chip in
                            Text(chip)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(Color.primaryAccent)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.primaryAccent.opacity(0.1))
                                .cornerRadius(8)
                        }
                    }
                }
            }

            if let corrected = viewModel.correctedQuery, corrected != searchText, !corrected.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 11))
                    Text("纠错后按“\(corrected)”匹配")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundColor(Color(hex: "8E44AD"))
            }

            if let fallback = viewModel.fallbackReason, !fallback.isEmpty {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "arrow.triangle.branch")
                        .font(.system(size: 11))
                    Text(fallback)
                        .font(.system(size: 12))
                }
                .foregroundColor(Color(hex: "D35400"))
            }

            if let queryLogId = viewModel.queryLogId {
                Text("搜索日志 ID：#\(queryLogId)")
                    .font(.system(size: 11))
                    .foregroundColor(Color.tertiaryText)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private func iconName(for suggestionType: String) -> String {
        switch suggestionType.lowercased() {
        case "company": return "building.2"
        case "title": return "briefcase"
        case "skill": return "checkmark.seal"
        case "city": return "mappin.and.ellipse"
        case "correction": return "wand.and.stars"
        default: return "magnifyingglass"
        }
    }

    // MARK: - 收藏按钮
    private var savedButton: some View {
        Button(action: {
            showingSavedJobs = true
        }) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: savedJobsService.savedCount > 0 ? "heart.fill" : "heart")
                    .font(.system(size: 16))
                    .foregroundColor(Color.secondaryText)
                    .frame(width: 40, height: 40)
                    .background(Color.divider)
                    .cornerRadius(10)
                
                if savedJobsService.savedCount > 0 {
                    Text("\(min(savedJobsService.savedCount, 99))")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(minWidth: 14, minHeight: 14)
                        .background(Color.secondaryText)
                        .clipShape(Circle())
                        .offset(x: 4, y: -4)
                }
            }
        }
    }
    
    // MARK: - 求职意向区域
    private var jobIntentionSection: some View {
        Group {
            if profileManager.hasJobIntention, let intention = profileManager.jobIntention {
                jobIntentionCard(intention)
            } else {
                addJobIntentionPrompt
            }
        }
    }
    
    // MARK: - 求职意向卡片
    private func jobIntentionCard(_ intention: JobIntention) -> some View {
        Button(action: {
            showingJobIntentionEdit = true
        }) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(intention.position.isEmpty ? "未设置职位" : intention.position)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(Color.primaryText)
                        .lineLimit(1)
                    
                    Spacer()
                    
                    HStack(spacing: 4) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11))
                        Text("explore.smart.match".localized)
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundColor(Color.primaryAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.primaryAccent.opacity(0.1))
                    .cornerRadius(12)
                }
                
                HStack(spacing: 8) {
                    intentionTag(intention.experience.displayName, color: Color(hex: "FF2D55"))
                    intentionTag(intention.education.displayName, color: Color(hex: "007AFF"))
                    if intention.salaryRange.min > 0 || intention.salaryRange.max > 0 {
                        intentionTag(intention.salaryRange.displayText, color: Color(hex: "34C759"))
                    }
                    intentionTag(intention.jobType.displayName, color: Color(hex: "FF9500"))
                }
                
                if !intention.workCities.isEmpty {
                    HStack(spacing: 4) {
                        Image(systemName: "location.fill")
                            .font(.system(size: 11))
                            .foregroundColor(Color.secondaryText)
                        Text(formatCities(intention.workCities))
                            .font(.system(size: 13))
                            .foregroundColor(Color.secondaryText)
                            .lineLimit(1)
                    }
                }
            }
            .padding(14)
            .background(Color.secondaryBackground)
            .cornerRadius(12)
            .contentShape(Rectangle())
        }
        .buttonStyle(PlainButtonStyle())
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }
    
    private func formatCities(_ cities: [String]) -> String {
        if cities.count <= 3 {
            return cities.joined(separator: " · ")
        } else {
            return cities.prefix(3).joined(separator: " · ") + " 等\(cities.count)个城市"
        }
    }
    
    private func intentionTag(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.1))
            .cornerRadius(4)
    }
    
    // MARK: - 添加求职意向引导
    private var addJobIntentionPrompt: some View {
        Button(action: {
            showingJobIntentionEdit = true
        }) {
            HStack(spacing: 12) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 20))
                    .foregroundColor(Color.primaryAccent)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text("explore.add.intention.title".localized)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Color.primaryText)
                    Text("explore.add.intention.subtitle".localized)
                        .font(.system(size: 12))
                        .foregroundColor(Color.secondaryText)
                }
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(Color.tertiaryText)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.primaryAccent.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [5, 3]))
            )
            .background(Color.primaryAccent.opacity(0.03))
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle())
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }
    
    // MARK: - 筛选按钮
    private var filterButton: some View {
        Button(action: {
            viewModel.showFilterSheet = true
        }) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 18))
                    .foregroundColor(viewModel.isFilterActive ? .white : Color.primaryText)
                    .frame(width: 40, height: 40)
                    .background(viewModel.isFilterActive ? Color.primaryAccent : Color.divider)
                    .cornerRadius(10)
                
                if viewModel.activeFilterCount > 0 {
                    Text("\(viewModel.activeFilterCount)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 16, height: 16)
                        .background(Color.error)
                        .clipShape(Circle())
                        .offset(x: 4, y: -4)
                }
            }
        }
    }
    
    // MARK: - 内容视图
    @ViewBuilder
    private var contentView: some View {
        if viewModel.isLoading && viewModel.jobs.isEmpty {
            loadingView
        } else if let error = viewModel.errorMessage, viewModel.jobs.isEmpty {
            errorView(error)
        } else if viewModel.jobs.isEmpty {
            emptyView
        } else {
            jobListView
        }
    }
    
    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.2)
            Text("explore.loading".localized)
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    private func errorView(_ message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 48))
                .foregroundColor(Color.secondaryText)
            Text(message)
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)
                .multilineTextAlignment(.center)
            Button(action: {
                Task { await viewModel.refresh() }
            }) {
                Text("common.retry".localized)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 10)
                    .background(Color.primaryAccent)
                    .cornerRadius(20)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    private var emptyView: some View {
        VStack(spacing: 16) {
            Image(systemName: "briefcase")
                .font(.system(size: 48))
                .foregroundColor(Color.secondaryText)
            Text("explore.empty.title".localized)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(Color.primaryText)
            Text("explore.empty.subtitle".localized)
                .font(.system(size: 14))
                .foregroundColor(Color.secondaryText)
                .multilineTextAlignment(.center)
            if viewModel.isFilterActive {
                Button(action: {
                    viewModel.resetFilter()
                    searchText = ""
                    viewModel.clearSuggestionPanel()
                }) {
                    Text("explore.filter.reset".localized)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Color.primaryAccent)
                }
                .padding(.top, 8)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    // MARK: - 职位列表
    private var jobListView: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                // 职位列表（后端已排序，直接展示）
                ForEach(viewModel.jobs) { job in
                    // 检查是否需要显示"其他城市"分隔线
                    if viewModel.showOtherCityHint,
                       let index = viewModel.jobs.firstIndex(where: { $0.id == job.id }),
                       index > 0,
                       viewModel.jobs[index - 1].isTargetCityOrRemote,
                       !job.isTargetCityOrRemote {
                        otherCityDivider
                    }
                    
                    JobListingCard(job: job, showMatchScore: viewModel.hasJobIntention) {
                        selectedJobId = job.id
                        showingJobDetail = true
                    }
                    .onAppear {
                        // 加载更多
                        if let index = viewModel.jobs.firstIndex(where: { $0.id == job.id }),
                           index >= viewModel.jobs.count - 3 {
                            Task { await viewModel.loadMore() }
                        }
                    }
                }
                
                // 加载更多指示器
                if viewModel.isLoadingMore {
                    HStack {
                        ProgressView()
                        Text("explore.loading.more".localized)
                            .font(.system(size: 13))
                            .foregroundColor(Color.secondaryText)
                    }
                    .padding(.vertical, 16)
                } else if !viewModel.hasMorePages && !viewModel.jobs.isEmpty {
                    Text("explore.no.more.data".localized)
                        .font(.system(size: 13))
                        .foregroundColor(Color.tertiaryText)
                        .padding(.vertical, 16)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 100)
        }
        .refreshable {
            await viewModel.refresh()
        }
        .scrollDismissesKeyboard(.interactively)
        .onTapGesture {
            isSearchFocused = false
            viewModel.clearSuggestionPanel()
        }
    }
    
    // MARK: - 其他城市分隔线
    private var otherCityDivider: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Rectangle()
                    .fill(Color.divider)
                    .frame(height: 1)
                
                HStack(spacing: 6) {
                    Image(systemName: "mappin.circle.fill")
                        .font(.system(size: 12))
                        .foregroundColor(Color(hex: "3498DB"))
                    Text("其他城市推荐")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Color.secondaryText)
                }
                
                Rectangle()
                    .fill(Color.divider)
                    .frame(height: 1)
            }
            .padding(.vertical, 16)
        }
    }
}

// MARK: - Preview
struct JobExploreView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationView {
            JobExploreView()
        }
        .environmentObject(ThemeManager.shared)
    }
}
