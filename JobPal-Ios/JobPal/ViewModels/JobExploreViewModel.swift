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
    
    // 分页
    @Published var currentPage = 1
    @Published var totalCount = 0
    @Published var hasMorePages = true
    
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
        // 有更多未展示的职位，或者可以加载更多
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
        // 下拉刷新时换一批数据
        await refreshBatch()
    }
    
    /// 换一批职位
    func refreshBatch() async {
        guard !isRefreshingBatch else { return }
        
        isRefreshingBatch = true
        currentBatchIndex += 1
        
        if isSmartMatchEnabled && hasJobIntention {
            // 智能匹配模式：加载更多数据，重新排序
            if hasMorePages {
                await loadMoreForBatch()
            }
            // 重新计算匹配（会基于新加载的数据重新排序）
            updateMatchedJobs()
        } else {
            // 非智能匹配模式：记录已查看的职位，显示下一批
            for result in matchedJobs {
                viewedJobIds.insert(result.id)
            }
            
            let remainingJobs = allLoadedJobs.filter { !viewedJobIds.contains($0.id) }
            
            if remainingJobs.count < batchSize {
                if hasMorePages {
                    await loadMoreForBatch()
                } else {
                    // 没有更多数据，重置循环
                    viewedJobIds.removeAll()
                    currentBatchIndex = 0
                }
            }
            
            updateMatchedJobs()
        }
        
        isRefreshingBatch = false
    }
    
    /// 加载更多
    func loadMore() async {
        guard !isLoadingMore && hasMorePages else { return }
        
        isLoadingMore = true
        currentPage += 1
        
        do {
            let response = try await service.fetchJobs(
                filter: filter,
                page: currentPage,
                pageSize: pageSize
            )
            
            // 添加到缓存
            allLoadedJobs.append(contentsOf: response.items)
            jobs.append(contentsOf: response.items)
            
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
            // 不过滤已查看的职位，而是直接对所有职位进行匹配排序
            let allMatched = matchingService.matchJobs(allLoadedJobs, with: currentIntention)
            
            // 始终显示 batchSize 个职位（或全部职位如果不足）
            matchedJobs = Array(allMatched.prefix(batchSize))
        } else {
            // 不启用智能匹配，按原始顺序显示
            matchedJobs = allLoadedJobs.prefix(batchSize).map { job in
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
            let response = try await service.fetchJobs(
                filter: filter,
                page: currentPage,
                pageSize: pageSize * 3  // 加载更多数据用于换一批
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
