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
            // 构建筛选条件：基于用户求职意向
            var batchFilter = filter
            
            // 如果有求职意向，使用求职意向的城市和岗位作为筛选条件
            if let intention = currentIntention, intention.hasAnyContent {
                // 使用求职意向的第一个城市（如果有）
                if !intention.workCities.isEmpty && filter.city == nil {
                    batchFilter.city = intention.workCities.first
                }
                
                // 使用求职意向的岗位作为关键词
                if !intention.position.isEmpty && filter.keyword.isEmpty {
                    batchFilter.keyword = intention.position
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
        
        // 不记录已查看的职位，让用户可以重新看到之前的高相关度职位
        // 但会打乱顺序，给用户新鲜感
        
        do {
            // 构建筛选条件：基于用户求职意向
            var refreshFilter = filter
            
            // 如果有求职意向且没有手动设置筛选条件，使用求职意向
            if let intention = currentIntention, intention.hasAnyContent {
                // 使用求职意向的第一个城市（如果有且用户没有手动筛选城市）
                if !intention.workCities.isEmpty && filter.city == nil {
                    refreshFilter.city = intention.workCities.first
                }
                
                // 使用求职意向的岗位作为关键词（如果用户没有手动输入关键词）
                if !intention.position.isEmpty && filter.keyword.isEmpty {
                    refreshFilter.keyword = intention.position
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
            // 构建筛选条件：基于用户求职意向
            var loadMoreFilter = filter
            
            // 如果有求职意向且没有手动设置筛选条件，使用求职意向
            if let intention = currentIntention, intention.hasAnyContent {
                // 使用求职意向的第一个城市（如果有且用户没有手动筛选城市）
                if !intention.workCities.isEmpty && filter.city == nil {
                    loadMoreFilter.city = intention.workCities.first
                }
                
                // 使用求职意向的岗位作为关键词（如果用户没有手动输入关键词）
                if !intention.position.isEmpty && filter.keyword.isEmpty {
                    loadMoreFilter.keyword = intention.position
                }
            }
            
            let response = try await service.fetchJobs(
                filter: loadMoreFilter,
                page: currentPage,
                pageSize: pageSize,
                excludeIds: []  // 加载更多时不排除，让用户可以看到所有数据
            )
            
            // 添加到缓存（去重）
            let newJobs = response.items.filter { job in
                !allLoadedJobs.contains(where: { $0.id == job.id })
            }
            allLoadedJobs.append(contentsOf: newJobs)
            jobs.append(contentsOf: newJobs)
            
            totalCount = response.total
            hasMorePages = allLoadedJobs.count < totalCount
            
            // 重新计算匹配
            updateMatchedJobs()
        } catch {
            currentPage -= 1
            errorMessage = error.localizedDescription
        }
        
        isLoadingMore = false
    }
    
    /// 当没有更多数据时，放宽筛选条件继续推荐
    private func loadMoreWithRelaxedFilter() async {
        guard !isLoadingMore else { return }
        
        isLoadingMore = true
        
        do {
            // 构建放宽的筛选条件
            var relaxedFilter = filter
            
            // 如果有求职意向，使用求职意向的关键词但不限制城市
            if let intention = currentIntention, intention.hasAnyContent {
                // 使用求职意向的岗位作为关键词
                if !intention.position.isEmpty && filter.keyword.isEmpty {
                    relaxedFilter.keyword = intention.position
                }
                // 移除城市限制，推荐更多相关职位
                relaxedFilter.city = nil
            } else {
                // 如果没有求职意向，移除所有筛选条件
                relaxedFilter.city = nil
                relaxedFilter.source = nil
                relaxedFilter.salaryMin = nil
                relaxedFilter.salaryMax = nil
            }
            
            // 从第1页开始加载，但排除已经展示的职位
            let excludedIds = allLoadedJobs.map { $0.id }
            
            let response = try await service.fetchJobs(
                filter: relaxedFilter,
                page: 1,
                pageSize: pageSize,
                excludeIds: excludedIds
            )
            
            if !response.items.isEmpty {
                // 添加到缓存（去重）
                let newJobs = response.items.filter { job in
                    !allLoadedJobs.contains(where: { $0.id == job.id })
                }
                allLoadedJobs.append(contentsOf: newJobs)
                jobs.append(contentsOf: newJobs)
                
                // 重新启用分页（因为有新数据了）
                hasMorePages = true
                currentPage = 1
                
                // 重新计算匹配
                updateMatchedJobs()
            } else {
                // 真的没有更多数据了，重置到第一页让用户可以重新浏览
                currentPage = 1
                hasMorePages = false
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        
        isLoadingMore = false
    }
    
    /// 搜索（带防抖）
    func search(keyword: String) {
        filter.keyword = keyword
        
        // 取消之前的搜索任务
        searchTask?.cancel()
        
        // 创建新的搜索任务（300ms 防抖）
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            
            if !Task.isCancelled {
                await loadJobs(reset: true)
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
        
        if isSmartMatchEnabled && hasJobIntention {
            // 智能匹配模式：计算所有职位的匹配分数并排序
            let allMatched = matchingService.matchJobs(allLoadedJobs, with: currentIntention)
            
            // 只显示相关度足够高的职位（使用阈值）
            let relevantJobs = allMatched.filter { $0.matchScore >= minRelevanceScore }
            
            if relevantJobs.isEmpty && hasMorePages {
                // 如果没有相关的职位且还有更多数据，自动加载更多
                matchedJobs = []
                Task {
                    await loadMore()
                }
            } else if relevantJobs.isEmpty && !hasMorePages {
                // 真的没有更多相关数据了，降低阈值显示一些
                let lowerThresholdJobs = allMatched.filter { $0.matchScore >= 20.0 }
                // 显示所有符合降低阈值的职位，而不是只显示前 batchSize 个
                matchedJobs = lowerThresholdJobs
            } else {
                // 显示所有相关度高的职位，而不是只显示前 batchSize 个
                matchedJobs = relevantJobs
            }
        } else {
            // 不启用智能匹配，显示所有已加载的职位
            matchedJobs = allLoadedJobs.map { job in
                JobMatchResult(
                    id: job.id,
                    job: job,
                    matchScore: 0,
                    cityMatch: true,
                    positionScore: 0,
                    salaryScore: 0,
                    matchDetails: MatchDetails(
                        cityMatched: true,
                        positionKeywords: [],
                        salaryInRange: true,
                        salaryDiff: nil
                    )
                )
            }
        }
    }
    
    private func loadJobs(reset: Bool) async {
        if reset {
            currentPage = 1
            hasMorePages = true
            viewedJobIds.removeAll()
            currentBatchIndex = 0
            allLoadedJobs.removeAll()
        }
        
        do {
            // 构建筛选条件：基于用户求职意向
            var loadFilter = filter
            
            // 如果有求职意向且没有手动设置筛选条件，使用求职意向
            if let intention = currentIntention, intention.hasAnyContent {
                // 使用求职意向的第一个城市（如果有且用户没有手动筛选城市）
                if !intention.workCities.isEmpty && filter.city == nil {
                    loadFilter.city = intention.workCities.first
                }
                
                // 使用求职意向的岗位作为关键词（如果用户没有手动输入关键词）
                if !intention.position.isEmpty && filter.keyword.isEmpty {
                    loadFilter.keyword = intention.position
                }
            }
            
            let response = try await service.fetchJobs(
                filter: loadFilter,
                page: currentPage,
                pageSize: pageSize * 3,  // 加载更多数据用于换一批
                excludeIds: []
            )
            
            if reset {
                jobs = response.items
                allLoadedJobs = response.items
            } else {
                jobs.append(contentsOf: response.items)
                allLoadedJobs.append(contentsOf: response.items)
            }
            
            totalCount = response.total
            hasMorePages = allLoadedJobs.count < totalCount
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
