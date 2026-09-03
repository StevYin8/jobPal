import Foundation
import Testing
@testable import JobPal

struct AIMemoryManagerTests {

    private func makeManager() -> AIMemoryManager {
        let suite = "AIMemoryManagerTests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suite) else {
            return AIMemoryManager()
        }
        defaults.removePersistentDomain(forName: suite)
        return AIMemoryManager(defaults: defaults)
    }


    @Test("最近搜索结果可按会话恢复")
    func recordSearchStoresRestorableResultsForSession() {
        let manager = makeManager()
        manager.clearAllMemories()
        defer { manager.clearAllMemories() }

        let sessionId = UUID()
        var filter = JobSearchFilter()
        filter.keyword = "产品经理"
        filter.city = "上海"

        let item = JobListingItem(
            id: 101,
            title: "产品经理",
            company: "JobPal",
            city: ["上海"],
            salaryMin: 25000,
            salaryMax: 35000,
            salaryRaw: nil,
            isRemote: false,
            tags: ["AI"],
            skills: ["需求分析"],
            source: "companies",
            url: "https://example.com/jobs/101",
            pubDate: nil,
            createdAt: nil,
            experienceRequired: "3-5年",
            educationRequired: "本科",
            companySize: "100-499人",
            matchScore: 88,
            scoreDetails: nil,
            cityPriority: 0,
            matchReasons: ["城市匹配"]
        )

        manager.recordSearch(
            query: "产品经理 上海",
            filter: filter,
            results: [item],
            displayedCount: 1,
            sessionId: sessionId
        )

        let restored = manager.restoreCurrentSearchResults(for: sessionId)
        #expect(restored.count == 1)
        #expect(restored.first?.id == 101)
        #expect(manager.latestRecentSearch()?.filters.keyword == "产品经理")
        #expect(manager.latestRecentSearch()?.filters.city == "上海")
    }

    @MainActor
    @Test("恢复历史会话时会同步恢复最近职位卡片")
    func loadingSessionRestoresLatestJobCards() {
        let manager = makeManager()
        manager.clearAllMemories()
        defer { manager.clearAllMemories() }

        let sessionId = UUID()
        var filter = JobSearchFilter()
        filter.keyword = "iOS"
        filter.city = "深圳"

        let item = JobListingItem(
            id: 202,
            title: "iOS 工程师",
            company: "Example Inc.",
            city: ["深圳"],
            salaryMin: 30000,
            salaryMax: 45000,
            salaryRaw: nil,
            isRemote: false,
            tags: ["Swift"],
            skills: ["UIKit"],
            source: "companies",
            url: "https://example.com/jobs/202",
            pubDate: nil,
            createdAt: nil,
            experienceRequired: "3年+",
            educationRequired: "本科",
            companySize: "500-999人",
            matchScore: 91,
            scoreDetails: nil,
            cityPriority: 0,
            matchReasons: ["技能匹配"]
        )

        manager.recordSearch(
            query: "iOS 深圳",
            filter: filter,
            results: [item],
            displayedCount: 1,
            sessionId: sessionId
        )

        let viewModel = AIChatViewModel(memoryManager: manager)
        let session = ChatSession(
            id: sessionId,
            title: "iOS 搜索",
            messages: [],
            createdAt: Date(),
            updatedAt: Date(),
            personaType: .eunuchMode
        )

        viewModel.loadSession(session)

        #expect(viewModel.latestJobCards.count == 1)
        #expect(viewModel.latestJobCards.first?.id == 202)
    }

    @MainActor
    @Test("职位搜索追问会承接用户下一句并继续收集缺失参数")
    func pendingSearchInquiryConsumesNextReply() async {
        let manager = makeManager()
        manager.clearAllMemories()
        defer { manager.clearAllMemories() }

        let viewModel = AIChatViewModel(memoryManager: manager)
        viewModel.messages = []

        guard let sessionId = viewModel.currentSessionId else {
            Issue.record("AIChatViewModel 未生成当前会话 ID")
            return
        }

        manager.setInquiryState(
            sessionId: sessionId,
            intent: "search_jobs",
            requiredParams: ["position", "city"],
            collectedParams: [:],
            missingParams: ["position"],
            lastInquiry: "你想找什么岗位？"
        )

        viewModel.inputText = "产品经理"
        viewModel.sendMessage()
        for _ in 0..<20 where viewModel.messages.last?.actionCards?.first?.title != "补充目标城市" {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }

        #expect(manager.inquiryState?.data.collectedParams["position"] == "产品经理")
        #expect(manager.inquiryState?.data.missingParams == ["city"])
        #expect(viewModel.messages.last?.content.contains("哪个城市") == true)
        #expect(viewModel.messages.last?.actionCards?.first?.title == "补充目标城市")
    }

    @Test("长期画像会基于投递与面试状态计算用户阶段")
    func updateUserProfileComputesStage() {
        let manager = makeManager()
        manager.clearAllMemories()
        defer { manager.clearAllMemories() }

        let intention = JobIntention(workCities: ["杭州"], position: "产品经理")
        let job = Job(companyName: "JobPal", position: "产品经理", status: .applied, salary: "20-30K")
        let interview = Interview(
            jobId: job.id,
            companyName: "JobPal",
            jobTitle: "产品经理",
            date: Date(),
            startTime: "14:00",
            endTime: "15:00",
            location: "杭州",
            type: .onsite,
            status: .scheduled,
            customTypeName: "现场面试",
            notes: ""
        )

        manager.updateUserProfile(jobIntention: intention, jobs: [job], interviews: [interview], resumes: [])

        #expect(manager.userProfile?.data.userStage == AIJobSearchStage.interviewPreparing.rawValue)
        #expect(manager.userProfile?.data.jobIntent?.position == "产品经理")
        #expect(manager.userProfile?.data.jobIntent?.city == "杭州")
        #expect(manager.userProfile?.data.stats.totalApplications == 1)
    }

    @Test("后端权威画像仅保留运行期镜像，不写入本地持久化")
    func backendAuthoritativeProfileUsesVolatileMirror() {
        let suite = "AIMemoryManagerTests.volatile.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        let manager = AIMemoryManager(defaults: defaults)
        let intention = JobIntention(workCities: ["深圳"], position: "iOS 工程师")

        manager.updateUserProfile(jobIntention: intention, jobs: [], interviews: [], resumes: [])

        #expect(manager.userProfile?.data.jobIntent?.position == "iOS 工程师")
        #expect(defaults.data(forKey: AIMemoryKey.userProfile.rawValue) == nil)
        manager.clearBackendAuthoritativeLocalMirrors()
        #expect(manager.userProfile == nil)
    }

    @MainActor
    @Test("空会话进入 AI 页时展示轻量首页入口")
    func onTabAppearKeepsFreshSessionEmpty() {
        let manager = makeManager()
        manager.clearAllMemories()
        defer { manager.clearAllMemories() }

        manager.userProfile = AIUserProfileMemory(
            memoryType: "user_profile",
            version: "1.0",
            updatedAt: Date(),
            data: AIUserProfileMemoryData(
                userStage: AIJobSearchStage.exploring.rawValue,
                jobIntent: AIJobIntentMemoryData(
                    position: "产品经理",
                    city: "杭州",
                    salaryMin: 20,
                    salaryMax: 30,
                    workType: "全职",
                    remoteAcceptable: true,
                    updatedAt: Date()
                ),
                profileSummary: nil,
                stats: AIUserStatsMemoryData(
                    totalApplications: 0,
                    totalInterviews: 0,
                    totalOffers: 0,
                    lastUpdated: Date()
                )
            )
        )

        let viewModel = AIChatViewModel(memoryManager: manager)
        viewModel.messages = []
        viewModel.onTabAppear()

        #expect(viewModel.messages.isEmpty)
    }
}
