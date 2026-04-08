import Foundation
import Testing
@testable import JobPal

@MainActor
struct AIChatAgentTaskFlowTests {

    @Test("阶段任务文案会随求职阶段切换")
    func stageTaskSummaryChangesWithStage() {
        let defaults = UserDefaults(suiteName: "AIChatAgentTaskFlowTests.stage")!
        defaults.removePersistentDomain(forName: "AIChatAgentTaskFlowTests.stage")
        let memory = AIMemoryManager(defaults: defaults)
        memory.clearAllMemories()

        let viewModel = AIChatViewModel(memoryManager: memory)
        #expect(viewModel.activeTaskTitle == "当前任务：先定求职方向")
        #expect(viewModel.suggestedPromptPlaceholder.contains("帮我找工作"))

        let intent = JobIntention(
            jobType: .fullTime,
            workCities: ["上海"],
            position: "iOS 工程师",
            salaryRange: SalaryRange(min: 30, max: 50),
            industries: ["互联网"],
            experience: .junior,
            education: .bachelor,
            updatedAt: Date()
        )
        memory.updateUserProfile(jobIntention: intent, jobs: [], interviews: [], resumes: [])

        #expect(viewModel.currentJobStage == .resumePolishing)
        #expect(viewModel.activeTaskTitle == "当前任务：把简历改到可投")
        #expect(viewModel.activeTaskSubtitle.contains("iOS 工程师"))
        #expect(viewModel.taskQuickActions.contains("继续上次任务"))
        #expect(viewModel.suggestedPromptPlaceholder.contains("JD"))
    }

    @Test("工作状态优先显示最近搜索结果")
    func workingStatusUsesRecentSearchWhenAvailable() {
        let defaults = UserDefaults(suiteName: "AIChatAgentTaskFlowTests.search")!
        defaults.removePersistentDomain(forName: "AIChatAgentTaskFlowTests.search")
        let memory = AIMemoryManager(defaults: defaults)
        let viewModel = AIChatViewModel(memoryManager: memory)

        let filter = JobSearchFilter(
            keyword: "产品经理",
            city: "上海",
            source: nil,
            salaryMin: nil,
            salaryMax: nil,
            isRemote: false,
            days: 30
        )
        let results = [
            JobListingItem(
                id: 1,
                title: "产品经理",
                company: "测试公司",
                city: ["上海"],
                salaryMin: 30000,
                salaryMax: 40000,
                salaryRaw: nil,
                isRemote: false,
                tags: nil,
                skills: nil,
                source: "boss",
                url: "https://example.com/job/1",
                pubDate: nil,
                createdAt: nil,
                experienceRequired: nil,
                educationRequired: nil,
                companySize: nil,
                matchScore: nil,
                scoreDetails: nil,
                cityPriority: nil,
                matchReasons: nil
            )
        ]
        memory.recordSearch(query: "帮我找产品经理职位", filter: filter, results: results, displayedCount: 1, sessionId: UUID())

        #expect(viewModel.workingStatusText.contains("产品经理"))
        #expect(viewModel.workingStatusText.contains("上海"))
        #expect(viewModel.workingStatusText.contains("1 个结果"))
    }

    @Test("继续上次任务优先恢复最近搜索")
    func resumableTaskPrefersRecentSearch() {
        let defaults = UserDefaults(suiteName: "AIChatAgentTaskFlowTests.resume")!
        defaults.removePersistentDomain(forName: "AIChatAgentTaskFlowTests.resume")
        let memory = AIMemoryManager(defaults: defaults)
        let viewModel = AIChatViewModel(memoryManager: memory)

        let filter = JobSearchFilter(keyword: "iOS 工程师", city: "上海", source: nil, salaryMin: nil, salaryMax: nil, isRemote: false, days: 30)
        memory.recordSearch(query: "帮我找 iOS 工程师", filter: filter, results: [], displayedCount: 3, sessionId: UUID())

        #expect(viewModel.resumableTaskTitle.contains("搜索 iOS 工程师"))
        #expect(viewModel.resumableTaskHint.contains("继续筛职位"))
    }
}
