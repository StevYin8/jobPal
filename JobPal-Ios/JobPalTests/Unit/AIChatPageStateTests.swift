import Foundation
import Testing
@testable import JobPal

@MainActor
struct AIChatPageStateTests {

    @Test("冷启动时进入 emptyColdStart，展示完整快捷入口")
    func emptyColdStartShowsFullQuickActions() {
        let defaults = UserDefaults(suiteName: "AIChatPageStateTests.empty")!
        defaults.removePersistentDomain(forName: "AIChatPageStateTests.empty")
        let memory = AIMemoryManager(defaults: defaults)
        memory.clearAllMemories()

        let viewModel = AIChatViewModel(memoryManager: memory)

        #expect(viewModel.pageState == .emptyColdStart)
        #expect(viewModel.shouldShowInputQuickActions)
        #expect(viewModel.shouldShowCollapsedQuickEntry == false)
        #expect(viewModel.primaryTaskCardModel == nil)
    }

    @Test("72 小时内有强 continuation 时优先进入 continuationReady")
    func freshContinuationWinsOverGenericRecommendation() {
        let defaults = UserDefaults(suiteName: "AIChatPageStateTests.continuation")!
        defaults.removePersistentDomain(forName: "AIChatPageStateTests.continuation")
        let memory = AIMemoryManager(defaults: defaults)
        memory.clearAllMemories()

        let now = Date()
        memory.recentSearches = AIRecentSearchesMemory(
            memoryType: "recent_searches",
            version: "1.0",
            updatedAt: now,
            data: AIRecentSearchesMemoryData(
                searches: [
                    AIRecentSearchItem(
                        id: UUID().uuidString,
                        query: "帮我找 iOS 工程师",
                        filters: AIRecentSearchFilterData(
                            city: "上海",
                            salaryMin: nil,
                            salaryMax: nil,
                            workType: nil,
                            remote: false,
                            keyword: "iOS 工程师"
                        ),
                        resultCount: 8,
                        timestamp: now.addingTimeInterval(-2 * 60 * 60)
                    )
                ],
                maxCount: 10,
                retentionDays: 14
            )
        )

        let viewModel = AIChatViewModel(memoryManager: memory)

        #expect(viewModel.shouldPrioritizeContinuation)
        #expect(viewModel.pageState == .continuationReady)
        #expect(viewModel.continuationCardModel != nil)
        #expect(viewModel.primaryTaskCardModel == nil)
    }

    @Test("旧 continuation 不应强推，回落到 readyToAdvance")
    func staleContinuationFallsBackToReadyToAdvance() {
        let defaults = UserDefaults(suiteName: "AIChatPageStateTests.stale")!
        defaults.removePersistentDomain(forName: "AIChatPageStateTests.stale")
        let memory = AIMemoryManager(defaults: defaults)
        memory.clearAllMemories()

        let oldDate = Date().addingTimeInterval(-5 * 24 * 60 * 60)
        memory.recentSearches = AIRecentSearchesMemory(
            memoryType: "recent_searches",
            version: "1.0",
            updatedAt: oldDate,
            data: AIRecentSearchesMemoryData(
                searches: [
                    AIRecentSearchItem(
                        id: UUID().uuidString,
                        query: "帮我找产品经理",
                        filters: AIRecentSearchFilterData(
                            city: "北京",
                            salaryMin: nil,
                            salaryMax: nil,
                            workType: nil,
                            remote: false,
                            keyword: "产品经理"
                        ),
                        resultCount: 5,
                        timestamp: oldDate
                    )
                ],
                maxCount: 10,
                retentionDays: 14
            )
        )

        let viewModel = AIChatViewModel(memoryManager: memory)

        #expect(viewModel.shouldPrioritizeContinuation == false)
        #expect(viewModel.pageState == .readyToAdvance)
        #expect(viewModel.primaryTaskCardModel != nil)
    }

    @Test("进入会话后收起完整快捷入口，仅保留折叠入口")
    func activeConversationUsesCollapsedQuickEntry() {
        let defaults = UserDefaults(suiteName: "AIChatPageStateTests.active")!
        defaults.removePersistentDomain(forName: "AIChatPageStateTests.active")
        let memory = AIMemoryManager(defaults: defaults)
        memory.clearAllMemories()

        let viewModel = AIChatViewModel(memoryManager: memory)
        viewModel.messages = [ChatMessage(role: .user, content: "帮我看看这份简历")]

        #expect(viewModel.pageState == .activeConversation)
        #expect(viewModel.shouldShowInputQuickActions == false)
        #expect(viewModel.shouldShowCollapsedQuickEntry)
        #expect(viewModel.primaryTaskCardModel == nil)
        #expect(viewModel.continuationCardModel == nil)
    }

    @Test("失败态优先进入 errorRecovery，并给出恢复入口")
    func errorRecoveryStateHasRecoveryCTA() {
        let defaults = UserDefaults(suiteName: "AIChatPageStateTests.error")!
        defaults.removePersistentDomain(forName: "AIChatPageStateTests.error")
        let memory = AIMemoryManager(defaults: defaults)
        memory.clearAllMemories()

        let viewModel = AIChatViewModel(memoryManager: memory)
        viewModel.messages = [
            ChatMessage(role: .user, content: "继续上次任务"),
            ChatMessage(role: .assistant, content: "网络异常", status: .failed("请求超时，请重试"))
        ]
        viewModel.errorMessage = "请求超时，请重试"

        #expect(viewModel.pageState == .errorRecovery)
        #expect(viewModel.shouldShowCollapsedQuickEntry)
        #expect(viewModel.errorRecoveryTitle == "这次回复没成功")
        #expect(viewModel.errorRecoveryMessage.contains("请求超时"))
    }

    @Test("AI 慢模型 54 秒首包不应被本地 watchdog 误判超时")
    func streamWatchdogAllowsSlowFirstModelChunk() {
        let startedAt = Date(timeIntervalSince1970: 0)

        let timedOut = AIChatViewModel.shouldFailStreamForInactivity(
            startedAt: startedAt,
            lastActivityAt: nil,
            now: startedAt.addingTimeInterval(54)
        )

        #expect(timedOut == false)
    }

    @Test("AI 流式 watchdog 只在长时间无活动后超时，并会被新事件刷新")
    func streamWatchdogUsesLatestActivity() {
        let startedAt = Date(timeIntervalSince1970: 0)
        let latestActivity = startedAt.addingTimeInterval(120)

        let stillActive = AIChatViewModel.shouldFailStreamForInactivity(
            startedAt: startedAt,
            lastActivityAt: latestActivity,
            now: startedAt.addingTimeInterval(200)
        )
        let timedOut = AIChatViewModel.shouldFailStreamForInactivity(
            startedAt: startedAt,
            lastActivityAt: latestActivity,
            now: latestActivity.addingTimeInterval(AIChatViewModel.streamInactivityTimeoutSeconds + 1)
        )

        #expect(stillActive == false)
        #expect(timedOut)
    }

    @Test("SSE 解析支持没有空行分隔的连续事件")
    func sseParserHandlesCoalescedEventsWithoutBlankLines() {
        let raw = """
        event: message
        data: {"content":"奴才在。","done":false,"truncated":false}
        event: done
        data: {"done":true,"usage_count":-1,"usage":{"input_tokens":826,"output_tokens":22}}
        """

        let events = AIChatService.parseSSEMessages(raw)

        #expect(events.count == 2)
        if case .message(let content, let done, let truncated) = events[0] {
            #expect(content == "奴才在。")
            #expect(done == false)
            #expect(truncated == false)
        } else {
            Issue.record("Expected first SSE event to be message")
        }
        if case .done(let usageCount, _) = events[1] {
            #expect(usageCount == -1)
        } else {
            Issue.record("Expected second SSE event to be done")
        }
    }

    @Test("SSE done 事件解析 agent_trace 记忆更新")
    func sseParserDecodesAgentTraceMemoryUpdates() {
        let raw = """
        event: done
        data: {"done":true,"usage_count":12,"agent_trace":{"written_memories":[{"memory_id":"mem_1","memory_type":"goal","key":"target_role","value":"想找 LLM Agent 岗位","confidence":0.92,"status":"active"}],"memory_candidates":[{"memory_id":"mem_2","memory_type":"conversation_summary","key":"last_career_planning_summary","value":"本周补 RAG Evaluation","confidence":0.84,"status":"candidate"}]}}
        """

        let events = AIChatService.parseSSEMessages(raw)

        #expect(events.count == 1)
        if case .done(let usageCount, let trace) = events[0] {
            #expect(usageCount == 12)
            #expect(trace?.writtenMemories.first?.memoryId == "mem_1")
            #expect(trace?.memoryCandidates.first?.status == "candidate")
        } else {
            Issue.record("Expected done event with agent_trace")
        }
    }

    @Test("额度耗尽时进入 limitedState，并展示受限文案")
    func limitedStateOverridesConversationState() {
        let defaults = UserDefaults(suiteName: "AIChatPageStateTests.limited")!
        defaults.removePersistentDomain(forName: "AIChatPageStateTests.limited")
        let memory = AIMemoryManager(defaults: defaults)
        memory.clearAllMemories()

        let viewModel = AIChatViewModel(memoryManager: memory)
        viewModel.usageInfo = AIUsageInfo(callsUsed: 15, callsLimit: 15, callsRemaining: 0, isPro: false)
        viewModel.messages = [ChatMessage(role: .user, content: "帮我推荐岗位")]

        #expect(viewModel.hasReachedLimit)
        #expect(viewModel.pageState == .limitedState)
        #expect(viewModel.errorRecoveryTitle == "本次对话暂时受限")
        #expect(viewModel.errorRecoveryMessage.contains("升级后可以继续使用 AI 助手"))
        #expect(viewModel.shouldShowCollapsedQuickEntry)
    }
}
