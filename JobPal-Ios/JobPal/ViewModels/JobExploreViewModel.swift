//
//  JobExploreViewModel.swift
//  JobPal
//
//  职位探索页面 ViewModel
//
//  重要说明：
//  - 排序完全由后端处理，前端不再二次排序
//  - 后端排序规则：相关性(45%) + 匹配度(25%) + 新鲜度(15%) + 质量(15%)
//  - 城市优先级：目标城市 > 远程 > 同地区其他城市（不跨国）
//

import Foundation
import Combine

@MainActor
class JobExploreViewModel: ObservableObject {
    // MARK: - Published Properties
    
    /// 职位列表（后端已排序，直接展示）
    @Published var jobs: [JobListingItem] = []
    
    /// 加载状态
    @Published var isLoading = false
    @Published var isLoadingMore = false
    @Published var errorMessage: String?
    
    /// 筛选条件
    @Published var filter = JobSearchFilter()
    @Published var showFilterSheet = false
    
    /// 刷新成功提示
    @Published var refreshSuccessMessage: String?
    
    // 分页
    @Published var currentPage = 1
    @Published var totalCount = 0
    @Published var hasMorePages = true
    
    // 城市相关信息（后端返回）
    @Published var hasMoreInCity = true         // 目标城市是否还有更多职位
    @Published var otherCityCount = 0           // 其他城市职位数量
    @Published var showOtherCityHint = false    // 是否显示其他城市提示
    
    // 搜索结果提示
    @Published var searchHintMessage: String?
    @Published var searchSuggestions: [JobSearchSuggestionItem] = []
    @Published var correctedQuery: String?
    @Published var fallbackReason: String?
    @Published var queryLogId: Int?
    @Published var searchFeedbackMessage: String?
    
    // 筛选选项
    @Published var hotCities: [String] = []          // 热门城市（默认展示）
    @Published var availableCities: [String] = []   // 有职位的城市
    @Published var availableSources: [String] = []
    
    // 智能匹配相关
    @Published var isSmartMatchEnabled = true
    @Published var viewedJobIds: Set<Int> = []
    @Published var isRefreshingBatch = false
    
    // 搜索防抖
    private var searchTask: Task<Void, Never>?
    
    private let service = JobListingService.shared
    private let profileManager = UserProfileManager.shared
    private let pageSize = 20
    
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
    
    /// 用户是否正在主动搜索
    var isUserSearching: Bool {
        !filter.keyword.isEmpty
    }
    
    // MARK: - Initialization
    
    init() {
        // 监听求职意向变化
        profileManager.$jobIntention
            .dropFirst()
            .sink { [weak self] _ in
                Task { @MainActor in
                    // 求职意向变化时重新加载
                    await self?.loadInitialData()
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
        searchHintMessage = nil
        correctedQuery = nil
        fallbackReason = nil
        queryLogId = nil
        searchFeedbackMessage = nil
        searchSuggestions = []
        
        // 重置状态
        currentPage = 1
        hasMorePages = true
        viewedJobIds.removeAll()
        jobs = []
        
        // 并行加载筛选选项和职位列表
        async let citiesTask: () = loadCities()
        async let sourcesTask: () = loadSources()
        async let jobsTask: () = loadJobs(reset: true)
        
        _ = await (citiesTask, sourcesTask, jobsTask)
        
        isLoading = false
    }
    
    /// 刷新数据（下拉刷新）
    func refresh() async {
        await loadInitialData()
        
        // 显示刷新成功提示
        if !jobs.isEmpty {
            refreshSuccessMessage = "已为您推荐 \(jobs.count) 个相关职位"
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
        
        // 记录当前已展示的职位ID
        for job in jobs {
            viewedJobIds.insert(job.id)
        }
        
        // 重新加载（排除已查看的职位）
        await loadJobs(reset: true)
        
        isRefreshingBatch = false
    }
    
    /// 加载更多
    func loadMore() async {
        guard !isLoadingMore, hasMorePages else { return }
        
        isLoadingMore = true
        currentPage += 1
        
        await loadJobs(reset: false)
        
        isLoadingMore = false
    }
    
    /// 搜索（带防抖）
    func search(keyword: String) {
        searchTask?.cancel()
        filter.keyword = keyword

        if keyword.isEmpty {
            searchHintMessage = nil
            correctedQuery = nil
            fallbackReason = nil
            queryLogId = nil
            searchFeedbackMessage = nil
            searchSuggestions = []
            searchTask = Task {
                await loadInitialData()
            }
        } else {
            searchTask = Task {
                try? await Task.sleep(nanoseconds: 220_000_000)
                if Task.isCancelled { return }
                await fetchSuggestions(query: keyword)
                try? await Task.sleep(nanoseconds: 120_000_000)
                if !Task.isCancelled {
                    await loadJobs(reset: true)
                }
            }
        }
    }

    func applySuggestion(_ suggestion: JobSearchSuggestionItem) {
        filter.keyword = suggestion.text
        searchSuggestions = []
        Task {
            await loadJobs(reset: true)
        }
    }

    func clearSuggestionPanel() {
        searchSuggestions = []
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
        Task {
            await loadJobs(reset: true)
        }
    }
    

    private func fetchSuggestions(query: String) async {
        do {
            let response = try await service.fetchSuggestions(query: query)
            if filter.keyword == query {
                searchSuggestions = response.suggestions
                if correctedQuery == nil {
                    correctedQuery = response.correctedQuery
                }
            }
        } catch {
            // suggest 属于增强能力，失败不打断主搜索
            print("加载搜索建议失败: \(error)")
        }
    }

    var hasSearchFeedback: Bool {
        let hasSuggestions = !searchSuggestions.isEmpty && !filter.keyword.isEmpty
        return hasSuggestions || correctedQuery != nil || fallbackReason != nil || queryLogId != nil || searchFeedbackMessage != nil
    }

    var searchFeedbackChips: [String] {
        var chips: [String] = []
        if correctedQuery != nil { chips.append("已自动纠错") }
        if fallbackReason != nil { chips.append("已启用兜底") }
        if !searchSuggestions.isEmpty { chips.append("联想建议 \(searchSuggestions.count)") }
        if queryLogId != nil { chips.append("已记录搜索日志") }
        return chips
    }

    // MARK: - Private Methods
    
    /// 加载职位列表
    /// 
    /// 关键改变：
    /// 1. 传递用户求职意向给后端
    /// 2. 后端返回已排序的结果
    /// 3. 前端直接展示，不再二次排序
    ///
    private func loadJobs(reset: Bool) async {
        if reset {
            currentPage = 1
            hasMorePages = true
            searchHintMessage = nil
            if filter.keyword.isEmpty {
                correctedQuery = nil
                fallbackReason = nil
                queryLogId = nil
                searchFeedbackMessage = nil
            }
        }
        
        do {
            // 构建用户意向（用于后端智能排序）
            var userIntention: UserIntention? = nil
            if isSmartMatchEnabled, let intention = currentIntention, intention.hasAnyContent {
                userIntention = UserIntention(from: intention)
            }
            
            // 获取已排除的职位ID
            let excludeIds = reset ? Array(viewedJobIds) : []
            
            // 调用后端 API（后端已完成排序）
            let response = try await service.fetchJobs(
                filter: filter,
                page: currentPage,
                pageSize: pageSize,
                excludeIds: excludeIds,
                userIntention: userIntention
            )
            
            // 更新状态
            totalCount = response.total
            hasMoreInCity = response.hasMoreInCity ?? true
            otherCityCount = response.otherCityCount ?? 0
            correctedQuery = response.correctedQuery
            fallbackReason = response.fallbackReason
            queryLogId = response.queryLogId
            if let suggestions = response.suggestions, !suggestions.isEmpty {
                searchSuggestions = suggestions.map { JobSearchSuggestionItem(text: $0, type: "history", score: 0) }
            }
            
            if reset {
                // 重置：直接使用后端返回的顺序
                jobs = response.items
            } else {
                // 加载更多：追加到现有列表
                jobs.append(contentsOf: response.items)
            }
            
            // 更新分页状态
            hasMorePages = jobs.count < totalCount
            
            // 检查是否需要显示其他城市提示
            updateCityHint()
            updateSearchFeedbackMessage(response: response)
            recordSearchMemoryEvent(response: response, reset: reset)
            
            errorMessage = nil
            
        } catch {
            errorMessage = error.localizedDescription
            print("加载职位失败: \(error)")
        }
    }
    

    private func updateSearchFeedbackMessage(response: JobListResponse) {
        guard !filter.keyword.isEmpty else {
            searchFeedbackMessage = nil
            return
        }

        var parts: [String] = []
        if let correctedQuery = response.correctedQuery, correctedQuery != filter.keyword {
            parts.append("已按“\(correctedQuery)”进行纠错匹配")
        }
        if let fallbackReason = response.fallbackReason, !fallbackReason.isEmpty {
            parts.append(fallbackReason)
        }
        if let queryLogId = response.queryLogId {
            parts.append("搜索记录 #\(queryLogId)")
        }
        if parts.isEmpty {
            parts.append("共找到 \(response.total) 个相关职位")
        }
        searchFeedbackMessage = parts.joined(separator: " · ")
    }

    private func recordSearchMemoryEvent(response: JobListResponse, reset: Bool) {
        guard reset else { return }
        let eventType = filter.isEmpty ? "job_feed_loaded" : "job_search"
        Task {
            try? await AIChatService.shared.recordAgentMemoryEvent(
                eventType: eventType,
                payload: [
                    "query": filter.keyword,
                    "keyword": filter.keyword,
                    "city": filter.city ?? "",
                    "source_filter": filter.source ?? "",
                    "salary_min": filter.salaryMin ?? 0,
                    "salary_max": filter.salaryMax ?? 0,
                    "remote": filter.isRemote ?? false,
                    "days": filter.days,
                    "result_count": response.total,
                    "displayed_count": response.items.count,
                    "query_log_id": response.queryLogId ?? 0
                ],
                importance: filter.isEmpty ? 0.15 : 0.3,
                promote: !filter.isEmpty
            )
        }
    }

    /// 更新城市提示信息
    /// 
    /// 改进逻辑：基于实际职位的 city_priority 判断，而不是后端标志
    /// 只有当职位列表中真正出现了 city_priority > 1 的职位时，才显示分隔线
    private func updateCityHint() {
        guard let intention = currentIntention, !intention.workCities.isEmpty else {
            showOtherCityHint = false
            searchHintMessage = nil
            return
        }
        
        // 检查职位列表中是否有非目标城市的职位 (city_priority > 1)
        let hasOtherCityJobs = jobs.contains { job in
            guard let priority = job.cityPriority else { return false }
            return priority > 1  // 2 = 其他城市
        }
        
        // 同时要确保有目标城市/远程的职位（分隔线才有意义）
        let hasTargetCityJobs = jobs.contains { job in
            guard let priority = job.cityPriority else { return true }
            return priority <= 1  // 0 = 目标城市, 1 = 远程
        }
        
        // 只有同时有目标城市职位和其他城市职位时才显示分隔线
        if hasTargetCityJobs && hasOtherCityJobs {
            let cityNames = intention.workCities.prefix(2).joined(separator: "、")
            searchHintMessage = "\(cityNames)的相关职位已全部展示，下方为其他城市的推荐"
            showOtherCityHint = true
        } else {
            showOtherCityHint = false
            searchHintMessage = nil
        }
    }
    
    private func loadCities() async {
        do {
            let citiesData = try await service.fetchCities()
            hotCities = citiesData.hotCities
            availableCities = citiesData.availableCities
        } catch {
            print("Failed to load cities: \(error)")
            // 使用默认热门城市
            hotCities = ["北京", "上海", "广州", "深圳", "杭州", "成都", "武汉", "西安", "南京", "苏州"]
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
