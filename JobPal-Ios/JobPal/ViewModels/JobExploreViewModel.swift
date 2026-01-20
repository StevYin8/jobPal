//
//  JobExploreViewModel.swift
//  JobPal
//
//  职位探索页面 ViewModel - 支持智能匹配算法
//

import Foundation
import Combine

@MainActor
class JobExploreViewModel: ObservableObject {
    // MARK: - Published Properties
    @Published var jobs: [JobListingItem] = []
    @Published var matchedJobs: [JobMatchResult] = []  // 匹配后的职位列表
    @Published var isLoading = false
    @Published var isLoadingMore = false
    @Published var errorMessage: String?
    @Published var filter = JobSearchFilter()
    @Published var showFilterSheet = false
    @Published var refreshSuccessMessage: String?  // 刷新成功提示
    
    // 分页
    @Published var currentPage = 1
    @Published var totalCount = 0
    @Published var hasMorePages = true
    
    // 相关度阈值
    private let minRelevanceScore: Double = 30.0  // 最低相关度分数
    
    // 搜索结果提示
    @Published var searchHintMessage: String?  // 搜索提示信息（如：未找到符合城市要求的职位）
    
    // 搜索结果与推荐分离
    @Published var searchResultJobs: [JobMatchResult] = []     // 搜索结果职位
    @Published var recommendedJobs: [JobMatchResult] = []      // 推荐的更多职位
    @Published var showRecommendationDivider: Bool = false     // 是否显示推荐分隔线
    private let minSearchResultsForNoRecommendation = 10       // 搜索结果少于此数量时显示推荐
    
    // 筛选选项
    @Published var availableCities: [String] = []
    @Published var availableSources: [String] = []
    
    // 智能匹配相关
    @Published var isSmartMatchEnabled = true  // 是否启用智能匹配
    @Published var currentBatchIndex = 0       // 当前批次索引
    @Published var viewedJobIds: Set<Int> = [] // 已查看的职位ID
    @Published var isRefreshingBatch = false   // 是否正在换一批
    
    // 搜索防抖
    private var searchTask: Task<Void, Never>?
    
    private let service = JobListingService.shared
    private let matchingService = JobMatchingService.shared
    private let profileManager = UserProfileManager.shared
    private let pageSize = 20
    private let batchSize = 20  // 每批显示数量
    
    // 缓存所有加载的职位用于换一批
    private var allLoadedJobs: [JobListingItem] = []
    private var cancellables = Set<AnyCancellable>()
    
    // MARK: - Computed Properties
    var activeFilterCount: Int {
        var count = 0
        if filter.city != nil { count += 1 }
        if filter.source != nil { count += 1 }
        if filter.salaryMin != nil || filter.salaryMax != nil { count += 1 }
        if filter.isRemote == true { count += 1 }
        return count
    }
    
    var isFilterActive: Bool {
        activeFilterCount > 0
    }
    
    /// 是否有求职意向
    var hasJobIntention: Bool {
        profileManager.hasJobIntention
    }
    
    /// 当前求职意向
    var currentIntention: JobIntention? {
        profileManager.jobIntention
    }
    
    /// 是否可以换一批
    var canRefreshBatch: Bool {
        // 智能匹配模式下，只要有求职意向就可以换一批（会从后端获取新数据）
        if isSmartMatchEnabled && hasJobIntention {
            return true
        }
        
        // 非智能匹配模式，检查是否有未展示的职位或可以加载更多
        let remainingJobs = allLoadedJobs.filter { !viewedJobIds.contains($0.id) }
        return remainingJobs.count >= batchSize / 2 || hasMorePages
    }
    
    // MARK: - Initialization
    init() {
        // 监听求职意向变化
        profileManager.$jobIntention
            .dropFirst()
            .sink { [weak self] _ in
                Task { @MainActor in
                    self?.onJobIntentionChanged()
                }
            }
            .store(in: &cancellables)
        
        Task {
            await loadInitialData()
        }
    }
    
    // MARK: - Public Methods
    
    /// 加载初始数据
    func loadInitialData() async {
        isLoading = true
        errorMessage = nil
        
        // 重置状态
        viewedJobIds.removeAll()
        currentBatchIndex = 0
        allLoadedJobs.removeAll()
        
        // 重置搜索相关状态
        searchResultJobs = []
        recommendedJobs = []
        showRecommendationDivider = false
        searchHintMessage = nil
        
        // 并行加载筛选选项和职位列表
        async let citiesTask: () = loadCities()
        async let sourcesTask: () = loadSources()
        async let jobsTask: () = loadJobs(reset: true)
        
        _ = await (citiesTask, sourcesTask, jobsTask)
        
        isLoading = false
    }
    
    /// 刷新数据（下拉刷新）
    func refresh() async {
        // 下拉刷新时，基于用户求职意向获取新的相关数据
        // 并打乱高相关度职位的顺序，让用户感觉到刷新
        await refreshWithNewData()
        
        // 打乱显示顺序，增加新鲜感
        shuffleHighRelevanceJobs()
        
        // 显示刷新成功提示
        if !matchedJobs.isEmpty {
            refreshSuccessMessage = "已为您推荐 \(matchedJobs.count) 个相关职位"
            // 3秒后自动隐藏提示
            Task {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                refreshSuccessMessage = nil
            }
        }
    }
    
    /// 换一批职位
    func refreshBatch() async {
        guard !isRefreshingBatch else { return }
        
        isRefreshingBatch = true
        currentBatchIndex += 1
        
        // 记录当前已展示的职位ID
        for result in matchedJobs {
            viewedJobIds.insert(result.id)
        }
        
        // 从后端获取新的数据（排除已查看的）
        await loadNewBatch()
        
        // 打乱显示顺序，增加新鲜感
        shuffleHighRelevanceJobs()
        
        isRefreshingBatch = false
    }
    
    /// 从后端加载新的一批数据（排除已查看的职位）
    private func loadNewBatch() async {
        do {
            // 构建筛选条件
            var batchFilter = filter
            
            // 使用求职意向作为推荐条件
            if let intention = currentIntention, intention.hasAnyContent {
                // 如果用户没有搜索，使用求职意向的岗位
                if !isUserSearching && !intention.position.isEmpty {
                    batchFilter.keyword = intention.position
                }
                // 使用求职意向的城市筛选（如果当前没有提示消息）
                if searchHintMessage == nil && !intention.workCities.isEmpty && filter.city == nil {
                    batchFilter.city = intention.workCities.first
                }
            }
            
            // 获取新数据，排除已查看的职位
            let response = try await service.fetchJobs(
                filter: batchFilter,
                page: 1,
                pageSize: batchSize * 2,  // 多加载一些以便筛选
                excludeIds: Array(viewedJobIds)
            )
            
            // 如果获取到新数据
            if !response.items.isEmpty {
                // 添加到缓存
                let newJobs = response.items.filter { job in
                    !allLoadedJobs.contains(where: { $0.id == job.id })
                }
                allLoadedJobs.append(contentsOf: newJobs)
                
                // 更新总数和分页状态
                totalCount = response.total
                hasMorePages = allLoadedJobs.count < totalCount
                
                // 重新计算匹配
                updateMatchedJobs()
            } else {
                // 没有更多新数据了
                if hasMorePages {
                    // 尝试加载下一页
                    currentPage += 1
                    await loadMoreForBatch()
                } else {
                    // 真的没有更多数据了，重置已查看列表
                    viewedJobIds.removeAll()
                    currentBatchIndex = 0
                    updateMatchedJobs()
                }
            }
        } catch {
            print("加载新批次数据失败: \(error.localizedDescription)")
            errorMessage = error.localizedDescription
        }
    }
    
    /// 刷新获取全新数据
    private func refreshWithNewData() async {
        isLoading = true
        errorMessage = nil
        searchHintMessage = nil
        
        // 不记录已查看的职位，让用户可以重新看到之前的高相关度职位
        // 但会打乱顺序，给用户新鲜感
        
        do {
            // 构建筛选条件
            var refreshFilter = filter
            
            // 使用求职意向作为推荐条件
            if let intention = currentIntention, intention.hasAnyContent {
                // 如果用户没有搜索，使用求职意向的岗位
                if !isUserSearching && !intention.position.isEmpty {
                    refreshFilter.keyword = intention.position
                }
                // 使用求职意向的城市筛选
                if !intention.workCities.isEmpty && filter.city == nil {
                    refreshFilter.city = intention.workCities.first
                }
            }
            
            // 重新获取数据（不排除任何职位，让高相关度职位可以重复出现）
            let response = try await service.fetchJobs(
                filter: refreshFilter,
                page: 1,
                pageSize: pageSize * 3,
                excludeIds: []  // 不排除，允许重复显示高相关度职位
            )
            
            if !response.items.isEmpty {
                // 替换缓存数据
                allLoadedJobs = response.items
                jobs = response.items
                
                totalCount = response.total
                hasMorePages = allLoadedJobs.count < totalCount
                
                // 重新计算匹配
                updateMatchedJobs()
            } else {
                errorMessage = "暂无相关职位"
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        
        isLoading = false
    }
    
    /// 加载更多推荐职位（搜索模式下使用）
    func loadMoreRecommendations() async {
        guard !isLoadingMore else { return }
        guard isUserSearching else { return }
        
        isLoadingMore = true
        
        do {
            // 获取已显示的所有职位ID
            let excludeIds = (searchResultJobs + recommendedJobs).map { $0.id }
            
            // 构建推荐筛选条件
            var recommendFilter = JobSearchFilter()
            recommendFilter.days = filter.days
            
            if let intention = currentIntention, intention.hasAnyContent {
                if !intention.position.isEmpty {
                    recommendFilter.keyword = intention.position
                }
                // 不限制城市，推荐更多职位
            }
            
            let response = try await service.fetchJobs(
                filter: recommendFilter,
                page: 1,
                pageSize: pageSize,
                excludeIds: excludeIds
            )
            
            if !response.items.isEmpty {
                let newMatched = matchingService.matchJobs(response.items, with: currentIntention)
                recommendedJobs.append(contentsOf: newMatched)
                hasMorePages = true
            } else {
                // 尝试不带任何条件加载更多
                let fallbackResponse = try await service.fetchJobs(
                    filter: JobSearchFilter(),
                    page: 1,
                    pageSize: pageSize,
                    excludeIds: excludeIds
                )
                
                if !fallbackResponse.items.isEmpty {
                    let fallbackMatched = matchingService.matchJobs(fallbackResponse.items, with: currentIntention)
                    recommendedJobs.append(contentsOf: fallbackMatched)
                    hasMorePages = true
                } else {
                    hasMorePages = false
                }
            }
        } catch {
            print("加载更多推荐失败: \(error.localizedDescription)")
        }
        
        isLoadingMore = false
    }
    
    /// 加载更多
    func loadMore() async {
        guard !isLoadingMore else { return }
        
        // 如果没有更多页面了，尝试放宽筛选条件继续推荐
        if !hasMorePages {
            await loadMoreWithRelaxedFilter()
            return
        }
        
        isLoadingMore = true
        currentPage += 1
        
        do {
            // 构建筛选条件
            var loadMoreFilter = filter
            
            // 使用求职意向作为推荐条件
            if let intention = currentIntention, intention.hasAnyContent {
                // 如果用户没有搜索，使用求职意向的岗位
                if !isUserSearching && !intention.position.isEmpty {
                    loadMoreFilter.keyword = intention.position
                }
                // 使用求职意向的城市筛选（如果当前没有提示消息，说明城市筛选是有效的）
                if searchHintMessage == nil && !intention.workCities.isEmpty && filter.city == nil {
                    loadMoreFilter.city = intention.workCities.first
                }
            }
            
            // 获取已展示的职位ID列表，用于去重
            let displayedIds = matchedJobs.map { $0.id }
            
            let response = try await service.fetchJobs(
                filter: loadMoreFilter,
                page: currentPage,
                pageSize: pageSize,
                excludeIds: displayedIds  // 排除已展示的职位，避免重复
            )
            
            // 添加到缓存（去重）
            let newJobs = response.items.filter { job in
                !allLoadedJobs.contains(where: { $0.id == job.id })
            }
            
            if !newJobs.isEmpty {
                allLoadedJobs.append(contentsOf: newJobs)
                jobs.append(contentsOf: newJobs)
                
                totalCount = response.total
                hasMorePages = allLoadedJobs.count < totalCount
                
                // 重新计算匹配并追加到现有列表
                appendMatchedJobs(from: newJobs)
            } else {
                // 如果没有新数据，标记为没有更多
                hasMorePages = false
            }
        } catch {
            currentPage -= 1
            errorMessage = error.localizedDescription
        }
        
        isLoadingMore = false
    }
    
    /// 追加新匹配的职位到列表（用于无限滚动）
    private func appendMatchedJobs(from newJobs: [JobListingItem]) {
        // 计算匹配分数并追加所有职位，不过滤
        let newMatched = matchingService.matchJobs(newJobs, with: currentIntention)
        matchedJobs.append(contentsOf: newMatched)
    }
    
    /// 当没有更多数据时，放宽筛选条件继续推荐
    private func loadMoreWithRelaxedFilter() async {
        guard !isLoadingMore else { return }
        
        isLoadingMore = true
        
        do {
            // 构建放宽的筛选条件
            var relaxedFilter = filter
            
            // 放宽筛选：移除城市限制，使用求职意向的关键词
            if !isUserSearching {
                if let intention = currentIntention, intention.hasAnyContent {
                    // 使用求职意向的岗位作为关键词
                    if !intention.position.isEmpty {
                        relaxedFilter.keyword = intention.position
                    }
                }
            }
            // 移除城市限制，推荐更多相关职位
            relaxedFilter.city = nil
            
            // 如果放宽了城市筛选，显示提示
            if searchHintMessage == nil && filter.city == nil {
                if let intention = currentIntention, !intention.workCities.isEmpty {
                    searchHintMessage = "已为您推荐更多城市的相关职位"
                }
            }
            
            // 获取已展示的职位ID列表，用于去重
            let displayedIds = matchedJobs.map { $0.id }
            
            let response = try await service.fetchJobs(
                filter: relaxedFilter,
                page: 1,
                pageSize: pageSize,
                excludeIds: displayedIds
            )
            
            if !response.items.isEmpty {
                // 添加到缓存（去重）
                let newJobs = response.items.filter { job in
                    !allLoadedJobs.contains(where: { $0.id == job.id })
                }
                
                if !newJobs.isEmpty {
                    allLoadedJobs.append(contentsOf: newJobs)
                    jobs.append(contentsOf: newJobs)
                    
                    // 重新启用分页（因为有新数据了）
                    hasMorePages = true
                    currentPage = 1
                    
                    // 追加新匹配的职位
                    appendMatchedJobs(from: newJobs)
                } else {
                    hasMorePages = false
                }
            } else {
                // 真的没有更多数据了
                hasMorePages = false
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        
        isLoadingMore = false
    }
    
    /// 搜索（带防抖）
    func search(keyword: String) {
        // 取消之前的搜索任务
        searchTask?.cancel()
        
        // 如果关键词为空，相当于清空搜索，恢复到初始推荐状态
        if keyword.isEmpty {
            filter.keyword = ""
            searchHintMessage = nil
            
            // 调用完整的 loadInitialData()，与第一次进入页面一致
            searchTask = Task {
                await loadInitialData()
            }
        } else {
            // 用户正在搜索，设置关键词并防抖
            filter.keyword = keyword
            
            searchTask = Task {
                try? await Task.sleep(nanoseconds: 300_000_000)
                
                if !Task.isCancelled {
                    await loadJobsWithRecommendation(reset: true)
                }
            }
        }
    }
    
    /// 应用筛选
    func applyFilter() {
        Task {
            await loadJobs(reset: true)
        }
    }
    
    /// 重置筛选
    func resetFilter() {
        filter.reset()
        Task {
            await loadJobs(reset: true)
        }
    }
    
    /// 切换远程筛选
    func toggleRemote() {
        if filter.isRemote == true {
            filter.isRemote = nil
        } else {
            filter.isRemote = true
        }
        Task {
            await loadJobs(reset: true)
        }
    }
    
    /// 设置城市筛选
    func setCity(_ city: String?) {
        filter.city = city
        Task {
            await loadJobs(reset: true)
        }
    }
    
    /// 设置来源筛选
    func setSource(_ source: String?) {
        filter.source = source
        Task {
            await loadJobs(reset: true)
        }
    }
    
    /// 切换智能匹配
    func toggleSmartMatch() {
        isSmartMatchEnabled.toggle()
        updateMatchedJobs()
    }

    
    /// 打乱高相关度职位的顺序
    /// 对于相关度相近的职位（分数差距 <= 10），随机打乱顺序
    /// 这样每次刷新都会有不同的展示顺序，增加新鲜感
    private func shuffleHighRelevanceJobs() {
        guard !matchedJobs.isEmpty else { return }
        
        // 按相关度分组（每10分一组）
        var groups: [[JobMatchResult]] = []
        var currentGroup: [JobMatchResult] = []
        var lastScore: Double = matchedJobs[0].matchScore
        
        for job in matchedJobs {
            // 如果分数差距超过10分，开始新的一组
            if abs(job.matchScore - lastScore) > 10 {
                if !currentGroup.isEmpty {
                    groups.append(currentGroup)
                }
                currentGroup = [job]
                lastScore = job.matchScore
            } else {
                currentGroup.append(job)
            }
        }
        
        // 添加最后一组
        if !currentGroup.isEmpty {
            groups.append(currentGroup)
        }
        
        // 打乱每组内的顺序
        var shuffledJobs: [JobMatchResult] = []
        for group in groups {
            shuffledJobs.append(contentsOf: group.shuffled())
        }
        
        // 更新显示列表
        matchedJobs = shuffledJobs
    }
    
    // MARK: - Private Methods
    
    /// 求职意向变化时的处理
    private func onJobIntentionChanged() {
        // 重新计算匹配
        updateMatchedJobs()
    }
    
    /// 更新匹配后的职位列表
    private func updateMatchedJobs() {
        // 确保有数据
        guard !allLoadedJobs.isEmpty else {
            matchedJobs = []
            return
        }
        
        // 始终计算匹配分数，无论是否搜索
        // 匹配度用于显示，帮助用户判断职位相关性
        let allMatched = matchingService.matchJobs(allLoadedJobs, with: currentIntention)
        
        // 按匹配度排序，但不过滤任何职位
        // 让用户看到更多选择，避免"没有数据"的空虚感
        matchedJobs = allMatched.sorted { $0.matchScore > $1.matchScore }
    }
    
    /// 用户是否正在主动搜索（有输入关键词）
    var isUserSearching: Bool {
        !filter.keyword.isEmpty
    }
    
    /// 带推荐的搜索加载（当搜索结果少时自动补充推荐职位）
    private func loadJobsWithRecommendation(reset: Bool) async {
        if reset {
            currentPage = 1
            hasMorePages = true
            viewedJobIds.removeAll()
            currentBatchIndex = 0
            allLoadedJobs.removeAll()
            searchHintMessage = nil
            searchResultJobs = []
            recommendedJobs = []
            showRecommendationDivider = false
        }
        
        isLoading = true
        errorMessage = nil
        
        do {
            // 第一步：加载搜索结果
            let searchResponse = try await service.fetchJobs(
                filter: filter,
                page: 1,
                pageSize: pageSize * 2,
                excludeIds: []
            )
            
            let searchItems = searchResponse.items
            allLoadedJobs = searchItems
            jobs = searchItems
            totalCount = searchResponse.total
            
            // 计算搜索结果的匹配度
            let searchMatched = matchingService.matchJobs(searchItems, with: currentIntention)
            searchResultJobs = searchMatched.sorted { $0.matchScore > $1.matchScore }
            
            // 第二步：判断是否需要补充推荐
            if searchItems.count < minSearchResultsForNoRecommendation {
                // 搜索结果较少，加载推荐职位
                await loadRecommendedJobs(excludeIds: searchItems.map { $0.id })
            } else {
                // 搜索结果足够，不需要推荐
                recommendedJobs = []
                showRecommendationDivider = false
                hasMorePages = allLoadedJobs.count < totalCount
            }
            
            // 合并显示列表
            updateCombinedMatchedJobs()
            
        } catch {
            errorMessage = error.localizedDescription
        }
        
        isLoading = false
    }
    
    /// 加载推荐职位（基于求职意向）
    private func loadRecommendedJobs(excludeIds: [Int]) async {
        do {
            // 构建推荐筛选条件（基于求职意向）
            var recommendFilter = JobSearchFilter()
            recommendFilter.days = filter.days
            
            if let intention = currentIntention, intention.hasAnyContent {
                if !intention.position.isEmpty {
                    recommendFilter.keyword = intention.position
                }
                if !intention.workCities.isEmpty {
                    recommendFilter.city = intention.workCities.first
                }
            }
            
            // 获取推荐职位（排除已有的搜索结果）
            let recommendResponse = try await service.fetchJobs(
                filter: recommendFilter,
                page: 1,
                pageSize: pageSize * 2,
                excludeIds: excludeIds
            )
            
            if !recommendResponse.items.isEmpty {
                // 如果基于求职意向有推荐，显示分隔线
                showRecommendationDivider = true
                
                let recommendMatched = matchingService.matchJobs(recommendResponse.items, with: currentIntention)
                // 推荐职位不过滤相关度，全部显示，让用户有更多选择
                recommendedJobs = recommendMatched.sorted { $0.matchScore > $1.matchScore }
                
                // 标记还有更多数据可加载
                hasMorePages = true
            } else {
                // 如果求职意向推荐没有结果，尝试加载热门职位
                await loadFallbackRecommendations(excludeIds: excludeIds)
            }
        } catch {
            print("加载推荐职位失败: \(error.localizedDescription)")
            // 即使失败也尝试加载备用推荐
            await loadFallbackRecommendations(excludeIds: excludeIds)
        }
    }
    
    /// 加载备用推荐（热门职位，不带任何筛选）
    private func loadFallbackRecommendations(excludeIds: [Int]) async {
        do {
            var fallbackFilter = JobSearchFilter()
            fallbackFilter.days = 30
            
            let fallbackResponse = try await service.fetchJobs(
                filter: fallbackFilter,
                page: 1,
                pageSize: pageSize * 2,
                excludeIds: excludeIds
            )
            
            if !fallbackResponse.items.isEmpty {
                showRecommendationDivider = true
                
                let fallbackMatched = matchingService.matchJobs(fallbackResponse.items, with: currentIntention)
                recommendedJobs = fallbackMatched
                hasMorePages = true
            } else {
                showRecommendationDivider = false
                recommendedJobs = []
                hasMorePages = false
            }
        } catch {
            print("加载备用推荐失败: \(error.localizedDescription)")
            showRecommendationDivider = false
            recommendedJobs = []
        }
    }
    
    /// 合并搜索结果和推荐职位到显示列表
    private func updateCombinedMatchedJobs() {
        if isUserSearching {
            // 搜索模式：先显示搜索结果，再显示推荐
            matchedJobs = searchResultJobs + recommendedJobs
        } else {
            // 非搜索模式：直接使用 updateMatchedJobs 的逻辑
            updateMatchedJobs()
        }
    }
    
    private func loadJobs(reset: Bool) async {
        if reset {
            currentPage = 1
            hasMorePages = true
            viewedJobIds.removeAll()
            currentBatchIndex = 0
            allLoadedJobs.removeAll()
            searchHintMessage = nil  // 清除搜索提示
            // 重置搜索相关状态
            searchResultJobs = []
            recommendedJobs = []
            showRecommendationDivider = false
        }
        
        do {
            // 构建筛选条件
            var loadFilter = filter
            var usedIntentionCity: String? = nil  // 记录使用的求职意向城市
            
            // 关键逻辑：
            // 1. 如果用户正在搜索（有关键词），添加城市筛选（基于求职意向）
            // 2. 如果用户没有搜索，则使用求职意向作为推荐条件（岗位+城市）
            if isUserSearching {
                // 用户主动搜索，添加城市筛选
                if let intention = currentIntention, intention.hasAnyContent {
                    if !intention.workCities.isEmpty && filter.city == nil {
                        loadFilter.city = intention.workCities.first
                        usedIntentionCity = intention.workCities.first
                    }
                }
            } else {
                // 用户没有搜索，使用求职意向作为推荐（类似初次进入）
                if let intention = currentIntention, intention.hasAnyContent {
                    // 使用求职意向的岗位作为关键词推荐
                    if !intention.position.isEmpty {
                        loadFilter.keyword = intention.position
                    }
                    // 使用求职意向的城市筛选
                    if !intention.workCities.isEmpty && filter.city == nil {
                        loadFilter.city = intention.workCities.first
                        usedIntentionCity = intention.workCities.first
                    }
                }
            }
            
            let response = try await service.fetchJobs(
                filter: loadFilter,
                page: currentPage,
                pageSize: pageSize * 3,  // 加载更多数据用于换一批
                excludeIds: []
            )
            
            // 最小推荐数量阈值
            let minRecommendCount = 10
            
            // 收集所有职位
            var collectedJobs: [JobListingItem] = response.items
            var collectedTotal = response.total
            
            // 如果结果为空或很少，且使用了求职意向的城市筛选，尝试放宽城市筛选
            if collectedJobs.count < minRecommendCount && usedIntentionCity != nil {
                // 记录原始结果数量，用于判断是否显示提示
                let originalCount = collectedJobs.count
                
                // 移除城市筛选，重新搜索
                var relaxedFilter = loadFilter
                relaxedFilter.city = nil  // 移除城市限制
                
                let relaxedResponse = try await service.fetchJobs(
                    filter: relaxedFilter,
                    page: 1,
                    pageSize: pageSize * 3,
                    excludeIds: collectedJobs.map { $0.id }  // 排除已有的
                )
                
                if !relaxedResponse.items.isEmpty {
                    // 有补充结果，显示提示
                    // 关键修改：只要原始结果很少（< minRecommendCount）就显示提示
                    let positionText = loadFilter.keyword ?? currentIntention?.position ?? ""
                    let cityText = usedIntentionCity ?? ""
                    
                    if originalCount == 0 {
                        // 完全没有该城市的结果
                        if !positionText.isEmpty {
                            searchHintMessage = "未找到\(cityText)的\(positionText)职位，为您推荐其他城市的职位"
                        } else {
                            searchHintMessage = "未找到\(cityText)的相关职位，为您推荐其他城市的职位"
                        }
                    } else {
                        // 有一些结果但很少，也显示提示
                        if !positionText.isEmpty {
                            searchHintMessage = "\(cityText)的\(positionText)职位较少，同时为您推荐其他城市的职位"
                        } else {
                            searchHintMessage = "\(cityText)的相关职位较少，同时为您推荐其他城市的职位"
                        }
                    }
                    
                    // 追加到收集的职位中
                    collectedJobs.append(contentsOf: relaxedResponse.items)
                    collectedTotal = max(collectedTotal, relaxedResponse.total)
                }
            }
            
            // 如果结果仍然很少，继续加载热门职位补充
            if collectedJobs.count < minRecommendCount {
                var noFilterRequest = JobSearchFilter()
                noFilterRequest.days = filter.days
                
                let fallbackResponse = try await service.fetchJobs(
                    filter: noFilterRequest,
                    page: 1,
                    pageSize: pageSize * 3,
                    excludeIds: collectedJobs.map { $0.id }  // 排除已有的
                )
                
                if !fallbackResponse.items.isEmpty {
                    // 只有完全没有相关职位时才显示此提示
                    if collectedJobs.isEmpty {
                        searchHintMessage = "未找到完全匹配的职位，为您推荐热门职位"
                    }
                    
                    collectedJobs.append(contentsOf: fallbackResponse.items)
                    collectedTotal = max(collectedTotal, fallbackResponse.total)
                }
            }
            
            // 更新状态
            if reset {
                jobs = collectedJobs
                allLoadedJobs = collectedJobs
            } else {
                jobs.append(contentsOf: collectedJobs)
                allLoadedJobs.append(contentsOf: collectedJobs)
            }
            
            totalCount = collectedTotal
            hasMorePages = allLoadedJobs.count < totalCount || collectedJobs.count >= minRecommendCount
            
            errorMessage = nil
            
            // 计算匹配
            updateMatchedJobs()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
    
    /// 为换一批加载更多数据
    private func loadMoreForBatch() async {
        guard hasMorePages else { return }
        
        currentPage += 1
        
        do {
            let response = try await service.fetchJobs(
                filter: filter,
                page: currentPage,
                pageSize: pageSize * 2
            )
            
            allLoadedJobs.append(contentsOf: response.items)
            totalCount = response.total
            hasMorePages = allLoadedJobs.count < totalCount
        } catch {
            currentPage -= 1
            print("加载更多数据失败: \(error.localizedDescription)")
        }
    }
    
    private func loadCities() async {
        do {
            availableCities = try await service.fetchCities()
        } catch {
            print("Failed to load cities: \(error)")
        }
    }
    
    private func loadSources() async {
        do {
            availableSources = try await service.fetchSources()
        } catch {
            print("Failed to load sources: \(error)")
        }
    }
}
