//
//  JobExploreViewModel.swift
//  JobPal
//
//  职位探索页面 ViewModel
//

import Foundation
import Combine

@MainActor
class JobExploreViewModel: ObservableObject {
    // MARK: - Published Properties
    @Published var jobs: [JobListingItem] = []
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
    
    // 搜索防抖
    private var searchTask: Task<Void, Never>?
    
    private let service = JobListingService.shared
    private let pageSize = 20
    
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
    
    // MARK: - Initialization
    init() {
        Task {
            await loadInitialData()
        }
    }
    
    // MARK: - Public Methods
    
    /// 加载初始数据
    func loadInitialData() async {
        isLoading = true
        errorMessage = nil
        
        // 并行加载筛选选项和职位列表
        async let citiesTask: () = loadCities()
        async let sourcesTask: () = loadSources()
        async let jobsTask: () = loadJobs(reset: true)
        
        _ = await (citiesTask, sourcesTask, jobsTask)
        
        isLoading = false
    }
    
    /// 刷新数据
    func refresh() async {
        await loadJobs(reset: true)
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
            
            jobs.append(contentsOf: response.items)
            totalCount = response.total
            hasMorePages = jobs.count < totalCount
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
    
    // MARK: - Private Methods
    
    private func loadJobs(reset: Bool) async {
        if reset {
            currentPage = 1
            hasMorePages = true
        }
        
        do {
            let response = try await service.fetchJobs(
                filter: filter,
                page: currentPage,
                pageSize: pageSize
            )
            
            if reset {
                jobs = response.items
            } else {
                jobs.append(contentsOf: response.items)
            }
            
            totalCount = response.total
            hasMorePages = jobs.count < totalCount
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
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
