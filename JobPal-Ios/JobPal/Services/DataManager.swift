import Foundation
import Combine

class DataManager: ObservableObject {
    @Published var jobs: [Job] = []
    @Published var interviews: [Interview] = []
    @Published var resumes: [Resume] = []
    @Published var isSubscriptionActive: Bool = false
    
    // StoreKit管理器
    @Published var storeKitManager: StoreKitManager!
    
    private let jobsKey = "savedJobs"
    private let interviewsKey = "savedInterviews"
    private let resumesKey = "savedResumes"
    private let subscriptionKey = "subscriptionActive"
    
    // 免费版本的职位数量限制
    private let freeJobLimit = 3
    // 免费版面试数量限制（每个职位）
    private let freeInterviewLimit = 2
    // 免费版简历数量限制
    private let freeResumeLimit = 1
    
    init() {
        loadData()
        
        // 在主线程上初始化StoreKit管理器
        Task { @MainActor in
            storeKitManager = StoreKitManager()
            setupStoreKitObserver()
        }
    }
    
    @MainActor
    private func setupStoreKitObserver() {
        // 监听StoreKit的购买状态变化
        storeKitManager.$purchasedProductIDs
            .map { productIDs in
                productIDs.contains(StoreKitManager.lifetimeProProductID) ||
                productIDs.contains(StoreKitManager.monthlyProProductID) ||
                productIDs.contains(StoreKitManager.quarterlyProProductID) ||
                productIDs.contains(StoreKitManager.yearlyProProductID)
            }
            .assign(to: &$isSubscriptionActive)
    }
    
    // MARK: - 数据持久化
    
    func loadData() {
        loadJobs()
        loadInterviews()
        loadResumes()
        loadSubscriptionStatus()
    }
    
    private func loadSubscriptionStatus() {
        isSubscriptionActive = UserDefaults.standard.bool(forKey: subscriptionKey)
    }
    
    private func saveSubscriptionStatus() {
        UserDefaults.standard.set(isSubscriptionActive, forKey: subscriptionKey)
    }
    
    private func loadJobs() {
        if let data = UserDefaults.standard.data(forKey: jobsKey) {
            do {
                let decoder = JSONDecoder()
                jobs = try decoder.decode([Job].self, from: data)
            } catch {
                print("加载职位数据失败: \(error.localizedDescription)")
                jobs = []
            }
        }
    }
    
    private func loadInterviews() {
        if let data = UserDefaults.standard.data(forKey: interviewsKey) {
            do {
                let decoder = JSONDecoder()
                interviews = try decoder.decode([Interview].self, from: data)
            } catch {
                print("加载面试数据失败: \(error.localizedDescription)")
                interviews = []
            }
        }
    }
    
    private func saveJobs() {
        do {
            let encoder = JSONEncoder()
            let data = try encoder.encode(jobs)
            UserDefaults.standard.set(data, forKey: jobsKey)
        } catch {
            print("保存职位数据失败: \(error.localizedDescription)")
        }
    }
    
    private func saveInterviews() {
        do {
            let encoder = JSONEncoder()
            let data = try encoder.encode(interviews)
            UserDefaults.standard.set(data, forKey: interviewsKey)
        } catch {
            print("保存面试数据失败: \(error.localizedDescription)")
        }
    }
    
    private func loadResumes() {
        if let data = UserDefaults.standard.data(forKey: resumesKey) {
            do {
                let decoder = JSONDecoder()
                resumes = try decoder.decode([Resume].self, from: data)
                
                // 如果只有一个简历且没有设置默认，自动设为默认
                ensureDefaultResume()
            } catch {
                print("加载简历数据失败: \(error.localizedDescription)")
                resumes = []
            }
        }
    }
    
    private func saveResumes() {
        do {
            let encoder = JSONEncoder()
            let data = try encoder.encode(resumes)
            UserDefaults.standard.set(data, forKey: resumesKey)
        } catch {
            print("保存简历数据失败: \(error.localizedDescription)")
        }
    }
    
    // MARK: - 职位管理
    
    // 检查是否可以添加新职位
    func canAddNewJob() -> Bool {
        if isSubscriptionActive {
            return true // 付费用户无限制
        }
        return jobs.count < freeJobLimit // 免费用户限制3个
    }
    
    // 获取剩余可创建的职位数量
    func getRemainingJobCount() -> Int {
        if isSubscriptionActive {
            return -1 // -1表示无限制
        }
        return max(0, freeJobLimit - jobs.count)
    }
    
    func addJob(_ job: Job) {
        jobs.append(job)
        saveJobs()
    }
    
    func updateJob(_ job: Job) {
        if let index = jobs.firstIndex(where: { $0.id == job.id }) {
            jobs[index] = job
            saveJobs()
        }
    }
    
    // 更新职位但保持原有状态（用于避免触发列表刷新导致页面退出）
    func updateJobWithoutStatusChange(_ job: Job) {
        if let index = jobs.firstIndex(where: { $0.id == job.id }) {
            var updatedJob = job
            // 保持原有状态
            updatedJob.status = jobs[index].status
            updatedJob.statusUpdatedAt = jobs[index].statusUpdatedAt
            jobs[index] = updatedJob
            saveJobs()
        }
    }
    
    func deleteJob(at indexSet: IndexSet) {
        // 删除相关面试
        for index in indexSet {
            let jobId = jobs[index].id
            interviews.removeAll { $0.jobId == jobId }
        }
        saveInterviews()
        
        // 删除职位
        jobs.remove(atOffsets: indexSet)
        saveJobs()
    }
    
    func deleteJob(withId id: UUID) {
        // 删除相关面试
        interviews.removeAll { $0.jobId == id }
        saveInterviews()
        
        // 删除职位
        jobs.removeAll { $0.id == id }
        saveJobs()
    }
    
    func deleteJob(_ job: Job) {
        deleteJob(withId: job.id)
    }
    
    func getJob(byId id: UUID) -> Job? {
        return jobs.first { $0.id == id }
    }
    
    // MARK: - 面试管理
    
    // 检查是否可以为指定职位添加新面试
    func canAddInterview(forJobId jobId: UUID) -> Bool {
        if isSubscriptionActive {
            return true // 付费用户无限制
        }
        // 免费用户每个职位最多2个面试
        let interviewsForJob = interviews.filter { $0.jobId == jobId }
        return interviewsForJob.count < freeInterviewLimit
    }
    
    func addInterview(_ interview: Interview) {
        interviews.append(interview)
        saveInterviews()
        
        // 同时更新Job对象中的interviews数组
        if let jobIndex = jobs.firstIndex(where: { $0.id == interview.jobId }) {
            var updatedJob = jobs[jobIndex]
            updatedJob.interviews.append(interview)
            jobs[jobIndex] = updatedJob
            saveJobs()
        }
        
        // 如果添加了面试，自动更新职位状态为"面试中"
        if let index = jobs.firstIndex(where: { $0.id == interview.jobId }) {
            if jobs[index].status == .wishlist || jobs[index].status == .applied {
                jobs[index].status = .interviewing
                saveJobs()
            }
        }
    }
    
    func updateInterview(_ interview: Interview) {
        if let index = interviews.firstIndex(where: { $0.id == interview.id }) {
            interviews[index] = interview
            saveInterviews()
            
            // 同时更新Job对象中的interviews数组
            if let jobIndex = jobs.firstIndex(where: { $0.id == interview.jobId }) {
                var updatedJob = jobs[jobIndex]
                
                // 查找并更新Job中的面试记录
                if let interviewIndex = updatedJob.interviews.firstIndex(where: { $0.id == interview.id }) {
                    updatedJob.interviews[interviewIndex] = interview
                } else {
                    // 如果Job中没有这条面试记录，则添加
                    updatedJob.interviews.append(interview)
                }
                
                jobs[jobIndex] = updatedJob
                saveJobs()
            }
        }
    }
    
    func deleteInterview(at indexSet: IndexSet) {
        // 从Job的interviews数组中删除面试记录
        for index in indexSet {
            let interviewId = interviews[index].id
            let jobId = interviews[index].jobId
            
            if let jobIndex = jobs.firstIndex(where: { $0.id == jobId }) {
                var updatedJob = jobs[jobIndex]
                updatedJob.interviews.removeAll { $0.id == interviewId }
                jobs[jobIndex] = updatedJob
            }
        }
        saveJobs()
        
        // 删除面试记录
        interviews.remove(atOffsets: indexSet)
        saveInterviews()
    }
    
    func deleteInterview(withId id: UUID) {
        // 找到要删除的面试记录
        if let interview = interviews.first(where: { $0.id == id }) {
            let jobId = interview.jobId
            
            // 从Job的interviews数组中删除面试记录
            if let jobIndex = jobs.firstIndex(where: { $0.id == jobId }) {
                var updatedJob = jobs[jobIndex]
                updatedJob.interviews.removeAll { $0.id == id }
                jobs[jobIndex] = updatedJob
                saveJobs()
            }
        }
        
        // 删除面试记录
        interviews.removeAll { $0.id == id }
        saveInterviews()
    }
    
    func getInterview(byId id: UUID) -> Interview? {
        return interviews.first { $0.id == id }
    }
    
    func getInterviews(forJobId jobId: UUID) -> [Interview] {
        return interviews.filter { $0.jobId == jobId }
    }
    
    // 获取未归档职位的面试列表
    func getActiveInterviews() -> [Interview] {
        return interviews.filter { interview in
            // 检查面试关联的职位是否已归档
            if let job = jobs.first(where: { $0.id == interview.jobId }) {
                return !job.isArchived
            }
            return true // 如果找不到关联职位，默认显示
        }
    }
    
    // MARK: - 简历管理
    
    // 检查是否可以添加新简历
    func canAddNewResume() -> Bool {
        if isSubscriptionActive {
            return true // 付费用户无限制
        }
        return resumes.count < freeResumeLimit // 免费用户限制1个
    }
    
    // 获取剩余可创建的简历数量
    func getRemainingResumeCount() -> Int {
        if isSubscriptionActive {
            return -1 // -1表示无限制
        }
        return max(0, freeResumeLimit - resumes.count)
    }
    
    // 检查数据导入导出功能是否可用
    func canUseDataImportExport() -> Bool {
        return isSubscriptionActive // 仅Pro版可用
    }
    
    func addResume(_ resume: Resume) {
        var newResume = resume
        
        // 如果是第一个简历，自动设为默认
        if resumes.isEmpty {
            newResume.isDefault = true
        }
        
        resumes.append(newResume)
        saveResumes()
    }
    
    func updateResume(_ resume: Resume) {
        if let index = resumes.firstIndex(where: { $0.id == resume.id }) {
            resumes[index] = resume
            saveResumes()
        }
    }
    
    func deleteResume(withId id: UUID) {
        // 删除文件
        if let resume = resumes.first(where: { $0.id == id }),
           let fileURL = resume.fileURL {
            try? FileManager.default.removeItem(at: fileURL)
        }
        
        // 删除简历记录
        resumes.removeAll { $0.id == id }
        
        // 确保还有默认简历
        ensureDefaultResume()
        
        saveResumes()
    }
    
    func getResume(byId id: UUID) -> Resume? {
        return resumes.first { $0.id == id }
    }
    
    func getAllResumes() -> [Resume] {
        return resumes
    }
    
    func getDefaultResume() -> Resume? {
        return resumes.first { $0.isDefault }
    }
    
    func setDefaultResume(id: UUID) {
        // 先取消所有简历的默认状态
        for i in 0..<resumes.count {
            resumes[i].isDefault = false
        }
        
        // 将指定简历设为默认
        if let index = resumes.firstIndex(where: { $0.id == id }) {
            resumes[index].isDefault = true
        }
        
        saveResumes()
    }
    
    /// 确保有一个默认简历（如果只有一个简历或没有默认简历时）
    private func ensureDefaultResume() {
        // 如果没有简历，不需要处理
        guard !resumes.isEmpty else { return }
        
        // 检查是否已有默认简历
        let hasDefault = resumes.contains { $0.isDefault }
        
        // 如果没有默认简历，将第一个设为默认
        if !hasDefault {
            resumes[0].isDefault = true
        }
    }
    
    // MARK: - 统计数据
    
    func getJobCount(forStatus status: JobStatus) -> Int {
        return jobs.filter { $0.status == status }.count
    }
    
    func getInterviewCount(forStatus status: InterviewStatus) -> Int {
        return interviews.filter { $0.status == status }.count
    }
    
    func getInterviewCount(forResult result: InterviewResult) -> Int {
        return interviews.filter { $0.result == result }.count
    }
    
    // MARK: - 订阅管理
    
    func activateSubscription() {
        isSubscriptionActive = true
        saveSubscriptionStatus()
    }
    
    func deactivateSubscription() {
        isSubscriptionActive = false
        saveSubscriptionStatus()
    }
    
    func getSubscriptionStatus() -> Bool {
        return isSubscriptionActive
    }
    
    // MARK: - 归档管理
    
    func archiveJob(_ job: Job) {
        var updatedJob = job
        updatedJob.isArchived = true
        updateJob(updatedJob)
    }
    
    func unarchiveJob(_ job: Job) {
        var updatedJob = job
        updatedJob.isArchived = false
        updateJob(updatedJob)
    }
    
    func getArchivedJobs() -> [Job] {
        return jobs.filter { $0.isArchived }
    }
    
    func getFinalStatusJobs() -> [Job] {
        // 返回所有已归档的职位（包括任何状态）
        return jobs.filter { $0.isArchived }
    }
    
    // MARK: - 示例数据管理
    
    /// 加载示例数据
    func loadSampleData() {
        // 生成示例职位
        let sampleJobs = SampleDataProvider.generateSampleJobs()
        for job in sampleJobs {
            jobs.append(job)
        }
        saveJobs()
        
        // 生成示例面试
        let sampleInterviews = SampleDataProvider.generateSampleInterviews(for: jobs)
        for interview in sampleInterviews {
            interviews.append(interview)
            // 同步到Job的interviews数组
            if let jobIndex = jobs.firstIndex(where: { $0.id == interview.jobId }) {
                jobs[jobIndex].interviews.append(interview)
            }
        }
        saveInterviews()
        saveJobs()
        
        // 标记示例数据已加载
        UserDefaults.standard.set(true, forKey: SampleDataProvider.sampleDataKey)
    }
    
    /// 清除示例数据
    func clearSampleData() {
        let sampleJobIds = SampleDataProvider.getSampleJobIds(from: jobs)
        
        // 清除示例面试
        interviews.removeAll { interview in
            sampleJobIds.contains(interview.jobId)
        }
        saveInterviews()
        
        // 清除示例职位
        jobs.removeAll { job in
            sampleJobIds.contains(job.id)
        }
        saveJobs()
        
        // 清除标记
        UserDefaults.standard.set(false, forKey: SampleDataProvider.sampleDataKey)
    }
    
    /// 检查是否有示例数据
    func hasSampleData() -> Bool {
        return SampleDataProvider.hasSampleData(in: jobs)
    }
    
    /// 检查是否是首次启动（没有任何数据且未完成引导）
    var isFirstLaunch: Bool {
        return jobs.isEmpty && !UserDefaults.standard.bool(forKey: "hasCompletedOnboarding")
    }
} 