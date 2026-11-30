import Foundation
import Combine

class DataManager: ObservableObject {
    static let shared = DataManager()

    @Published var jobs: [Job] = []
    @Published var interviews: [Interview] = []
    @Published var resumes: [Resume] = []
    @Published var currentMode: JobPalMode {
        didSet {
            defaults.set(currentMode.rawValue, forKey: currentModeKey)
        }
    }
    @Published var publicOpportunities: [PublicOpportunity] = []
    @Published var publicExams: [PublicExam] = []
    @Published var publicTimelineEvents: [PublicTimelineEvent] = []
    @Published var publicFollows: [PublicFollow] = []
    @Published var publicProfilePreference: PublicProfilePreference = PublicProfilePreference()
    @Published var isSubscriptionActive: Bool = false
    @Published var isSyncingFromServer: Bool = false
    @Published var pendingShareImports: [ShareImportItem] = []
    @Published var migrationRecoveryError: String?
    
    // StoreKit管理器
    @Published var storeKitManager: StoreKitManager!
    
    // iCloud 同步开关
    @Published var iCloudSyncEnabled: Bool {
        didSet {
            defaults.set(iCloudSyncEnabled, forKey: "iCloudSyncEnabled")
            if iCloudSyncEnabled {
                setupiCloudSync()
            }
        }
    }
    
    // 数据库同步开关
    @Published var databaseSyncEnabled: Bool {
        didSet {
            defaults.set(databaseSyncEnabled, forKey: "DatabaseSyncEnabled")
        }
    }
    
    // AI 功能同意状态
    @Published var aiConsent: Bool {
        didSet {
            guard !isReloadingAIConsent else { return }
            let keys = aiConsentStorageKeys()
            defaults.set(aiConsent, forKey: keys.consentKey)
            if aiConsent {
                if aiConsentDate == nil {
                    aiConsentDate = Date()
                } else {
                    defaults.set(aiConsentDate, forKey: keys.dateKey)
                }
            } else {
                aiConsentDate = nil
            }
        }
    }
    
    // AI 同意日期
    @Published var aiConsentDate: Date? {
        didSet {
            guard !isReloadingAIConsent else { return }
            let keys = aiConsentStorageKeys()
            if let date = aiConsentDate {
                defaults.set(date, forKey: keys.dateKey)
            } else {
                defaults.removeObject(forKey: keys.dateKey)
            }
        }
    }
    
    let localDefaults: UserDefaults
    private let externalServicesEnabled: Bool
    let localDocumentsDirectory: URL
    private var defaults: UserDefaults { localDefaults }
    @Published private(set) var localReadErrors: Set<String> = []

    private let jobsKey = "savedJobs"
    private let interviewsKey = "savedInterviews"
    private let resumesKey = "savedResumes"
    private let currentModeKey = "jobPalCurrentMode"
    private let publicOpportunitiesKey = "savedPublicOpportunities"
    private let publicExamsKey = "savedPublicExams"
    private let publicTimelineEventsKey = "savedPublicTimelineEvents"
    private let publicFollowsKey = "savedPublicFollows"
    private let publicPreferenceKey = "savedPublicProfilePreference"
    private let subscriptionKey = "subscriptionActive"
    private let aiConsentBaseKey = "AIConsent"
    private let aiConsentDateBaseKey = "AIConsentDate"
    private let trackerMigrationVersion = 2
    private let trackerBackupKey = "jobpal.v2.preMigrationBackup"
    private let apiBase = "http://120.55.96.42:8000/api"
    private var isReloadingAIConsent = false
    private let iso8601FormatterWithFractionalSeconds: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
    private let iso8601Formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()
    
    private var cancellables = Set<AnyCancellable>()
    
    // MARK: - 防抖同步
    /// 防抖同步延迟时间（秒）
    private let syncDebounceDelay: TimeInterval = 5.0
    /// 防抖同步的 DispatchWorkItem
    private var debouncedSyncWorkItem: DispatchWorkItem?
    /// 标记是否有待同步的数据
    private var hasPendingSync: Bool = false
    private var canRunTrackerMigration = true
    
    init(defaults: UserDefaults = .standard, startServices: Bool = true, documentsDirectory: URL? = nil) {
        self.localDefaults = defaults
        self.externalServicesEnabled = startServices
        self.localDocumentsDirectory = documentsDirectory ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        if let rawMode = defaults.string(forKey: currentModeKey),
           let savedMode = JobPalMode(rawValue: rawMode) {
            self.currentMode = savedMode
        } else {
            self.currentMode = .standard
        }
        // 初始化 iCloud 同步开关状态
        self.iCloudSyncEnabled = defaults.bool(forKey: "iCloudSyncEnabled")
        // 初始化数据库同步开关状态
        self.databaseSyncEnabled = defaults.bool(forKey: "DatabaseSyncEnabled")
        // 初始化 AI 同意状态
        self.aiConsent = false
        self.aiConsentDate = nil
        if !TrackerFeatureFlags.publicTrack && self.currentMode == .publicTrack {
            self.currentMode = .standard
        }
        self.reloadAIConsentForCurrentAccount()
        
        do {
            if startServices { try LegacyMigrationBackup.createIfNeeded(defaults: defaults) }
        } catch {
            canRunTrackerMigration = false
            migrationRecoveryError = error.localizedDescription
            print("创建 v2 迁移备份失败: \(error.localizedDescription)")
        }
        loadData()
        guard startServices else { return }
        reloadShareImports()
        
        // 在主线程上初始化StoreKit管理器
        Task { @MainActor in
            storeKitManager = StoreKitManager()
            setupStoreKitObserver()
        }
        
        // 如果已启用 iCloud 同步，检查状态
        if iCloudSyncEnabled {
            CloudKitSyncManager.shared.checkiCloudAvailability()
        }
        
        // 监听登录通知
        if TrackerFeatureFlags.databaseSync { setupLoginObserver() }
    }

    func reloadShareImports() {
        pendingShareImports = (try? ShareImportQueue.read()) ?? []
    }

    func acceptShareImport(_ item: ShareImportItem) {
        guard localReadErrors.isEmpty else { return }
        let rawText = ShareImportContentExtractor.text(for: item)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let inferredCompany = item.url?.host?.replacingOccurrences(of: "www.", with: "") ?? (rawText.isEmpty ? "待补充公司" : String(rawText.prefix(40)))
        var job = Job(
            companyName: inferredCompany,
            position: "待补充职位",
            status: .wishlist,
            salary: "",
            description: rawText.isEmpty ? nil : rawText,
            jobUrl: item.url?.absoluteString,
            workflowTemplateID: .international,
            detailedStage: .saved,
            sourceType: .other,
            sourceURL: item.url?.absoluteString,
            jobDescriptionSnapshot: rawText.isEmpty ? nil : rawText,
            snapshotCapturedAt: rawText.isEmpty ? nil : item.createdAt
        )
        job.applicationEvents.append(ApplicationEvent(applicationID: job.id, eventType: .saved, occurredAt: item.createdAt, stageEffectiveAt: Date(), sourceType: .shareExtension, summary: "从分享导入", stage: .saved))
        if addJob(job) { discardShareImport(item) }
    }

    func discardShareImport(_ item: ShareImportItem) {
        try? ShareImportQueue.remove(id: item.id)
        pendingShareImports.removeAll { $0.id == item.id }
    }

    func revalidateNextActionNotifications() {
        guard localReadErrors.isEmpty else { return }
        for job in jobs {
            guard var action = job.nextAction, action.dueAt != nil, !action.isCompleted else { continue }
            NextActionNotificationManager.schedule(action, company: job.companyName, position: job.position) { [weak self] identifiers in
                DispatchQueue.main.async {
                    guard let self,
                          let index = self.jobs.firstIndex(where: { $0.id == job.id }),
                          self.jobs[index].nextAction == action else {
                        NextActionNotificationManager.cancel(identifiers)
                        return
                    }
                    action.notificationIDs = identifiers
                    self.jobs[index].nextAction = action
                    self.saveJobs()
                }
            }
        }
    }
    
    private func setupLoginObserver() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleUserLogin),
            name: .userDidLogin,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleUserLogout),
            name: .userDidLogout,
            object: nil
        )
        
        // 监听 App Store 购买同步通知
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleSyncAppStorePurchases),
            name: .syncAppStorePurchases,
            object: nil
        )
    }
    
    @objc private func handleUserLogin() {
        // 登录成功后同步订阅状态和加载数据
        Task { @MainActor in
            reloadAIConsentForCurrentAccount()
            _ = await syncAIConsentFromServer()
            // 同步后端的 Pro 状态
            if AuthService.shared.isPro {
                isSubscriptionActive = true
                saveSubscriptionStatus()
            }
            
            await UserProfileManager.shared.loadJobIntentionFromServer()
            if shouldRestoreResumeLibraryFromServer() {
                await syncResumeLibraryFromServer()
            } else {
                print("[DataManager] 本地简历缓存有效，跳过云端恢复")
            }
            await loadDataFromServer()
        }
    }

    @objc private func handleUserLogout() {
        Task { @MainActor in
            reloadAIConsentForCurrentAccount()
        }
    }
    
    @objc private func handleSyncAppStorePurchases() {
        // 同步 App Store 购买信息到服务器
        Task { @MainActor in
            await storeKitManager.syncPurchasesToServer()
        }
    }
    
    @MainActor
    private func setupStoreKitObserver() {
        guard !JobPalUITestConfiguration.isEnabled else { return }
        storeKitManager.$purchasedProductIDs
            .map { !$0.isEmpty }
            .assign(to: &$isSubscriptionActive)
    }

    private func currentAIConsentAccountKey() -> String {
        guard AuthService.shared.isLoggedIn else {
            return "guest"
        }

        if let userId = AuthService.shared.userId {
            return "uid_\(userId)"
        }
        if let phone = AuthService.shared.phone, !phone.isEmpty {
            return "phone_\(phone)"
        }
        if let appleUserId = AuthService.shared.appleUserId, !appleUserId.isEmpty {
            return "apple_\(appleUserId)"
        }
        return "logged_in"
    }

    private func aiConsentStorageKeys() -> (consentKey: String, dateKey: String) {
        let suffix = currentAIConsentAccountKey()
        return ("\(aiConsentBaseKey)_\(suffix)", "\(aiConsentDateBaseKey)_\(suffix)")
    }

    func reloadAIConsentForCurrentAccount() {
        let scope = currentAIConsentAccountKey()
        let keys = aiConsentStorageKeys()
        isReloadingAIConsent = true
        if defaults.object(forKey: keys.consentKey) != nil {
            aiConsent = defaults.bool(forKey: keys.consentKey)
            aiConsentDate = defaults.object(forKey: keys.dateKey) as? Date
        } else if scope == "guest" {
            // 兼容旧版本设备级存储（仅游客态）
            aiConsent = defaults.bool(forKey: aiConsentBaseKey)
            aiConsentDate = defaults.object(forKey: aiConsentDateBaseKey) as? Date
        } else {
            aiConsent = false
            aiConsentDate = nil
        }
        if !aiConsent {
            aiConsentDate = nil
        }
        isReloadingAIConsent = false
    }

    private func parseISO8601Date(_ value: String?) -> Date? {
        guard let value, !value.isEmpty else { return nil }
        if let date = iso8601FormatterWithFractionalSeconds.date(from: value) {
            return date
        }
        return iso8601Formatter.date(from: value)
    }

    private func iso8601String(from date: Date) -> String {
        return iso8601FormatterWithFractionalSeconds.string(from: date)
    }

    @MainActor
    private func applyServerAIConsent(consent: Bool, dateString: String?) {
        aiConsent = consent
        if consent {
            if let serverDate = parseISO8601Date(dateString) {
                aiConsentDate = serverDate
            } else if aiConsentDate == nil {
                aiConsentDate = Date()
            }
        } else {
            aiConsentDate = nil
        }
    }

    @MainActor
    func syncAIConsentFromServer() async -> Bool {
        guard AuthService.shared.isLoggedIn,
              let token = AuthService.shared.token else {
            reloadAIConsentForCurrentAccount()
            return false
        }

        do {
            let url = URL(string: "\(apiBase)/auth/user/profile")!
            var request = URLRequest(url: url)
            request.httpMethod = "GET"
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.timeoutInterval = 10

            let (data, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse,
                  httpResponse.statusCode == 200 else {
                return false
            }

            let profile = try JSONDecoder().decode(AIConsentProfileResponse.self, from: data)
            guard let consent = profile.ai_consent else {
                return false
            }
            applyServerAIConsent(consent: consent, dateString: profile.ai_consent_date)
            return true
        } catch {
            print("[DataManager] 同步 AI 同意状态失败: \(error.localizedDescription)")
            return false
        }
    }

    @MainActor
    func setAIConsentWithServerSync(_ consent: Bool) async -> Bool {
        aiConsent = consent
        let localDateString = aiConsentDate.map { iso8601String(from: $0) }

        guard AuthService.shared.isLoggedIn,
              let token = AuthService.shared.token else {
            return true
        }

        do {
            let url = URL(string: "\(apiBase)/auth/user/profile")!
            var request = URLRequest(url: url)
            request.httpMethod = "PUT"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.timeoutInterval = 10

            var body: [String: Any] = ["ai_consent": consent]
            body["ai_consent_date"] = consent ? (localDateString ?? iso8601String(from: Date())) : NSNull()
            request.httpBody = try JSONSerialization.data(withJSONObject: body)

            let (data, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse,
                  httpResponse.statusCode == 200 else {
                return false
            }

            if let serverResult = try? JSONDecoder().decode(AIConsentUpdateResponse.self, from: data),
               let serverConsent = serverResult.ai_consent {
                applyServerAIConsent(consent: serverConsent, dateString: serverResult.ai_consent_date)
            }
            return true
        } catch {
            print("[DataManager] 更新 AI 同意状态失败: \(error.localizedDescription)")
            return false
        }
    }
    
    // MARK: - Server Sync
    
    /// 从服务器加载数据
    @MainActor
    func loadDataFromServer() async {
        guard TrackerFeatureFlags.databaseSync, externalServicesEnabled, localReadErrors.isEmpty else { return }
        guard AuthService.shared.isLoggedIn,
              let token = AuthService.shared.token else {
            return
        }
        
        isSyncingFromServer = true
        defer { isSyncingFromServer = false }
        
        do {
            let url = URL(string: "\(apiBase)/sync/download")!
            var request = URLRequest(url: url)
            request.httpMethod = "GET"
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.timeoutInterval = 30
            
            let (data, response) = try await URLSession.shared.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse,
                  httpResponse.statusCode == 200 else {
                print("[DataManager] 从服务器加载数据失败: HTTP 错误")
                return
            }
            
            let syncData = try JSONDecoder().decode(SyncDataResponse.self, from: data)
            
            // 合并服务器数据到本地
            if !syncData.jobs.isEmpty {
                mergeJobsFromServer(syncData.jobs)
            }
            
            print("[DataManager] 从服务器加载数据成功: \(syncData.jobs.count) 个职位")
        } catch {
            print("[DataManager] 从服务器加载数据错误: \(error.localizedDescription)")
        }
    }
    
    /// 上传数据到服务器
    @MainActor
    func uploadDataToServer() async {
        guard TrackerFeatureFlags.databaseSync, externalServicesEnabled, localReadErrors.isEmpty else { return }
        guard AuthService.shared.isLoggedIn,
              let token = AuthService.shared.token else {
            return
        }
        
        do {
            let url = URL(string: "\(apiBase)/sync/upload")!
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.timeoutInterval = 30
            
            let syncData = SyncDataUpload(
                jobs: jobs.map { $0.toSyncDict() },
                resumes: [],
                mbtiResults: [],
                savedJobIds: [],
                settings: [:],
                syncTime: ISO8601DateFormatter().string(from: Date())
            )
            
            request.httpBody = try JSONEncoder().encode(syncData)
            
            let (_, response) = try await URLSession.shared.data(for: request)
            
            if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 {
                print("[DataManager] 数据上传到服务器成功")
            }
        } catch {
            print("[DataManager] 数据上传到服务器错误: \(error.localizedDescription)")
        }
    }
    
    private func mergeJobsFromServer(_ serverJobs: [[String: Any]]) {
        guard localReadErrors.isEmpty else { return }
        // 将服务器数据转换为 Job 对象并合并
        for jobDict in serverJobs {
            if let job = Job.fromSyncDict(jobDict) {
                // 检查本地是否已存在
                if !jobs.contains(where: { $0.id == job.id }) {
                    jobs.append(job)
                }
            }
        }
        saveJobs()
    }
    
    // MARK: - 数据持久化
    
    func loadData() {
        loadJobs()
        loadInterviews()
        loadResumes()
        loadPublicTrackData()
    }

    /// Retry reads as a group so a damaged store stays read-only until all records can be loaded.
    func retryLocalRead() -> Bool {
        guard !localReadErrors.isEmpty else { return true }
        let decoder = JSONDecoder()
        decoder.userInfo[.localDocumentsDirectory] = localDocumentsDirectory
        let jobData = defaults.data(forKey: jobsKey)
        let interviewData = defaults.data(forKey: interviewsKey)
        let resumeData = defaults.data(forKey: resumesKey)
        guard !localReadErrors.contains(jobsKey) || jobData != nil,
              !localReadErrors.contains(interviewsKey) || interviewData != nil,
              !localReadErrors.contains(resumesKey) || resumeData != nil else { return false }
        do {
            let loadedJobs = try jobData.map { try decoder.decode([Job].self, from: $0) } ?? []
            let loadedInterviews = try interviewData.map { try decoder.decode([Interview].self, from: $0) } ?? []
            let loadedResumes = try resumeData.map { try decoder.decode([Resume].self, from: $0) } ?? []
            jobs = loadedJobs
            interviews = loadedInterviews
            resumes = loadedResumes
            localReadErrors = []
            migrateJobsToTrackerV2IfNeeded()
            ensureDefaultResume()
            return true
        } catch {
            return false
        }
    }
    
    private func saveSubscriptionStatus() {
        defaults.set(isSubscriptionActive, forKey: subscriptionKey)
    }
    
    private func loadJobs() {
        if let data = defaults.data(forKey: jobsKey) {
            do {
                if defaults.data(forKey: trackerBackupKey) == nil {
                    defaults.set(data, forKey: trackerBackupKey)
                }
                let decoder = JSONDecoder()
                jobs = try decoder.decode([Job].self, from: data)
                migrateJobsToTrackerV2IfNeeded()
            } catch {
                print("加载职位数据失败: \(error.localizedDescription)")
                localReadErrors.insert(jobsKey)
                jobs = []
            }
        }
    }

    private func migrateJobsToTrackerV2IfNeeded() {
        guard canRunTrackerMigration else { return }
        var changed = false
        for index in jobs.indices where jobs[index].migrationVersion < trackerMigrationVersion {
            let stage = ApplicationStage.migrated(from: jobs[index].status)
            let effectiveAt = jobs[index].statusUpdatedAt ?? jobs[index].applicationDate ?? jobs[index].createdAt
            if jobs[index].applicationEvents.isEmpty {
                jobs[index].applicationEvents.append(ApplicationEvent(
                    applicationID: jobs[index].id,
                    eventType: .migration,
                    occurredAt: effectiveAt,
                    stageEffectiveAt: effectiveAt,
                    sourceType: .migration,
                    summary: "legacy:\(jobs[index].status.rawValue)",
                    stage: stage
                ))
            }
            jobs[index].detailedStage = stage
            jobs[index].migrationVersion = trackerMigrationVersion
            jobs[index].syncMetadata.revision += 1
            jobs[index].syncMetadata.mutationID = UUID()
            jobs[index].syncMetadata.modifiedAt = Date()
            changed = true
        }
        if changed { saveJobs() }
    }
    
    private func loadInterviews() {
        if let data = defaults.data(forKey: interviewsKey) {
            do {
                let decoder = JSONDecoder()
                interviews = try decoder.decode([Interview].self, from: data)
            } catch {
                print("加载面试数据失败: \(error.localizedDescription)")
                localReadErrors.insert(interviewsKey)
                interviews = []
            }
        }
    }
    
    private func saveJobs() {
        guard localReadErrors.isEmpty else { return }
        do {
            let encoder = JSONEncoder()
            let data = try encoder.encode(jobs)
            defaults.set(data, forKey: jobsKey)
        } catch {
            print("保存职位数据失败: \(error.localizedDescription)")
        }
    }
    
    private func saveInterviews() {
        guard localReadErrors.isEmpty else { return }
        do {
            let encoder = JSONEncoder()
            let data = try encoder.encode(interviews)
            defaults.set(data, forKey: interviewsKey)
        } catch {
            print("保存面试数据失败: \(error.localizedDescription)")
        }
    }
    
    private func loadResumes() {
        if let data = defaults.data(forKey: resumesKey) {
            do {
                let decoder = JSONDecoder()
                decoder.userInfo[.localDocumentsDirectory] = localDocumentsDirectory
                resumes = try decoder.decode([Resume].self, from: data)
                
                // 如果只有一个简历且没有设置默认，自动设为默认
                ensureDefaultResume()
            } catch {
                print("加载简历数据失败: \(error.localizedDescription)")
                localReadErrors.insert(resumesKey)
                resumes = []
            }
        }
    }
    
    private func saveResumes() {
        guard localReadErrors.isEmpty else { return }
        do {
            let encoder = JSONEncoder()
            let data = try encoder.encode(resumes)
            defaults.set(data, forKey: resumesKey)
        } catch {
            print("保存简历数据失败: \(error.localizedDescription)")
        }
    }

    private func loadPublicTrackData() {
        loadPublicOpportunities()
        loadPublicExams()
        loadPublicTimelineEvents()
        loadPublicFollows()
        loadPublicProfilePreference()
        rebuildOpportunityTimelineEvents()
    }

    private func loadPublicOpportunities() {
        if let data = defaults.data(forKey: publicOpportunitiesKey) {
            do {
                let decoder = JSONDecoder()
                publicOpportunities = try decoder.decode([PublicOpportunity].self, from: data)
            } catch {
                print("加载考公岗位数据失败: \(error.localizedDescription)")
                publicOpportunities = []
            }
        }
    }

    private func savePublicOpportunities() {
        do {
            let encoder = JSONEncoder()
            let data = try encoder.encode(publicOpportunities)
            defaults.set(data, forKey: publicOpportunitiesKey)
        } catch {
            print("保存考公岗位数据失败: \(error.localizedDescription)")
        }
    }

    private func loadPublicExams() {
        if let data = defaults.data(forKey: publicExamsKey) {
            do {
                let decoder = JSONDecoder()
                publicExams = try decoder.decode([PublicExam].self, from: data)
            } catch {
                print("加载考试数据失败: \(error.localizedDescription)")
                publicExams = []
            }
        }
    }

    private func savePublicExams() {
        do {
            let encoder = JSONEncoder()
            let data = try encoder.encode(publicExams)
            defaults.set(data, forKey: publicExamsKey)
        } catch {
            print("保存考试数据失败: \(error.localizedDescription)")
        }
    }

    private func loadPublicTimelineEvents() {
        if let data = defaults.data(forKey: publicTimelineEventsKey) {
            do {
                let decoder = JSONDecoder()
                publicTimelineEvents = try decoder.decode([PublicTimelineEvent].self, from: data)
            } catch {
                print("加载考试时间线失败: \(error.localizedDescription)")
                publicTimelineEvents = []
            }
        }
    }

    private func savePublicTimelineEvents() {
        do {
            let encoder = JSONEncoder()
            let data = try encoder.encode(publicTimelineEvents)
            defaults.set(data, forKey: publicTimelineEventsKey)
        } catch {
            print("保存考试时间线失败: \(error.localizedDescription)")
        }
    }

    private func loadPublicFollows() {
        if let data = defaults.data(forKey: publicFollowsKey) {
            do {
                let decoder = JSONDecoder()
                publicFollows = try decoder.decode([PublicFollow].self, from: data)
            } catch {
                print("加载关注关系失败: \(error.localizedDescription)")
                publicFollows = []
            }
        }
    }

    private func savePublicFollows() {
        do {
            let encoder = JSONEncoder()
            let data = try encoder.encode(publicFollows)
            defaults.set(data, forKey: publicFollowsKey)
        } catch {
            print("保存关注关系失败: \(error.localizedDescription)")
        }
    }

    private func loadPublicProfilePreference() {
        if let data = defaults.data(forKey: publicPreferenceKey) {
            do {
                let decoder = JSONDecoder()
                publicProfilePreference = try decoder.decode(PublicProfilePreference.self, from: data)
            } catch {
                print("加载考公偏好失败: \(error.localizedDescription)")
                publicProfilePreference = PublicProfilePreference()
            }
        }
    }

    private func savePublicProfilePreference() {
        do {
            let encoder = JSONEncoder()
            let data = try encoder.encode(publicProfilePreference)
            defaults.set(data, forKey: publicPreferenceKey)
        } catch {
            print("保存考公偏好失败: \(error.localizedDescription)")
        }
    }

    // MARK: - 职位管理
    
    // 检查是否可以添加新职位
    func canAddNewJob() -> Bool {
        MembershipPolicy.canAddJob(jobs: jobs, isSubscriptionActive: isSubscriptionActive)
    }
    
    // 获取剩余可创建的职位数量
    func getRemainingJobCount() -> Int {
        MembershipPolicy.remainingJobCount(jobs: jobs, isSubscriptionActive: isSubscriptionActive)
    }
    
    @discardableResult
    func addJob(_ job: Job) -> Bool {
        guard localReadErrors.isEmpty,
              !jobs.contains(where: { $0.id == job.id }),
              job.isArchived || canAddNewJob() else { return false }
        var trackedJob = job
        if trackedJob.applicationEvents.isEmpty {
            let now = trackedJob.statusUpdatedAt ?? trackedJob.applicationDate ?? trackedJob.createdAt
            trackedJob.applicationEvents.append(ApplicationEvent(applicationID: trackedJob.id, eventType: .manualStageSet, occurredAt: now, stageEffectiveAt: now, sourceType: .manual, summary: trackedJob.detailedStage.displayName, stage: trackedJob.detailedStage))
        }
        jobs.append(trackedJob)
        saveJobs()
        syncJobToCloud(trackedJob)
        triggerDebouncedSync()
        return true
    }
    
    func updateJob(_ job: Job) {
        guard localReadErrors.isEmpty else { return }
        if let index = jobs.firstIndex(where: { $0.id == job.id }) {
            var trackedJob = job
            let previous = jobs[index]
            guard !previous.isArchived || trackedJob.isArchived || canAddNewJob() else { return }
            if previous.status != trackedJob.status && previous.applicationEvents.count == trackedJob.applicationEvents.count {
                let stage = ApplicationStage.migrated(from: trackedJob.status)
                let now = trackedJob.statusUpdatedAt ?? Date()
                trackedJob.detailedStage = stage
                trackedJob.applicationEvents.append(ApplicationEvent(applicationID: trackedJob.id, eventType: .manualStageSet, occurredAt: now, stageEffectiveAt: now, sourceType: .manual, summary: stage.displayName, stage: stage))
            }
            trackedJob.resumeVersionID = trackedJob.resumeVersionID ?? trackedJob.selectedResumeId
            trackedJob.nextActionID = trackedJob.nextAction?.id
            trackedJob.syncMetadata.revision = max(previous.syncMetadata.revision + 1, trackedJob.syncMetadata.revision)
            trackedJob.syncMetadata.mutationID = UUID()
            trackedJob.syncMetadata.modifiedAt = Date()
            jobs[index] = trackedJob
            saveJobs()
            syncJobToCloud(trackedJob)
            triggerDebouncedSync()
        }
    }

    func deleteJobDescriptionSnapshot(for jobID: UUID) {
        guard localReadErrors.isEmpty else { return }
        guard var job = getJob(byId: jobID), job.jobDescriptionSnapshot != nil else { return }
        job.jobDescriptionSnapshot = nil
        job.snapshotCapturedAt = nil
        updateJob(job)
    }

    /// 原生编辑器预先编码再发布，保留编辑器已经生成的精确阶段事件。
    func commitLocalJob(_ job: Job) throws {
        guard localReadErrors.isEmpty else { throw LocalJobError.unreadableStore }
        var value = job
        var updated = jobs
        let wasActive = updated.contains { $0.id == value.id && !$0.isArchived }
        guard wasActive || value.isArchived || canAddNewJob() else { throw LocalJobError.quota }
        if let index = updated.firstIndex(where: { $0.id == value.id }) {
            value.syncMetadata.revision = max(value.syncMetadata.revision, updated[index].syncMetadata.revision + 1)
            value.syncMetadata.mutationID = UUID()
            value.syncMetadata.modifiedAt = Date()
            updated[index] = value
        } else { updated.append(value) }
        let bytes = try JSONEncoder().encode(updated)
        defaults.set(bytes, forKey: jobsKey)
        jobs = updated
        syncJobToCloud(value)
        triggerDebouncedSync()
    }

    /// Detach every record in one encoded update before a workflow is removed.
    func detachLocalWorkflow(_ workflowID: UUID) throws {
        guard localReadErrors.isEmpty else { throw LocalJobError.unreadableStore }
        var updated = jobs
        var changed: [Job] = []
        for index in updated.indices where updated[index].customWorkflowID == workflowID {
            updated[index].customWorkflowID = nil
            updated[index].customStageID = nil
            updated[index].syncMetadata.revision += 1
            updated[index].syncMetadata.mutationID = UUID()
            updated[index].syncMetadata.modifiedAt = Date()
            changed.append(updated[index])
        }
        let bytes = try JSONEncoder().encode(updated)
        defaults.set(bytes, forKey: jobsKey)
        jobs = updated
        for job in changed { syncJobToCloud(job) }
        triggerDebouncedSync()
    }

    func removeUnreferencedJobImages(_ paths: [String]) {
        let root = localDocumentsDirectory.appendingPathComponent("JobDescriptionImages", isDirectory: true).standardizedFileURL.resolvingSymlinksInPath()
        guard root.deletingLastPathComponent() == localDocumentsDirectory.standardizedFileURL.resolvingSymlinksInPath() else { return }
        let referenced = Set(jobs.flatMap { $0.descriptionImagePaths ?? [] })
        for name in paths where LocalJobEditor.safeFilename(name) && !referenced.contains(name) {
            let url = root.appendingPathComponent(name)
            guard url.resolvingSymlinksInPath().deletingLastPathComponent() == root else { continue }
            try? FileManager.default.removeItem(at: url)
        }
    }

    func setStage(_ stage: ApplicationStage, for jobID: UUID, source: ApplicationEventSourceType = .manual) {
        guard localReadErrors.isEmpty else { return }
        guard let index = jobs.firstIndex(where: { $0.id == jobID }) else { return }
        let now = Date()
        jobs[index].applicationEvents.append(ApplicationEvent(
            applicationID: jobID,
            eventType: source == .manual ? .manualStageSet : (stageEventType(stage)),
            occurredAt: now,
            stageEffectiveAt: now,
            sourceType: source,
            summary: stage.displayName,
            stage: stage
        ))
        jobs[index].detailedStage = ApplicationEventReducer.projectedStage(events: jobs[index].applicationEvents, fallback: stage)
        jobs[index].status = jobs[index].detailedStage.legacyStatus
        if stage == .applied && jobs[index].applicationDate == nil {
            jobs[index].applicationDate = now
        }
        jobs[index].statusUpdatedAt = now
        touchJob(at: index)
        let changedJob = jobs[index]
        saveJobs()
        syncJobToCloud(changedJob)
        triggerDebouncedSync()
    }

    @MainActor
    @discardableResult
    func acceptMailCandidate(
        _ candidateID: UUID,
        selectedJobID: UUID? = nil,
        company: String? = nil,
        position: String? = nil,
        eventType overrideEventType: ApplicationEventType? = nil,
        useSuggestedJob: Bool = true,
        rescheduleInterviewID: UUID? = nil,
        rescheduleStart: Date? = nil,
        mailManager suppliedMailManager: MailTrackingManager? = nil
    ) -> Bool {
        guard localReadErrors.isEmpty else { return false }
        let mailManager = suppliedMailManager ?? MailTrackingManager.shared
        guard let candidate = mailManager.candidate(id: candidateID), candidate.state == .pending else { return false }
        // A retry after candidate cleanup failed must not append the same mail twice.
        if jobs.contains(where: { $0.applicationEvents.contains(where: { $0.sourceMessageHash == candidate.sourceMessageHash }) }) {
            mailManager.removeCandidate(id: candidateID)
            return true
        }
        let eventType = overrideEventType ?? candidate.suggestedEventType ?? .note
        let stage = eventType.projectedStage
        let targetID = selectedJobID ?? (useSuggestedJob ? candidate.suggestedApplicationID : nil)
        if let targetID {
            guard jobs.contains(where: { $0.id == targetID && !$0.isArchived }) else { return false }
        } else if !canAddNewJob() { return false }
        let rescheduled: Interview?
        if let rescheduleInterviewID {
            guard eventType == .interviewRescheduled, let targetID, let rescheduleStart,
                  let original = getInterview(byId: rescheduleInterviewID), original.jobId == targetID,
                  let updated = original.rescheduled(to: rescheduleStart) else { return false }
            rescheduled = updated
        } else {
            rescheduled = nil
        }
        let acceptedAt = Date()

        if let targetID, let index = jobs.firstIndex(where: { $0.id == targetID }) {
            var changed = jobs[index]
            let dueDate = rescheduleStart ?? candidate.suggestedDueAt
            let shouldScheduleReminder = changed.nextAction == nil && dueDate != nil
            let event = ApplicationEvent(
                applicationID: targetID,
                eventType: eventType,
                occurredAt: candidate.suggestedOccurredAt ?? candidate.receivedAt,
                stageEffectiveAt: stage == nil ? nil : acceptedAt,
                sourceType: .confirmedMail,
                sourceLineageID: candidate.sourceLineageID,
                sourceMessageHash: candidate.sourceMessageHash,
                summary: candidate.summary,
                confidence: candidate.classificationConfidence,
                stage: stage
            )
            changed.applicationEvents.append(event)
            if stage != nil {
                if let customStage = mappedCustomStage(for: eventType, job: changed) {
                    changed.customStageID = customStage.id
                    changed.status = customStage.legacyStatus
                    changed.detailedStage = ApplicationStage.migrated(from: customStage.legacyStatus)
                } else {
                    changed.detailedStage = ApplicationEventReducer.projectedStage(events: changed.applicationEvents, fallback: changed.detailedStage)
                    changed.status = changed.detailedStage.legacyStatus
                }
                changed.statusUpdatedAt = acceptedAt
            }
            if let dueAt = dueDate, changed.nextAction == nil {
                changed.nextAction = suggestedNextAction(for: eventType, applicationID: targetID, dueAt: dueAt, sourceEventID: event.id)
                changed.nextActionID = changed.nextAction?.id
            }
            do { try commitLocalJob(changed) }
            catch { return false }
            if let rescheduled { updateInterview(rescheduled) }
            if shouldScheduleReminder, let action = changed.nextAction {
                NextActionNotificationManager.schedule(action, company: changed.companyName, position: changed.position) { [weak self] identifiers in
                    DispatchQueue.main.async {
                        guard let self, let jobIndex = self.jobs.firstIndex(where: { $0.id == targetID }), self.jobs[jobIndex].nextAction == action else {
                            NextActionNotificationManager.cancel(identifiers)
                            return
                        }
                        self.jobs[jobIndex].nextAction?.notificationIDs = identifiers
                        self.saveJobs()
                    }
                }
            }
        } else {
            let resolvedCompany = (company ?? candidate.suggestedCompany ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedPosition = (position ?? candidate.suggestedPosition ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !resolvedCompany.isEmpty, !resolvedPosition.isEmpty else { return false }
            let jobID = UUID()
            let resolvedStage = stage ?? .saved
            let event = ApplicationEvent(
                applicationID: jobID,
                eventType: eventType,
                occurredAt: candidate.suggestedOccurredAt ?? candidate.receivedAt,
                stageEffectiveAt: stage == nil ? nil : acceptedAt,
                sourceType: .confirmedMail,
                sourceLineageID: candidate.sourceLineageID,
                sourceMessageHash: candidate.sourceMessageHash,
                summary: candidate.summary,
                confidence: candidate.classificationConfidence,
                stage: stage
            )
            let action = candidate.suggestedDueAt.map { suggestedNextAction(for: eventType, applicationID: jobID, dueAt: $0, sourceEventID: event.id) }
            let job = Job(
                id: jobID,
                companyName: resolvedCompany,
                position: resolvedPosition,
                status: resolvedStage.legacyStatus,
                applicationDate: candidate.receivedAt,
                salary: "",
                workflowTemplateID: .international,
                detailedStage: resolvedStage,
                sourceType: .other,
                nextActionID: action?.id,
                applicationEvents: [event],
                nextAction: action
            )
            do { try commitLocalJob(job) }
            catch { return false }
            if let action {
                NextActionNotificationManager.schedule(action, company: resolvedCompany, position: resolvedPosition) { identifiers in
                    DispatchQueue.main.async {
                        guard let jobIndex = self.jobs.firstIndex(where: { $0.id == jobID }),
                              self.jobs[jobIndex].nextAction == action else {
                            NextActionNotificationManager.cancel(identifiers)
                            return
                        }
                        self.jobs[jobIndex].nextAction?.notificationIDs = identifiers
                        self.saveJobs()
                    }
                }
            }
        }
        mailManager.removeCandidate(id: candidateID)
        triggerDebouncedSync()
        return true
    }

    @MainActor
    func acceptSafeMailCandidates(_ candidateIDs: [UUID]) -> Int {
        candidateIDs.reduce(0) { count, id in
            guard let candidate = MailTrackingManager.shared.candidate(id: id), !candidate.isHighRisk else { return count }
            return count + (acceptMailCandidate(id) ? 1 : 0)
        }
    }

    private func suggestedNextAction(for eventType: ApplicationEventType, applicationID: UUID, dueAt: Date, sourceEventID: UUID) -> NextAction {
        let title: String
        switch eventType {
        case .assessment: title = "完成在线测评"
        case .interview, .interviewRescheduled, .finalRound: title = "准备并参加面试"
        case .offer: title = "回复 Offer"
        default: title = "跟进招聘进度"
        }
        return NextAction(
            applicationID: applicationID,
            title: title,
            dueAt: dueAt,
            timeZoneIdentifier: TimeZone.current.identifier,
            reminderOffsetsSeconds: [86_400, 3_600],
            sourceEventID: sourceEventID
        )
    }

    @MainActor
    private func mappedCustomStage(for eventType: ApplicationEventType, job: Job) -> CustomWorkflowStage? {
        CustomWorkflowManager.shared.workflow(id: job.customWorkflowID)?.stages
            .filter { $0.mappedEventTypes.contains(eventType) }
            .sorted { $0.order < $1.order }
            .first
    }

    func setNextAction(_ action: NextAction?, for jobID: UUID) {
        guard localReadErrors.isEmpty else { return }
        guard let index = jobs.firstIndex(where: { $0.id == jobID }) else { return }
        guard jobs[index].nextAction != action else { return }
        let previous = jobs[index].nextAction
        if let old = previous { NextActionNotificationManager.cancel(old.notificationIDs) }
        jobs[index].nextAction = action
        jobs[index].nextActionID = action?.id
        let now = Date()
        jobs[index].applicationEvents.append(ApplicationEvent(
            applicationID: jobID,
            eventType: action == nil ? .note : (action?.isCompleted == true ? .nextActionCompleted : (previous == nil ? .nextActionCreated : .note)),
            occurredAt: now,
            sourceType: .manual,
            summary: action?.title ?? "jojo.next.deleted".localized
        ))
        touchJob(at: index)
        saveJobs()
        guard var action else { return }
        let company = jobs[index].companyName
        let position = jobs[index].position
        NextActionNotificationManager.schedule(action, company: company, position: position) { [weak self] identifiers in
            DispatchQueue.main.async {
                guard let self, let jobIndex = self.jobs.firstIndex(where: { $0.id == jobID }), self.jobs[jobIndex].nextAction == action else {
                    NextActionNotificationManager.cancel(identifiers)
                    return
                }
                action.notificationIDs = identifiers
                self.jobs[jobIndex].nextAction = action
                self.saveJobs()
            }
        }
    }

    private func touchJob(at index: Int) {
        jobs[index].syncMetadata.revision += 1
        jobs[index].syncMetadata.mutationID = UUID()
        jobs[index].syncMetadata.modifiedAt = Date()
    }

    private func stageEventType(_ stage: ApplicationStage) -> ApplicationEventType {
        switch stage {
        case .saved: return .saved
        case .applied: return .applied
        case .assessment: return .assessment
        case .recruiterScreen: return .recruiterScreen
        case .groupInterview, .interview, .firstRound, .secondRound: return .interview
        case .finalRound: return .finalRound
        case .offer: return .offer
        case .rejected: return .rejected
        case .withdrawn: return .withdrawn
        }
    }
    
    // 更新职位但保持原有状态（用于避免触发列表刷新导致页面退出）
    func updateJobWithoutStatusChange(_ job: Job) {
        guard localReadErrors.isEmpty else { return }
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
        guard localReadErrors.isEmpty else { return }
        let ids = indexSet.filter { jobs.indices.contains($0) }.map { jobs[$0].id }
        for id in ids { deleteJob(withId: id) }
    }
    
    func deleteJob(withId id: UUID) {
        guard localReadErrors.isEmpty else { return }
        // 获取要删除的职位用于同步
        let jobToDelete = jobs.first { $0.id == id }
        NextActionNotificationManager.cancel(jobToDelete?.nextAction?.notificationIDs ?? [])
        
        // 删除相关面试
        let interviewsToDelete = interviews.filter { $0.jobId == id }
        interviews.removeAll { $0.jobId == id }
        saveInterviews()
        
        // 删除职位
        jobs.removeAll { $0.id == id }
        saveJobs()
        removeUnreferencedJobImages(jobToDelete?.descriptionImagePaths ?? [])
        
        // 同步删除到 CloudKit
        if let job = jobToDelete {
            deleteJobFromCloud(job)
        }
        for interview in interviewsToDelete {
            deleteInterviewFromCloud(interview)
        }
        
        triggerDebouncedSync()
    }
    
    func deleteJob(_ job: Job) {
        guard localReadErrors.isEmpty else { return }
        deleteJob(withId: job.id)
    }
    
    func getJob(byId id: UUID) -> Job? {
        return jobs.first { $0.id == id }
    }

    func switchMode(to mode: JobPalMode) {
        currentMode = mode
    }

    var followedPublicOpportunities: [PublicOpportunity] {
        publicFollows
            .filter { $0.followType == .opportunity }
            .sorted { lhs, rhs in
                if lhs.pinned != rhs.pinned {
                    return lhs.pinned && !rhs.pinned
                }
                return lhs.createdAt > rhs.createdAt
            }
            .compactMap { follow in
                guard let id = follow.opportunityId else { return nil }
                return publicOpportunities.first(where: { $0.id == id })
            }
    }

    var activePublicOpportunities: [PublicOpportunity] {
        publicOpportunities
            .filter { !$0.isArchived }
            .sorted { lhs, rhs in
                if lhs.isPinned != rhs.isPinned {
                    return lhs.isPinned && !rhs.isPinned
                }
                let lhsDate = publicOpportunitySortDate(lhs)
                let rhsDate = publicOpportunitySortDate(rhs)
                return lhsDate < rhsDate
            }
    }

    var followedPublicExams: [PublicExam] {
        publicFollows
            .filter { $0.followType == .exam }
            .sorted { lhs, rhs in
                if lhs.pinned != rhs.pinned {
                    return lhs.pinned && !rhs.pinned
                }
                return lhs.createdAt > rhs.createdAt
            }
            .compactMap { follow in
                guard let id = follow.examId else { return nil }
                return publicExams.first(where: { $0.id == id })
            }
    }

    func getPublicOpportunity(byId id: UUID) -> PublicOpportunity? {
        publicOpportunities.first(where: { $0.id == id })
    }

    func getPublicExam(byId id: UUID) -> PublicExam? {
        publicExams.first(where: { $0.id == id })
    }

    func getTimelineEvents(for opportunityId: UUID) -> [PublicTimelineEvent] {
        publicTimelineEvents
            .filter { $0.opportunityId == opportunityId }
            .sorted { $0.date < $1.date }
    }

    func getUpcomingPublicTimelineEvents(daysAhead: Int = 30) -> [PublicTimelineEvent] {
        let now = Date()
        let horizon = Calendar.current.date(byAdding: .day, value: daysAhead, to: now) ?? now
        return publicTimelineEvents
            .filter { $0.date >= Calendar.current.startOfDay(for: now) && $0.date <= horizon }
            .sorted { $0.date < $1.date }
    }

    func publicEvents(on date: Date) -> [PublicTimelineEvent] {
        publicTimelineEvents
            .filter { Calendar.current.isDate($0.date, inSameDayAs: date) }
            .sorted { $0.date < $1.date }
    }

    func isFollowing(opportunityId: UUID) -> Bool {
        publicFollows.contains { $0.followType == .opportunity && $0.opportunityId == opportunityId }
    }

    func isFollowing(examId: UUID) -> Bool {
        publicFollows.contains { $0.followType == .exam && $0.examId == examId }
    }

    func togglePublicOpportunityFollow(_ opportunity: PublicOpportunity) {
        if let index = publicFollows.firstIndex(where: { $0.followType == .opportunity && $0.opportunityId == opportunity.id }) {
            publicFollows.remove(at: index)
        } else {
            publicFollows.append(
                PublicFollow(
                    id: UUID(),
                    followType: .opportunity,
                    opportunityId: opportunity.id,
                    examId: nil,
                    pinned: false,
                    note: nil,
                    createdAt: Date()
                )
            )
        }
        savePublicFollows()
    }

    func togglePublicExamFollow(_ exam: PublicExam) {
        if let index = publicFollows.firstIndex(where: { $0.followType == .exam && $0.examId == exam.id }) {
            publicFollows.remove(at: index)
        } else {
            publicFollows.append(
                PublicFollow(
                    id: UUID(),
                    followType: .exam,
                    opportunityId: nil,
                    examId: exam.id,
                    pinned: false,
                    note: nil,
                    createdAt: Date()
                )
            )
        }
        savePublicFollows()
    }

    func togglePinnedOpportunity(_ opportunityId: UUID) {
        guard let index = publicOpportunities.firstIndex(where: { $0.id == opportunityId }) else {
            return
        }
        publicOpportunities[index].isPinned.toggle()
        savePublicOpportunities()
    }

    func updatePublicProfilePreference(_ preference: PublicProfilePreference) {
        publicProfilePreference = preference
        savePublicProfilePreference()
    }

    func addPublicOpportunity(_ opportunity: PublicOpportunity) {
        publicOpportunities.append(opportunity)
        savePublicOpportunities()
        rebuildOpportunityTimelineEvents()
    }

    func updatePublicOpportunity(_ opportunity: PublicOpportunity) {
        guard let index = publicOpportunities.firstIndex(where: { $0.id == opportunity.id }) else { return }
        publicOpportunities[index] = opportunity
        savePublicOpportunities()
        rebuildOpportunityTimelineEvents()
    }

    func archivePublicOpportunity(_ opportunityId: UUID) {
        guard let index = publicOpportunities.firstIndex(where: { $0.id == opportunityId }) else { return }
        publicOpportunities[index].isArchived = true
        savePublicOpportunities()
        rebuildOpportunityTimelineEvents()
    }

    func unarchivePublicOpportunity(_ opportunityId: UUID) {
        guard let index = publicOpportunities.firstIndex(where: { $0.id == opportunityId }) else { return }
        publicOpportunities[index].isArchived = false
        savePublicOpportunities()
        rebuildOpportunityTimelineEvents()
    }

    func deletePublicOpportunity(_ opportunityId: UUID) {
        publicOpportunities.removeAll { $0.id == opportunityId }
        publicFollows.removeAll { $0.opportunityId == opportunityId }
        publicTimelineEvents.removeAll { $0.opportunityId == opportunityId }
        savePublicOpportunities()
        savePublicFollows()
        savePublicTimelineEvents()
    }

    private func publicOpportunitySortDate(_ opportunity: PublicOpportunity) -> Date {
        let today = Calendar.current.startOfDay(for: Date())
        let orderedDates = [
            opportunity.applyStartDate,
            opportunity.applyEndDate,
            opportunity.writtenExamDate
        ]
        .compactMap { $0 }
        .sorted()

        if let nextUpcoming = orderedDates.first(where: { $0 >= today }) {
            return nextUpcoming
        }

        return orderedDates.last ?? .distantFuture
    }

    func getArchivedPublicOpportunities() -> [PublicOpportunity] {
        publicOpportunities
            .filter { $0.isArchived }
            .sorted { lhs, rhs in
                let lhsDate = publicOpportunitySortDate(lhs)
                let rhsDate = publicOpportunitySortDate(rhs)
                return lhsDate > rhsDate
            }
    }

    private func rebuildOpportunityTimelineEvents() {
        let preservedStandaloneEvents = publicTimelineEvents.filter { $0.opportunityId == nil }
        let derivedEvents = publicOpportunities
            .filter { !$0.isArchived }
            .flatMap { buildTimelineEvents(for: $0) }
            .sorted { $0.date < $1.date }

        publicTimelineEvents = (preservedStandaloneEvents + derivedEvents)
            .sorted { $0.date < $1.date }
        savePublicTimelineEvents()
    }

    private func buildTimelineEvents(for opportunity: PublicOpportunity) -> [PublicTimelineEvent] {
        var events: [PublicTimelineEvent] = []

        if let applyStartDate = opportunity.applyStartDate {
            events.append(
                PublicTimelineEvent(
                    id: UUID(),
                    opportunityId: opportunity.id,
                    examId: nil,
                    title: "\(opportunity.title) 报名开始",
                    type: .registrationOpen,
                    date: applyStartDate,
                    endDate: nil,
                    note: opportunity.organizationName,
                    isReminderEnabled: true
                )
            )
        }

        if let applyEndDate = opportunity.applyEndDate {
            events.append(
                PublicTimelineEvent(
                    id: UUID(),
                    opportunityId: opportunity.id,
                    examId: nil,
                    title: "\(opportunity.title) 报名截止",
                    type: .registrationDeadline,
                    date: applyEndDate,
                    endDate: nil,
                    note: opportunity.organizationName,
                    isReminderEnabled: true
                )
            )
        }

        if let writtenExamDate = opportunity.writtenExamDate {
            events.append(
                PublicTimelineEvent(
                    id: UUID(),
                    opportunityId: opportunity.id,
                    examId: nil,
                    title: "\(opportunity.title) 笔试",
                    type: .writtenExam,
                    date: writtenExamDate,
                    endDate: nil,
                    note: opportunity.organizationName,
                    isReminderEnabled: true
                )
            )
        }

        return events
    }
    
    // MARK: - 面试管理
    
    func addInterview(_ interview: Interview) {
        guard localReadErrors.isEmpty else { return }
        guard jobs.contains(where: { $0.id == interview.jobId }),
              !interviews.contains(where: { $0.id == interview.id }) else { return }
        interviews.append(interview)
        saveInterviews()
        syncInterviewToCloud(interview)
        
        // 同时更新Job对象中的interviews数组
        if let jobIndex = jobs.firstIndex(where: { $0.id == interview.jobId }) {
            var updatedJob = jobs[jobIndex]
            if let existing = updatedJob.interviews.firstIndex(where: { $0.id == interview.id }) {
                updatedJob.interviews[existing] = interview
            } else { updatedJob.interviews.append(interview) }
            jobs[jobIndex] = updatedJob
            saveJobs()
            syncJobToCloud(updatedJob)
        }
        
        // 如果添加了面试，自动更新职位状态为"面试中"
        if let index = jobs.firstIndex(where: { $0.id == interview.jobId }) {
            if jobs[index].status == .wishlist || jobs[index].status == .applied {
                setStage(.interview, for: interview.jobId)
            }
        }
        
        triggerDebouncedSync()
    }
    
    func recordInterviewResult(_ result: InterviewResult, for interviewID: UUID) {
        guard localReadErrors.isEmpty else { return }
        guard var interview = getInterview(byId: interviewID) else { return }
        interview.result = result
        interview.status = .completed
        updateInterview(interview)
        if result == .failure, let job = getJob(byId: interview.jobId),
           job.detailedStage != .withdrawn, job.detailedStage != .rejected {
            setStage(.rejected, for: job.id)
        }
    }

    /// 恢复安排或取消时清除结果，避免同一场面试同时显示成功与待参加。
    func setInterviewStatus(_ status: InterviewStatus, for interviewID: UUID) {
        guard localReadErrors.isEmpty else { return }
        guard var interview = getInterview(byId: interviewID) else { return }
        interview.status = status
        if status != .completed { interview.result = .none }
        updateInterview(interview)
    }

    func updateInterview(_ interview: Interview) {
        guard localReadErrors.isEmpty else { return }
        if let index = interviews.firstIndex(where: { $0.id == interview.id }) {
            interviews[index] = interview
            saveInterviews()
            syncInterviewToCloud(interview)
            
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
                syncJobToCloud(updatedJob)
            }
        }
        
        triggerDebouncedSync()
    }
    func deleteInterview(at indexSet: IndexSet) {
        guard localReadErrors.isEmpty else { return }
        // 从 Job的interviews数组中删除面试记录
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
        
        triggerDebouncedSync()
    }
    
    func deleteInterview(withId id: UUID) {
        guard localReadErrors.isEmpty else { return }
        // 找到要删除的面试记录
        if let interview = interviews.first(where: { $0.id == id }) {
            let jobId = interview.jobId
            
            // 从 Job的interviews数组中删除面试记录
            if let jobIndex = jobs.firstIndex(where: { $0.id == jobId }) {
                var updatedJob = jobs[jobIndex]
                updatedJob.interviews.removeAll { $0.id == id }
                jobs[jobIndex] = updatedJob
                saveJobs()
                syncJobToCloud(updatedJob)
            }
            
            // 同步删除到 CloudKit
            deleteInterviewFromCloud(interview)
        }
        
        // 删除面试记录
        interviews.removeAll { $0.id == id }
        saveInterviews()
        
        triggerDebouncedSync()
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
        MembershipPolicy.canAddResume(resumes: resumes, isSubscriptionActive: isSubscriptionActive)
    }
    
    // 获取剩余可创建的简历数量
    func getRemainingResumeCount() -> Int {
        MembershipPolicy.remainingResumeCount(resumes: resumes, isSubscriptionActive: isSubscriptionActive)
    }
    
    func canUseDatabaseSync() -> Bool {
        return AuthService.shared.isLoggedIn
    }
    
    func addResume(_ resume: Resume) {
        guard localReadErrors.isEmpty, canAddNewResume() else { return }
        guard !resumes.contains(where: { $0.id == resume.id }) else { return }
        var newResume = resume
        
        // 如果是第一个简历，自动设为默认
        if resumes.isEmpty {
            newResume.isDefault = true
        }
        
        resumes.append(newResume)
        saveResumes()
        syncResumeToCloud(newResume)
        syncResumeLibraryToServer()
        triggerDebouncedSync()
    }
    
    func updateResume(_ resume: Resume) {
        guard localReadErrors.isEmpty else { return }
        if let index = resumes.firstIndex(where: { $0.id == resume.id }) {
            resumes[index] = resume
            saveResumes()
            syncResumeToCloud(resume)
            syncResumeLibraryToServer()
            triggerDebouncedSync()
        }
    }

    /// 简历导入使用可抛错的提交，避免文件写入失败后仍显示保存成功。
    func commitLocalResume(_ resume: Resume) throws {
        guard localReadErrors.isEmpty else { throw LocalResumeError.unreadableStore }
        var updated = resumes
        if let index = updated.firstIndex(where: { $0.id == resume.id }) { updated[index] = resume }
        else {
            guard canAddNewResume() else { throw LocalResumeError.quota }
            updated.append(resume)
        }
        let bytes = try JSONEncoder().encode(updated)
        defaults.set(bytes, forKey: resumesKey)
        resumes = updated
        syncResumeToCloud(resume)
        syncResumeLibraryToServer()
        triggerDebouncedSync()
    }

    /// 仅清理 App 自有且没有其他简历引用的文件；外部原件和符号链接目标不删除。
    func removeUnreferencedResumeFile(_ url: URL) {
        guard url.isFileURL else { return }
        let path = url.standardizedFileURL.resolvingSymlinksInPath()
        let root = localDocumentsDirectory.standardizedFileURL.resolvingSymlinksInPath()
        guard path.deletingLastPathComponent() == root,
              !resumes.contains(where: { $0.fileURL?.standardizedFileURL.resolvingSymlinksInPath() == path }) else { return }
        try? FileManager.default.removeItem(at: url)
    }
    
    func deleteResume(withId id: UUID) {
        guard localReadErrors.isEmpty else { return }
        // 获取要删除的简历用于同步
        let resumeToDelete = resumes.first { $0.id == id }
        
        // 删除简历记录
        resumes.removeAll { $0.id == id }
        
        // 确保还有默认简历
        ensureDefaultResume()
        
        // 同步清除两种关联字段，避免详情和备份继续引用已删除的简历。
        var changedJobs = false
        for index in jobs.indices {
            if jobs[index].selectedResumeId == id { jobs[index].selectedResumeId = nil; changedJobs = true }
            if jobs[index].resumeVersionID == id { jobs[index].resumeVersionID = nil; changedJobs = true }
        }
        if changedJobs { saveJobs() }

        saveResumes()
        if let fileURL = resumeToDelete?.fileURL { removeUnreferencedResumeFile(fileURL) }
        
        // 同步删除到 CloudKit
        if let resume = resumeToDelete {
            deleteResumeFromCloud(resume)
        }
        syncResumeLibraryToServer()
        
        triggerDebouncedSync()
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
        guard localReadErrors.isEmpty else { return }
        guard resumes.contains(where: { $0.id == id }) else { return }
        // 先取消所有简历的默认状态
        for i in 0..<resumes.count {
            resumes[i].isDefault = false
        }
        
        // 将指定简历设为默认
        if let index = resumes.firstIndex(where: { $0.id == id }) {
            resumes[index].isDefault = true
        }
        
        saveResumes()
        syncResumeLibraryToServer()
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
        guard localReadErrors.isEmpty else { return }
        var updatedJob = job
        updatedJob.isArchived = true
        updateJob(updatedJob)
    }
    
    func unarchiveJob(_ job: Job) {
        guard localReadErrors.isEmpty, canAddNewJob(),
              var updatedJob = getJob(byId: job.id), updatedJob.isArchived else { return }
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
        guard localReadErrors.isEmpty else { return }
        // 生成示例职位
        let sampleJobs = SampleDataProvider.generateSampleJobs().filter { addJob($0) }
        guard !sampleJobs.isEmpty else { return }
        
        // 生成示例面试
        let sampleInterviews = SampleDataProvider.generateSampleInterviews(for: sampleJobs)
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
        defaults.set(true, forKey: SampleDataProvider.sampleDataKey)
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
        defaults.set(false, forKey: SampleDataProvider.sampleDataKey)
    }

    func clearPublicTrackSampleData() {
        publicOpportunities = []
        publicExams = []
        publicTimelineEvents = []
        publicFollows = []
        publicProfilePreference = PublicProfilePreference()
        savePublicOpportunities()
        savePublicExams()
        savePublicTimelineEvents()
        savePublicFollows()
        savePublicProfilePreference()
    }
    
    /// 检查是否有示例数据
    func hasSampleData() -> Bool {
        return SampleDataProvider.hasSampleData(in: jobs)
    }
    
    /// 检查是否是首次启动（没有任何数据且未完成引导）
    var isFirstLaunch: Bool {
        return jobs.isEmpty && !defaults.bool(forKey: "hasCompletedOnboarding")
    }
    
    // MARK: - CloudKit 同步方法
    
    /// 设置 iCloud 同步
    func setupiCloudSync() {
        Task {
            do {
                try await CloudKitSyncManager.shared.setupSync()
                print("☁️ iCloud 同步设置成功")
            } catch {
                print("☁️ iCloud 同步设置失败: \(error.localizedDescription)")
            }
        }
    }
    
    /// 执行完整同步
    @MainActor
    func performFullSync(completion: @escaping (Result<CloudKitSyncManager.SyncResult, Error>) -> Void) {
        guard iCloudSyncEnabled else {
            completion(.failure(CloudKitSyncManager.SyncError.iCloudNotAvailable))
            return
        }
        
        // 加载聊天记录和 MBTI 结果
        let chatSessions = loadChatSessions()
        let mbtiResults = loadMBTIResults()
        
        // 调试日志
        print("☁️ 准备同步 - 职位: \(jobs.count), 面试: \(interviews.count), 简历: \(resumes.count), 聊天: \(chatSessions.count), MBTI: \(mbtiResults.count)")
        
        CloudKitSyncManager.shared.performFullSync(
            jobs: jobs,
            interviews: interviews,
            resumes: resumes,
            chatSessions: chatSessions,
            mbtiResults: mbtiResults,
            completion: { [weak self] result in
                switch result {
                case .success(let syncResult):
                    // 合并下载的数据
                    self?.mergeDownloadedData(syncResult)
                    completion(.success(syncResult))
                case .failure(let error):
                    completion(.failure(error))
                }
            }
        )
    }
    
    /// 强制上传（用本地数据覆盖云端，删除云端垃圾数据）
    @MainActor
    func forceUploadToCloud(completion: @escaping (Result<CloudKitSyncManager.SyncResult, Error>) -> Void) {
        guard iCloudSyncEnabled else {
            completion(.failure(CloudKitSyncManager.SyncError.iCloudNotAvailable))
            return
        }
        
        // 加载聊天记录和 MBTI 结果
        let chatSessions = loadChatSessions()
        let mbtiResults = loadMBTIResults()
        
        print("☁️ 强制上传 - 职位: \(jobs.count), 面试: \(interviews.count), 简历: \(resumes.count), 聊天: \(chatSessions.count), MBTI: \(mbtiResults.count)")
        
        CloudKitSyncManager.shared.forceUploadToCloud(
            jobs: jobs,
            interviews: interviews,
            resumes: resumes,
            chatSessions: chatSessions,
            mbtiResults: mbtiResults,
            completion: completion
        )
    }
    
    /// 加载聊天记录
    private func loadChatSessions() -> [ChatSession] {
        let sessionsStorageKey = "ai_chat_sessions"
        guard let data = defaults.data(forKey: sessionsStorageKey),
              let sessions = try? JSONDecoder().decode([ChatSession].self, from: data) else {
            return []
        }
        return sessions
    }
    
    /// 保存聊天记录
    private func saveChatSessions(_ sessions: [ChatSession]) {
        let sessionsStorageKey = "ai_chat_sessions"
        if let data = try? JSONEncoder().encode(sessions) {
            defaults.set(data, forKey: sessionsStorageKey)
        }
    }
    
    /// 加载 MBTI 结果
    private func loadMBTIResults() -> [MBTIResult] {
        let mbtiStorageKey = "mbti_test_results"
        guard let data = defaults.data(forKey: mbtiStorageKey),
              let results = try? JSONDecoder().decode([MBTIResult].self, from: data) else {
            return []
        }
        return results
    }
    
    /// 保存 MBTI 结果
    private func saveMBTIResults(_ results: [MBTIResult]) {
        let mbtiStorageKey = "mbti_test_results"
        if let data = try? JSONEncoder().encode(results) {
            defaults.set(data, forKey: mbtiStorageKey)
        }
    }
    
    /// 合并从云端下载的数据
    private func mergeDownloadedData(_ syncResult: CloudKitSyncManager.SyncResult) {
        guard localReadErrors.isEmpty else { return }
        // 合并职位
        for downloadedJob in syncResult.downloadedJobs {
            if let index = jobs.firstIndex(where: { $0.id == downloadedJob.id }) {
                // 使用较新的数据
                if downloadedJob.createdAt > jobs[index].createdAt {
                    jobs[index] = downloadedJob
                }
            } else {
                jobs.append(downloadedJob)
            }
        }
        saveJobs()
        
        // 合并面试
        for downloadedInterview in syncResult.downloadedInterviews {
            if !interviews.contains(where: { $0.id == downloadedInterview.id }) {
                interviews.append(downloadedInterview)
            }
        }
        saveInterviews()
        
        // 合并简历
        for downloadedResume in syncResult.downloadedResumes {
            if !resumes.contains(where: { $0.id == downloadedResume.id }) {
                resumes.append(downloadedResume)
            }
        }
        saveResumes()
        
        // 合并聊天记录
        if !syncResult.downloadedChatSessions.isEmpty {
            var existingSessions = loadChatSessions()
            for downloadedSession in syncResult.downloadedChatSessions {
                if let index = existingSessions.firstIndex(where: { $0.id == downloadedSession.id }) {
                    // 使用较新的数据
                    if downloadedSession.updatedAt > existingSessions[index].updatedAt {
                        existingSessions[index] = downloadedSession
                    }
                } else {
                    existingSessions.append(downloadedSession)
                }
            }
            saveChatSessions(existingSessions)
        }
        
        // 合并 MBTI 结果
        if !syncResult.downloadedMBTIResults.isEmpty {
            var existingResults = loadMBTIResults()
            for downloadedResult in syncResult.downloadedMBTIResults {
                if !existingResults.contains(where: { $0.id == downloadedResult.id }) {
                    existingResults.append(downloadedResult)
                }
            }
            // 按测试日期排序，最新的在前
            existingResults.sort { $0.testDate > $1.testDate }
            saveMBTIResults(existingResults)
            // 更新 MBTITestManager
            MBTITestManager.shared.testResults = existingResults
        }
        
        print("☁️ 数据合并完成")
    }
    
    /// 同步单个职位到云端
    private func syncJobToCloud(_ job: Job) {
        guard externalServicesEnabled else { return }
        guard iCloudSyncEnabled else { return }
        Task {
            do {
                try await CloudKitSyncManager.shared.syncJob(job)
            } catch {
                print("☁️ 职位同步失败: \(error.localizedDescription)")
            }
        }
    }
    
    /// 同步单个面试到云端
    private func syncInterviewToCloud(_ interview: Interview) {
        guard externalServicesEnabled else { return }
        guard iCloudSyncEnabled else { return }
        Task {
            do {
                try await CloudKitSyncManager.shared.syncInterview(interview)
            } catch {
                print("☁️ 面试同步失败: \(error.localizedDescription)")
            }
        }
    }
    
    /// 同步单个简历到云端
    private func syncResumeToCloud(_ resume: Resume) {
        guard externalServicesEnabled else { return }
        guard iCloudSyncEnabled else { return }
        Task {
            do {
                try await CloudKitSyncManager.shared.syncResume(resume)
            } catch {
                print("☁️ 简历同步失败: \(error.localizedDescription)")
            }
        }
    }
    
    /// 从云端删除职位
    private func deleteJobFromCloud(_ job: Job) {
        guard externalServicesEnabled else { return }
        guard iCloudSyncEnabled else { return }
        Task {
            do {
                try await CloudKitSyncManager.shared.deleteJob(job)
            } catch {
                print("☁️ 职位删除同步失败: \(error.localizedDescription)")
            }
        }
    }
    
    /// 从云端删除面试
    private func deleteInterviewFromCloud(_ interview: Interview) {
        guard externalServicesEnabled else { return }
        guard iCloudSyncEnabled else { return }
        Task {
            do {
                try await CloudKitSyncManager.shared.deleteInterview(interview)
            } catch {
                print("☁️ 面试删除同步失败: \(error.localizedDescription)")
            }
        }
    }
    
    /// 从云端删除简历
    private func deleteResumeFromCloud(_ resume: Resume) {
        guard externalServicesEnabled else { return }
        guard iCloudSyncEnabled else { return }
        Task {
            do {
                try await CloudKitSyncManager.shared.deleteResume(resume)
            } catch {
                print("☁️ 简历删除同步失败: \(error.localizedDescription)")
            }
        }
    }
    
    // MARK: - 防抖同步方法
    
    /// 触发防抖同步
    /// 数据变化后调用此方法，会在 5 秒后执行同步，如果期间有新的变化则重新计时
    private func triggerDebouncedSync() {
        guard externalServicesEnabled else { return }
        // 标记有待同步的数据
        hasPendingSync = true
        
        // 取消之前的延迟任务
        debouncedSyncWorkItem?.cancel()
        
        // 创建新的延迟任务
        let workItem = DispatchWorkItem { [weak self] in
            self?.executeDebouncedSync()
        }
        debouncedSyncWorkItem = workItem
        
        // 延迟执行
        DispatchQueue.main.asyncAfter(deadline: .now() + syncDebounceDelay, execute: workItem)
        
        print("🔄 防抖同步: 已计划 \(syncDebounceDelay) 秒后同步")
    }
    
    /// 执行防抖同步
    private func executeDebouncedSync() {
        guard hasPendingSync else { return }
        hasPendingSync = false
        
        print("🔄 防抖同步: 开始执行同步...")
        
        // 使用 Task 包裹以在主线程上执行
        Task { @MainActor in
            // 执行 iCloud 同步
            if self.iCloudSyncEnabled {
                self.performFullSync { result in
                    switch result {
                    case .success(let syncResult):
                        print("☁️ 防抖 iCloud 同步成功: 上传 \(syncResult.uploadedJobsCount) 职位")
                    case .failure(let error):
                        print("☁️ 防抖 iCloud 同步失败: \(error.localizedDescription)")
                    }
                }
            }
            
            // 执行数据库同步
            if self.databaseSyncEnabled {
                self.performDatabaseSync { result in
                    switch result {
                    case .success(let syncResult):
                        print("🔄 防抖数据库同步成功: 上传 \(syncResult.uploadedJobsCount) 职位")
                    case .failure(let error):
                        print("🔄 防抖数据库同步失败: \(error.localizedDescription)")
                    }
                }
            }
        }
    }
    
    // MARK: - 数据库同步方法
    
    /// 执行数据库同步
    @MainActor
    func performDatabaseSync(completion: @escaping (Result<DatabaseSyncManager.SyncResult, Error>) -> Void) {
        guard databaseSyncEnabled else {
            completion(.failure(DatabaseSyncManager.SyncError.syncDisabled))
            return
        }
        
        // 加载聊天记录和 MBTI 结果
        let chatSessions = loadChatSessions()
        let mbtiResults = loadMBTIResults()
        
        print("🔄 准备数据库同步 - 职位: \(jobs.count), 面试: \(interviews.count), 简历: \(resumes.count), 聊天: \(chatSessions.count), MBTI: \(mbtiResults.count)")
        
        DatabaseSyncManager.shared.performFullSync(
            jobs: jobs,
            interviews: interviews,
            chatSessions: chatSessions,
            resumes: resumes,
            mbtiResults: mbtiResults,
            completion: { [weak self] result in
                switch result {
                case .success(let syncResult):
                    // 合并下载的数据
                    self?.mergeDatabaseSyncResult(syncResult)
                    completion(.success(syncResult))
                case .failure(let error):
                    completion(.failure(error))
                }
            }
        )
    }
    
    /// 合并数据库同步结果
    private func mergeDatabaseSyncResult(_ syncResult: DatabaseSyncManager.SyncResult) {
        guard localReadErrors.isEmpty else { return }
        // 合并职位
        for downloadedJob in syncResult.downloadedJobs {
            if let index = jobs.firstIndex(where: { $0.id == downloadedJob.id }) {
                if downloadedJob.createdAt > jobs[index].createdAt {
                    jobs[index] = downloadedJob
                }
            } else {
                jobs.append(downloadedJob)
            }
        }
        saveJobs()
        
        // 合并面试
        for downloadedInterview in syncResult.downloadedInterviews {
            if !interviews.contains(where: { $0.id == downloadedInterview.id }) {
                interviews.append(downloadedInterview)
            }
        }
        saveInterviews()
        
        // 合并简历
        for downloadedResume in syncResult.downloadedResumes {
            if !resumes.contains(where: { $0.id == downloadedResume.id }) {
                resumes.append(downloadedResume)
            }
        }
        saveResumes()
        
        // 合并聊天记录
        if !syncResult.downloadedChatSessions.isEmpty {
            var existingSessions = loadChatSessions()
            for downloadedSession in syncResult.downloadedChatSessions {
                if let index = existingSessions.firstIndex(where: { $0.id == downloadedSession.id }) {
                    if downloadedSession.updatedAt > existingSessions[index].updatedAt {
                        existingSessions[index] = downloadedSession
                    }
                } else {
                    existingSessions.append(downloadedSession)
                }
            }
            saveChatSessions(existingSessions)
        }
        
        // 合并 MBTI 结果
        if !syncResult.downloadedMBTIResults.isEmpty {
            var existingResults = loadMBTIResults()
            for downloadedResult in syncResult.downloadedMBTIResults {
                if !existingResults.contains(where: { $0.id == downloadedResult.id }) {
                    existingResults.append(downloadedResult)
                }
            }
            existingResults.sort { $0.testDate > $1.testDate }
            saveMBTIResults(existingResults)
            MBTITestManager.shared.testResults = existingResults
        }
        
        print("🔄 数据库同步数据合并完成")
    }

    // MARK: - Resume Library Account Sync

    func syncResumeLibraryToServer() {
        guard TrackerFeatureFlags.databaseSync, localReadErrors.isEmpty, externalServicesEnabled else { return }
        Task {
            let payload = await MainActor.run { () -> [ResumeLibraryItemPayload] in
                guard AuthService.shared.isLoggedIn else { return [] }
                return self.buildResumeLibraryPayload()
            }
            guard !payload.isEmpty || AuthService.shared.isLoggedIn else { return }

            do {
                let url = URL(string: "\(apiBase)/auth/user/profile")!
                var request = URLRequest(url: url)
                request.httpMethod = "PUT"
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                if let token = AuthService.shared.token {
                    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                }
                request.timeoutInterval = 30

                let body: [String: Any] = [
                    "resume_library": [
                        "resumes": payload.map { $0.toDictionary() }
                    ]
                ]
                request.httpBody = try JSONSerialization.data(withJSONObject: body)

                let (_, response) = try await URLSession.shared.data(for: request)
                if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 {
                    print("[DataManager] 简历资料已同步到账号云端")
                } else {
                    print("[DataManager] 简历资料同步失败")
                }
            } catch {
                print("[DataManager] 简历资料同步错误: \(error.localizedDescription)")
            }
        }
    }

    @MainActor
    func syncResumeLibraryFromServer() async {
        guard TrackerFeatureFlags.databaseSync, localReadErrors.isEmpty, externalServicesEnabled else { return }
        guard AuthService.shared.isLoggedIn,
              let token = AuthService.shared.token else { return }

        do {
            let url = URL(string: "\(apiBase)/auth/user/profile")!
            var request = URLRequest(url: url)
            request.httpMethod = "GET"
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.timeoutInterval = 30

            let (data, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse,
                  httpResponse.statusCode == 200 else {
                print("[DataManager] 获取账号简历资料失败")
                return
            }

            let profile = try JSONDecoder().decode(AccountProfileResponse.self, from: data)
            let cloudResumes = profile.resume_library?.resumes ?? []
            guard !cloudResumes.isEmpty else { return }

            var mergedResumes = resumes
            for cloudResume in cloudResumes {
                guard let restoredResume = restoreResume(from: cloudResume) else { continue }
                if let index = mergedResumes.firstIndex(where: { $0.id == restoredResume.id }) {
                    if restoredResume.lastUpdated >= mergedResumes[index].lastUpdated {
                        mergedResumes[index] = restoredResume
                    }
                } else {
                    mergedResumes.append(restoredResume)
                }
            }

            resumes = mergedResumes
            ensureDefaultResume()
            saveResumes()
            print("[DataManager] 已从账号云端恢复 \(cloudResumes.count) 份简历")
        } catch {
            print("[DataManager] 从账号云端恢复简历失败: \(error.localizedDescription)")
        }
    }

    @MainActor
    private func shouldRestoreResumeLibraryFromServer() -> Bool {
        guard !resumes.isEmpty else {
            print("[DataManager] 本地没有简历缓存，将从云端恢复")
            return true
        }

        let hasInvalidLocalFile = resumes.contains { resume in
            guard let fileURL = resume.fileURL else { return true }
            return !FileManager.default.fileExists(atPath: fileURL.path)
        }

        if hasInvalidLocalFile {
            print("[DataManager] 检测到本地简历文件失效，将从云端恢复")
            return true
        }

        return false
    }

    private func buildResumeLibraryPayload() -> [ResumeLibraryItemPayload] {
        resumes.map { resume in
            let fileName = resume.fileURL?.lastPathComponent
            let fileContentBase64: String?
            if let fileURL = resume.fileURL,
               let data = try? Data(contentsOf: fileURL) {
                fileContentBase64 = data.base64EncodedString()
            } else {
                fileContentBase64 = nil
            }

            return ResumeLibraryItemPayload(
                id: resume.id.uuidString,
                name: resume.name,
                file_type: resume.fileType,
                file_size: resume.fileSize,
                file_name: fileName,
                file_content_base64: fileContentBase64,
                is_default: resume.isDefault,
                last_updated: iso8601String(from: resume.lastUpdated),
                created_at: iso8601String(from: resume.lastUpdated),
                updated_at: iso8601String(from: resume.lastUpdated)
            )
        }
    }

    private func restoreResume(from payload: ResumeLibraryItemPayload) -> Resume? {
        guard let resumeId = UUID(uuidString: payload.id) else { return nil }
        let lastUpdated = parseISO8601Date(payload.last_updated) ?? Date()

        let restoredFileURL: URL?
        if let fileName = payload.file_name,
           let base64 = payload.file_content_base64,
           let data = Data(base64Encoded: base64),
           let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            let destinationURL = documentsDirectory.appendingPathComponent(fileName)
            do {
                if FileManager.default.fileExists(atPath: destinationURL.path) {
                    try FileManager.default.removeItem(at: destinationURL)
                }
                try data.write(to: destinationURL, options: .atomic)
                restoredFileURL = destinationURL
            } catch {
                print("[DataManager] 恢复简历文件失败: \(error.localizedDescription)")
                restoredFileURL = nil
            }
        } else {
            restoredFileURL = nil
        }

        return Resume(
            id: resumeId,
            name: payload.name,
            lastUpdated: lastUpdated,
            fileType: payload.file_type ?? "PDF",
            fileSize: payload.file_size ?? "0 KB",
            fileURL: restoredFileURL,
            isDefault: payload.is_default
        )
    }
    /// 所有 JSON 编码都在写入前完成；恢复不用逐条添加，避免改写阶段和重复时间线。
    func commitLocalRestore(jobs restoredJobs: [Job], interviews restoredInterviews: [Interview], resumes restoredResumes: [Resume], extraValues: [String: Any], removingKeys: [String] = []) throws {
        let encoder = JSONEncoder()
        var values = extraValues
        values[jobsKey] = try encoder.encode(restoredJobs)
        values[interviewsKey] = try encoder.encode(restoredInterviews)
        values[resumesKey] = try encoder.encode(restoredResumes)
        // 损坏原文留在单独副本中，即使恢复成功也不删除。
        if !localReadErrors.isEmpty {
            let raw = rawLocalRecoveryData()
            defaults.set(raw, forKey: "jobpal.localRecovery.\(UUID().uuidString)")
        }
        for job in jobs {
            if let action = job.nextAction, restoredJobs.first(where: { $0.id == job.id })?.nextAction != action {
                NextActionNotificationManager.cancel(action.notificationIDs)
            }
        }
        for (key, value) in values { defaults.set(value, forKey: key) }
        for key in removingKeys { defaults.removeObject(forKey: key) }
        jobs = restoredJobs
        interviews = restoredInterviews
        resumes = restoredResumes
        localReadErrors = []
    }

    func rawLocalRecoveryData() -> [String: Data] {
        var result: [String: Data] = [:]
        for key in [jobsKey, interviewsKey, resumesKey, "user_job_intention_v2", "jobpal.customWorkflows.v1", "ai_chat_sessions", "mbti_test_results"] {
            if let data = defaults.data(forKey: key) { result[key] = data }
        }
        return result
    }

}

// MARK: - Sync Data Models

private struct AccountProfileResponse: Codable {
    let user_id: Int?
    let resume_library: ResumeLibraryResponse?
}

private struct ResumeLibraryResponse: Codable {
    let resumes: [ResumeLibraryItemPayload]
}

private struct ResumeLibraryItemPayload: Codable {
    let id: String
    let name: String
    let file_type: String?
    let file_size: String?
    let file_name: String?
    let file_content_base64: String?
    let is_default: Bool
    let last_updated: String?
    let created_at: String?
    let updated_at: String?

    func toDictionary() -> [String: Any] {
        var dict: [String: Any] = [
            "id": id,
            "name": name,
            "is_default": is_default
        ]
        if let file_type { dict["file_type"] = file_type }
        if let file_size { dict["file_size"] = file_size }
        if let file_name { dict["file_name"] = file_name }
        if let file_content_base64 { dict["file_content_base64"] = file_content_base64 }
        if let last_updated { dict["last_updated"] = last_updated }
        if let created_at { dict["created_at"] = created_at }
        if let updated_at { dict["updated_at"] = updated_at }
        return dict
    }
}

struct SyncDataResponse: Codable {
    let jobs: [[String: Any]]
    let resumes: [[String: Any]]
    let mbtiResults: [[String: Any]]
    let savedJobIds: [String]
    let settings: [String: Any]
    let syncTime: String?
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        // 解析 jobs 数组
        if let jobsArray = try? container.decode([[String: AnyCodable]].self, forKey: .jobs) {
            jobs = jobsArray.map { dict in
                var result: [String: Any] = [:]
                for (key, value) in dict {
                    result[key] = value.value
                }
                return result
            }
        } else {
            jobs = []
        }
        
        // 解析 resumes 数组
        if let resumesArray = try? container.decode([[String: AnyCodable]].self, forKey: .resumes) {
            resumes = resumesArray.map { dict in
                var result: [String: Any] = [:]
                for (key, value) in dict {
                    result[key] = value.value
                }
                return result
            }
        } else {
            resumes = []
        }
        
        // 解析 mbtiResults 数组
        if let mbtiArray = try? container.decode([[String: AnyCodable]].self, forKey: .mbtiResults) {
            mbtiResults = mbtiArray.map { dict in
                var result: [String: Any] = [:]
                for (key, value) in dict {
                    result[key] = value.value
                }
                return result
            }
        } else {
            mbtiResults = []
        }
        
        savedJobIds = (try? container.decode([String].self, forKey: .savedJobIds)) ?? []
        
        // 解析 settings
        if let settingsDict = try? container.decode([String: AnyCodable].self, forKey: .settings) {
            var result: [String: Any] = [:]
            for (key, value) in settingsDict {
                result[key] = value.value
            }
            settings = result
        } else {
            settings = [:]
        }
        
        syncTime = try? container.decode(String.self, forKey: .syncTime)
    }
    
    func encode(to encoder: Encoder) throws {
        // 不需要编码
    }
    
    enum CodingKeys: String, CodingKey {
        case jobs, resumes, mbtiResults, savedJobIds, settings, syncTime
    }
}

struct SyncDataUpload: Encodable {
    let jobs: [[String: Any]]
    let resumes: [[String: Any]]
    let mbtiResults: [[String: Any]]
    let savedJobIds: [String]
    let settings: [String: Any]
    let syncTime: String
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        
        // 转换 jobs
        let jobsCodable = jobs.map { dict -> [String: AnyCodable] in
            var result: [String: AnyCodable] = [:]
            for (key, value) in dict {
                result[key] = AnyCodable(value)
            }
            return result
        }
        try container.encode(jobsCodable, forKey: .jobs)
        
        // 转换 resumes
        let resumesCodable = resumes.map { dict -> [String: AnyCodable] in
            var result: [String: AnyCodable] = [:]
            for (key, value) in dict {
                result[key] = AnyCodable(value)
            }
            return result
        }
        try container.encode(resumesCodable, forKey: .resumes)
        
        // 转换 mbtiResults
        let mbtiCodable = mbtiResults.map { dict -> [String: AnyCodable] in
            var result: [String: AnyCodable] = [:]
            for (key, value) in dict {
                result[key] = AnyCodable(value)
            }
            return result
        }
        try container.encode(mbtiCodable, forKey: .mbtiResults)
        
        try container.encode(savedJobIds, forKey: .savedJobIds)
        
        // 转换 settings
        var settingsCodable: [String: AnyCodable] = [:]
        for (key, value) in settings {
            settingsCodable[key] = AnyCodable(value)
        }
        try container.encode(settingsCodable, forKey: .settings)
        
        try container.encode(syncTime, forKey: .syncTime)
    }
    
    enum CodingKeys: String, CodingKey {
        case jobs, resumes, mbtiResults, savedJobIds, settings, syncTime
    }
}

private struct AIConsentProfileResponse: Codable {
    let ai_consent: Bool?
    let ai_consent_date: String?
}

private struct AIConsentUpdateResponse: Codable {
    let ai_consent: Bool?
    let ai_consent_date: String?
}

// AnyCodable 用于处理动态类型
struct AnyCodable: Codable {
    let value: Any
    
    init(_ value: Any) {
        self.value = value
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        
        if let intValue = try? container.decode(Int.self) {
            value = intValue
        } else if let doubleValue = try? container.decode(Double.self) {
            value = doubleValue
        } else if let boolValue = try? container.decode(Bool.self) {
            value = boolValue
        } else if let stringValue = try? container.decode(String.self) {
            value = stringValue
        } else if let arrayValue = try? container.decode([AnyCodable].self) {
            value = arrayValue.map { $0.value }
        } else if let dictValue = try? container.decode([String: AnyCodable].self) {
            var result: [String: Any] = [:]
            for (key, val) in dictValue {
                result[key] = val.value
            }
            value = result
        } else {
            value = NSNull()
        }
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        
        switch value {
        case let intValue as Int:
            try container.encode(intValue)
        case let doubleValue as Double:
            try container.encode(doubleValue)
        case let boolValue as Bool:
            try container.encode(boolValue)
        case let stringValue as String:
            try container.encode(stringValue)
        case let arrayValue as [Any]:
            let codableArray = arrayValue.map { AnyCodable($0) }
            try container.encode(codableArray)
        case let dictValue as [String: Any]:
            var codableDict: [String: AnyCodable] = [:]
            for (key, val) in dictValue {
                codableDict[key] = AnyCodable(val)
            }
            try container.encode(codableDict)
        default:
            try container.encodeNil()
        }
    }
}

// MARK: - Job Sync Extension
extension Job {
    func toSyncDict() -> [String: Any] {
        var dict: [String: Any] = [
            "id": id.uuidString,
            "companyName": companyName,
            "position": position,
            "status": status.rawValue,
            "salary": salary,
            "isArchived": isArchived,
            "isPinned": isPinned
        ]
        
        if let notes = notes {
            dict["notes"] = notes
        }
        if let applicationDate = applicationDate {
            dict["applicationDate"] = ISO8601DateFormatter().string(from: applicationDate)
        }
        if let desc = description {
            dict["description"] = desc
        }
        if let url = jobUrl {
            dict["jobUrl"] = url
        }
        if let location = location {
            dict["location"] = location
        }
        
        dict["createdAt"] = ISO8601DateFormatter().string(from: createdAt)
        
        return dict
    }
    
    static func fromSyncDict(_ dict: [String: Any]) -> Job? {
        guard let idString = dict["id"] as? String,
              let id = UUID(uuidString: idString),
              let companyName = dict["companyName"] as? String,
              let position = dict["position"] as? String,
              let statusRaw = dict["status"] as? String,
              let status = JobStatus(rawValue: statusRaw) else {
            return nil
        }
        
        let salary = dict["salary"] as? String ?? ""
        
        var job = Job(
            id: id,
            companyName: companyName,
            position: position,
            status: status,
            salary: salary
        )
        
        job.notes = dict["notes"] as? String
        job.description = dict["description"] as? String
        job.jobUrl = dict["jobUrl"] as? String
        job.location = dict["location"] as? String
        job.isArchived = dict["isArchived"] as? Bool ?? false
        job.isPinned = dict["isPinned"] as? Bool ?? false
        
        if let dateString = dict["applicationDate"] as? String {
            job.applicationDate = ISO8601DateFormatter().date(from: dateString)
        }
        
        if let createdString = dict["createdAt"] as? String,
           let createdDate = ISO8601DateFormatter().date(from: createdString) {
            job.createdAt = createdDate
        }
        
        return job
    }
}
