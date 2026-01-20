//
//  JobExploreView.swift
//  JobPal
//
//  职位探索页面 - 智能匹配职位信息
//

import SwiftUI

struct JobExploreView: View {
    @StateObject private var viewModel = JobExploreViewModel()
    @StateObject private var savedJobsService = SavedJobsService.shared
    @ObservedObject private var profileManager = UserProfileManager.shared
    @ObservedObject private var authService = AuthService.shared
    @State private var searchText = ""
    @State private var selectedJobId: Int?
    @State private var showingJobDetail = false
    @State private var showingSavedJobs = false
    @State private var showingJobIntentionEdit = false
    @FocusState private var isSearchFocused: Bool  // 管理搜索框焦点状态
    
    var body: some View {
        ZStack {
            Color.background
                .ignoresSafeArea(.all, edges: .bottom)
                .onTapGesture {
                    isSearchFocused = false  // 点击背景关闭键盘
                }
            
            VStack(spacing: 0) {
                // 搜索栏
                searchBar
                
                // 求职意向区域（含智能匹配开关）
                jobIntentionSection
                
                // 快捷筛选标签
                quickFilterTags
                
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
                            .foregroundColor(.primaryText)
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
            // 进入发现页面时自动刷新收藏和求职意向
            Task {
                // 刷新收藏数据
                await savedJobsService.refresh()
                // 刷新求职意向
                if authService.isLoggedIn {
                    await profileManager.loadJobIntentionFromServer()
                }
            }
        }
    }
    
    // MARK: - 搜索栏
    private var searchBar: some View {
        HStack(spacing: 12) {
            // 搜索输入框
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.gray)
                    .padding(.leading, 12)
                
                TextField("explore.search.placeholder".localized, text: $searchText)
                    .padding(.vertical, 12)
                    .focused($isSearchFocused)
                    .submitLabel(.search)
                    .onSubmit {
                        isSearchFocused = false  // 点击搜索按钮时关闭键盘
                    }
                    .onChange(of: searchText) { newValue in
                        viewModel.search(keyword: newValue)
                    }
                
                if !searchText.isEmpty {
                    Button(action: {
                        // 只设置 searchText，onChange 会自动触发 search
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
            
            // 收藏按钮
            savedButton
            
            // 筛选按钮
            filterButton
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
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
                
                // 收藏数量角标（小圆点样式）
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
                // 已有求职意向 - 显示意向卡片
                jobIntentionCard(intention)
            } else {
                // 无求职意向 - 引导添加
                addJobIntentionPrompt
            }
        }
    }
    

    // MARK: - 求职意向卡片（智能匹配默认开启，不显示开关按钮）
    private func jobIntentionCard(_ intention: JobIntention) -> some View {
        Button(action: {
            showingJobIntentionEdit = true
        }) {
            VStack(alignment: .leading, spacing: 10) {
                // 第一行：职位名称 + 智能匹配标识
                HStack {
                    // 职位名称
                    Text(intention.position.isEmpty ? "未设置职位" : intention.position)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(Color.primaryText)
                        .lineLimit(1)
                    
                    Spacer()
                    
                    // 智能匹配标识（仅展示，不可点击）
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
                
                // 第二行：核心条件标签（经验、学历、薪资、工作类型）
                HStack(spacing: 8) {
                    // 工作经验
                    intentionTag(intention.experience.displayName, color: Color(hex: "FF2D55"))
                    
                    // 学历
                    intentionTag(intention.education.displayName, color: Color(hex: "007AFF"))
                    
                    // 薪资
                    if intention.salaryRange.min > 0 || intention.salaryRange.max > 0 {
                        intentionTag(intention.salaryRange.displayText, color: Color(hex: "34C759"))
                    }
                    
                    // 求职类型
                    intentionTag(intention.jobType.displayName, color: Color(hex: "FF9500"))
                }
                
                // 第三行：城市偏好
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
    
    // 格式化城市显示
    private func formatCities(_ cities: [String]) -> String {
        if cities.count <= 3 {
            return cities.joined(separator: " · ")
        } else {
            return cities.prefix(3).joined(separator: " · ") + " 等\(cities.count)个城市"
        }
    }
    
    // MARK: - 意向标签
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
                // 左侧图标
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 20))
                    .foregroundColor(Color.primaryAccent)
                
                // 引导文案
                VStack(alignment: .leading, spacing: 2) {
                    Text("explore.add.intention.title".localized)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Color.primaryText)
                    
                    Text("explore.add.intention.subtitle".localized)
                        .font(.system(size: 12))
                        .foregroundColor(Color.secondaryText)
                }
                
                Spacer()
                
                // 箭头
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
                
                // 筛选数量角标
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
    
    // MARK: - 快捷筛选标签（动态显示选中的筛选条件）
    private var quickFilterTags: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                // 如果有筛选条件，显示已选条件标签
                if hasActiveFilters {
                    // 来源筛选
                    if let source = viewModel.filter.source {
                        ActiveFilterTag(
                            title: sourceDisplayName(source),
                            color: Color(hex: "8E44AD")
                        ) {
                            viewModel.setSource(nil)
                        }
                    }
                    
                    // 城市筛选
                    if let city = viewModel.filter.city {
                        ActiveFilterTag(
                            title: city,
                            color: Color(hex: "3498DB")
                        ) {
                            viewModel.setCity(nil)
                        }
                    }
                    
                    // 薪资范围
                    if viewModel.filter.salaryMin != nil || viewModel.filter.salaryMax != nil {
                        ActiveFilterTag(
                            title: salaryRangeText,
                            color: Color(hex: "27AE60")
                        ) {
                            viewModel.filter.salaryMin = nil
                            viewModel.filter.salaryMax = nil
                            viewModel.applyFilter()
                        }
                    }
                    
                    // 远程/坐班
                    if let isRemote = viewModel.filter.isRemote {
                        ActiveFilterTag(
                            title: isRemote ? "远程办公" : "坐班",
                            color: Color(hex: "E67E22")
                        ) {
                            viewModel.filter.isRemote = nil
                            viewModel.applyFilter()
                        }
                    }
                    
                    // 发布时间
                    if viewModel.filter.days != 30 {
                        ActiveFilterTag(
                            title: "最近\(viewModel.filter.days)天",
                            color: Color(hex: "E74C3C")
                        ) {
                            viewModel.filter.days = 30
                            viewModel.applyFilter()
                        }
                    }
                } else {
                    // 没有筛选条件时，显示默认快捷选项
                    // 远程工作标签
                    QuickFilterTag(
                        title: "explore.filter.remote".localized,
                        icon: "house.fill",
                        isActive: false
                    ) {
                        viewModel.toggleRemote()
                    }
                    
                    // 默认城市快捷筛选
                    ForEach(["北京", "上海", "深圳", "杭州", "广州"], id: \.self) { city in
                        QuickFilterTag(
                            title: city,
                            isActive: false
                        ) {
                            viewModel.setCity(city)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
    }
    
    // MARK: - 是否有激活的筛选条件
    private var hasActiveFilters: Bool {
        viewModel.filter.source != nil ||
        viewModel.filter.city != nil ||
        viewModel.filter.salaryMin != nil ||
        viewModel.filter.salaryMax != nil ||
        viewModel.filter.isRemote != nil ||
        viewModel.filter.days != 30
    }
    
    // MARK: - 来源显示名称
    private func sourceDisplayName(_ source: String) -> String {
        switch source.lowercased() {
        case "eleduck": return "Eleduck"
        case "v2ex": return "V2EX"
        case "boss": return "Boss直聘"
        case "lagou": return "拉勾"
        default: return source.capitalized
        }
    }
    
    // MARK: - 薪资范围文本
    private var salaryRangeText: String {
        let min = viewModel.filter.salaryMin
        let max = viewModel.filter.salaryMax
        
        if let minVal = min, let maxVal = max {
            return "\(minVal/1000)K-\(maxVal/1000)K"
        } else if let minVal = min {
            return "\(minVal/1000)K+"
        } else if let maxVal = max {
            return "≤\(maxVal/1000)K"
        }
        return "薪资"
    }
    
    // MARK: - 内容视图
    @ViewBuilder
    private var contentView: some View {
        let isEmpty = viewModel.isUserSearching 
            ? (viewModel.searchResultJobs.isEmpty && viewModel.recommendedJobs.isEmpty)
            : viewModel.matchedJobs.isEmpty
        
        if viewModel.isLoading && isEmpty {
            loadingView
        } else if let error = viewModel.errorMessage, isEmpty {
            errorView(error)
        } else if isEmpty {
            emptyView
        } else {
            jobListView
        }
    }
    
    // MARK: - 加载视图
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
    
    // MARK: - 错误视图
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
                Task {
                    await viewModel.refresh()
                }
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
    
    // MARK: - 空状态视图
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
                // 搜索提示信息
                if let hintMessage = viewModel.searchHintMessage {
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle.fill")
                            .font(.system(size: 14))
                            .foregroundColor(Color(hex: "FF9500"))
                        
                        Text(hintMessage)
                            .font(.system(size: 13))
                            .foregroundColor(Color.secondaryText)
                        
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color(hex: "FF9500").opacity(0.1))
                    .cornerRadius(8)
                }
                
                if viewModel.isUserSearching {
                    // 搜索模式：显示搜索结果 + 推荐职位
                    
                    // 搜索结果职位卡片
                    ForEach(viewModel.searchResultJobs) { matchResult in
                        JobListingCardWithMatch(
                            job: matchResult.job,
                            matchResult: matchResult,
                            showMatchScore: viewModel.hasJobIntention
                        ) {
                            selectedJobId = matchResult.job.id
                            showingJobDetail = true
                        }
                    }
                    
                    // 推荐分隔线（当搜索结果少时显示）
                    if viewModel.showRecommendationDivider && !viewModel.recommendedJobs.isEmpty {
                        recommendationDivider
                    }
                    
                    // 推荐职位卡片
                    ForEach(viewModel.recommendedJobs) { matchResult in
                        JobListingCardWithMatch(
                            job: matchResult.job,
                            matchResult: matchResult,
                            showMatchScore: viewModel.hasJobIntention
                        ) {
                            selectedJobId = matchResult.job.id
                            showingJobDetail = true
                        }
                        .onAppear {
                            // 当显示到推荐列表倒数第3个时，触发加载更多
                            if let index = viewModel.recommendedJobs.firstIndex(where: { $0.id == matchResult.id }),
                               index >= viewModel.recommendedJobs.count - 3 {
                                Task {
                                    await viewModel.loadMoreRecommendations()
                                }
                            }
                        }
                    }
                } else {
                    // 非搜索模式：显示推荐职位列表
                    ForEach(viewModel.matchedJobs) { matchResult in
                        JobListingCardWithMatch(
                            job: matchResult.job,
                            matchResult: matchResult,
                            showMatchScore: viewModel.hasJobIntention
                        ) {
                            selectedJobId = matchResult.job.id
                            showingJobDetail = true
                        }
                        .onAppear {
                            if let index = viewModel.matchedJobs.firstIndex(where: { $0.id == matchResult.id }),
                               index >= viewModel.matchedJobs.count - 3 {
                                Task {
                                    await viewModel.loadMore()
                                }
                            }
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
                } else if !viewModel.hasMorePages && hasAnyJobs {
                    // 已加载所有数据的提示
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
        .scrollDismissesKeyboard(.interactively)  // 滚动时交互式关闭键盘
        .onTapGesture {
            isSearchFocused = false  // 点击列表区域也关闭键盘
        }
    }
    
    // MARK: - 是否有任何职位数据
    private var hasAnyJobs: Bool {
        if viewModel.isUserSearching {
            return !viewModel.searchResultJobs.isEmpty || !viewModel.recommendedJobs.isEmpty
        } else {
            return !viewModel.matchedJobs.isEmpty
        }
    }
    
    // MARK: - 推荐分隔线
    private var recommendationDivider: some View {
        VStack(spacing: 0) {
            // 分隔线
            HStack(spacing: 12) {
                Rectangle()
                    .fill(Color.divider)
                    .frame(height: 1)
                
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 12))
                        .foregroundColor(Color.primaryAccent)
                    
                    Text("给您推荐更多职位")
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

// MARK: - 带匹配度的职位卡片
struct JobListingCardWithMatch: View {
    let job: JobListingItem
    let matchResult: JobMatchResult
    let showMatchScore: Bool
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
                        // 薪资
                        Text(job.formattedSalary)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(Color.primaryAccent)
                        
                        // 匹配度标签
                        if showMatchScore && matchResult.matchScore > 0 {
                            matchScoreBadge
                        }
                    }
                }
                
                // 中间：标签区域
                HStack(spacing: 6) {
                    // 城市（带匹配状态）
                    if let cityText = job.formattedCity {
                        cityTag(cityText)
                    }
                    
                    // 远程标签
                    if job.isRemote {
                        TagView(text: "远程", style: .highlight)
                    }
                    
                    // 技能标签（最多显示2个）
                    if let tags = job.tags {
                        ForEach(tags.prefix(2), id: \.self) { tag in
                            // 高亮匹配的关键词
                            if showMatchScore && matchResult.matchDetails.positionKeywords.contains(where: { 
                                tag.lowercased().contains($0.lowercased()) || $0.lowercased().contains(tag.lowercased())
                            }) {
                                TagView(text: tag, style: .primary)
                            } else {
                                TagView(text: tag, style: .secondary)
                            }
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
    
    // MARK: - 城市标签（精致样式）
    @ViewBuilder
    private func cityTag(_ city: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: "mappin.circle.fill")
                .font(.system(size: 10))
            Text(city)
                .font(.system(size: 11, weight: .medium))
        }
        .foregroundColor(Color(hex: "5B7FA3"))
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color(hex: "5B7FA3").opacity(0.1))
        .cornerRadius(10)
    }
    
    // MARK: - 匹配度标签
    private var matchScoreBadge: some View {
        HStack(spacing: 3) {
            Image(systemName: matchScoreIcon)
                .font(.system(size: 9))
            Text(matchResult.matchLevel.displayName)
                .font(.system(size: 10, weight: .medium))
        }
        .foregroundColor(Color(hex: matchResult.matchLevel.color))
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(Color(hex: matchResult.matchLevel.color).opacity(0.1))
        .cornerRadius(6)
    }
    
    private var matchScoreIcon: String {
        switch matchResult.matchLevel {
        case .excellent: return "star.fill"
        case .good: return "hand.thumbsup.fill"
        case .fair: return "equal.circle.fill"
        case .low: return "arrow.down.circle.fill"
        }
    }
}

// MARK: - 快捷筛选标签组件
struct QuickFilterTag: View {
    let title: String
    var icon: String? = nil
    let isActive: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon = icon {
                    Image(systemName: icon)
                        .font(.system(size: 12))
                }
                Text(title)
                    .font(.system(size: 13))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(isActive ? Color.primaryAccent : Color.secondaryBackground)
            .foregroundColor(isActive ? .white : Color.primaryText)
            .cornerRadius(16)
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(isActive ? Color.clear : Color.divider, lineWidth: 1)
            )
        }
    }
}

// MARK: - 已选筛选条件标签（带删除按钮）
struct ActiveFilterTag: View {
    let title: String
    let color: Color
    let onRemove: () -> Void
    
    var body: some View {
        Button(action: onRemove) {
            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .medium))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(color.opacity(0.15))
            .foregroundColor(color)
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(color.opacity(0.3), lineWidth: 1)
            )
            .cornerRadius(14)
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
