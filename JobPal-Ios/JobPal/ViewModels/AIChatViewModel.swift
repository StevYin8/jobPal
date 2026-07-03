//
//  AIChatViewModel.swift
//  JobPal
//
//  ViewModel for AI Chat functionality
//

import Foundation
import Combine

// MARK: - Chat Session Model

struct ChatSession: Codable, Identifiable {
    let id: UUID
    var title: String
    var messages: [SavedChatMessage]
    var createdAt: Date
    var updatedAt: Date
    var personaType: AIPersonaType
    
    init(id: UUID = UUID(), title: String = "", messages: [SavedChatMessage] = [], createdAt: Date = Date(), updatedAt: Date = Date(), personaType: AIPersonaType = .bestieBigSis) {
        self.id = id
        self.title = title
        self.messages = messages
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.personaType = personaType
    }
    
    /// 从第一条用户消息生成标题
    mutating func generateTitle() {
        if let firstUserMessage = messages.first(where: { $0.role == "user" }) {
            let content = firstUserMessage.content
            title = String(content.prefix(20)) + (content.count > 20 ? "..." : "")
        } else {
            let formatter = DateFormatter()
            formatter.dateFormat = "MM-dd HH:mm"
            title = "新对话 " + formatter.string(from: createdAt)
        }
    }
}

private extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}

private extension String {
    var numericUpperBound: Int? {
        let matches = matches(of: #"\d+"#)
            .compactMap { Int($0) }
        return matches.max()
    }

    func matches(of pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let nsRange = NSRange(startIndex..<endIndex, in: self)
        return regex.matches(in: self, range: nsRange).compactMap { match in
            guard let range = Range(match.range, in: self) else { return nil }
            return String(self[range])
        }
    }
}

// MARK: - Saved Message Model

struct SavedChatMessage: Codable {
    let id: UUID
    let role: String
    let content: String
    let timestamp: Date
    let sceneType: String?
    let actionCards: [AIAgentCard]?
    let followUpSuggestions: [String]?
    
    init(from message: ChatMessage) {
        self.id = message.id
        self.role = message.role.rawValue
        self.content = message.content
        self.timestamp = message.timestamp
        self.sceneType = message.sceneType?.rawValue
        self.actionCards = message.actionCards
        self.followUpSuggestions = message.followUpSuggestions
    }
    
    func toChatMessage() -> ChatMessage {
        ChatMessage(
            id: id,
            role: ChatMessageRole(rawValue: role) ?? .user,
            content: content,
            timestamp: timestamp,
            status: .sent,
            sceneType: sceneType.flatMap { ChatSceneType(rawValue: $0) },
            actionCards: actionCards,
            followUpSuggestions: followUpSuggestions
        )
    }
}

enum AIHomePageState {
    case firstEntry
    case warmMemory
    case readyToAdvance
    case working
}

enum AIChatPageState: Equatable {
    case emptyColdStart
    case continuationReady
    case readyToAdvance
    case activeConversation
    case streamingReply
    case errorRecovery
    case limitedState
}

struct AISoftHeaderModel {
    let title: String
    let tag: String
    let summary: String
}

private extension String {
    var compactSingleLine: String {
        replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct AIPrimaryRecommendationCardModel {
    let title: String
    let reason: String
    let primaryCTA: String
    let secondaryCTA: String?
    let evidence: [String]
}

struct AITaskContinuationCardModel {
    let title: String
    let summary: String
    let reason: String
    let cta: String
    let checkpoint: String?
    let evidence: [String]
}

enum AIChatMode: String, CaseIterable {
    case resumeOptimize
    case jobRecommendation
    case resumeMatch
    case interviewMock
    case continueLastTask

    var title: String {
        switch self {
        case .resumeOptimize:
            return "修改简历"
        case .jobRecommendation:
            return "推荐工作"
        case .resumeMatch:
            return "简历匹配"
        case .interviewMock:
            return "模拟面试"
        case .continueLastTask:
            return "继续上次任务"
        }
    }
}

@MainActor
class AIChatViewModel: ObservableObject {
    
    // MARK: - Published Properties
    
    @Published var messages: [ChatMessage] = []
    @Published var inputText: String = ""
    @Published var isLoading: Bool = false
    @Published var selectedScene: ChatSceneType?
    @Published var usageInfo: AIUsageInfo?
    @Published var showUpgradePrompt: Bool = false
    @Published var errorMessage: String?
    @Published var chatSessions: [ChatSession] = []
    @Published var currentSessionId: UUID?
    @Published var latestJobCards: [JobListingItem] = []
    @Published var pendingApplyURL: URL?
    
    // MARK: - Persona
    
    @Published var selectedPersona: AIPersonaType {
        didSet {
            savePersona()
            memoryManager.updatePreferredPersona(selectedPersona)
        }
    }
    
    // MARK: - Dependencies
    
    private let chatService = AIChatService.shared
    private let memoryManager: AIMemoryManager
    private weak var dataManager: DataManager?
    private var currentTask: Task<Void, Never>?
    private var welcomeTask: Task<Void, Never>?
    private var typingTask: Task<Void, Never>?
    private var streamTimeoutTask: Task<Void, Never>?
    private var loadingStartedAt: Date?
    private var didReceiveFirstChunk: Bool = false
    private var lastStreamActivityAt: Date?
    private var languageChangeCancellable: AnyCancellable?
    
    // MARK: - Temporary Greeting Tracking
    
    /// 追踪临时开场白的 ID（用户未回复时会被删除）
    private var temporaryGreetingId: UUID?
    /// 标记用户是否已回复过临时开场白
    private var userHasRepliedToGreeting: Bool = false
    
    // MARK: - Constants
    
    private let freeMonthlyLimit = MembershipPolicy.freeMonthlyAICallLimit
    private let sessionsStorageKey = "ai_chat_sessions"
    private let currentSessionKey = "ai_chat_current_session"
    private let usageCountKey = "ai_chat_usage_count"
    private let usageMonthKey = "ai_chat_usage_month"
    private let personaStorageKey = "ai_selected_persona"
    private let maxSessions = 20 // 最多保存 20 个会话
    private let maxMessagesPerSession = 50 // 每个会话最多保存 50 条消息，防止内存溢出
    nonisolated static let streamInactivityTimeoutSeconds: TimeInterval = 150
    private let streamFirstProgressDelayNanoseconds: UInt64 = 15_000_000_000
    private let streamStillWorkingDelayNanoseconds: UInt64 = 30_000_000_000
    private let streamWatchdogPollDelayNanoseconds: UInt64 = 10_000_000_000
    
    // MARK: - Computed Properties
    
    var isPro: Bool {
        if let usageInfo {
            return usageInfo.isPro
        }
        // 优先检查后端返回的 Pro 状态（支持手动设置会员）
        if AuthService.shared.isLoggedIn && AuthService.shared.isPro {
            return true
        }
        // 其次使用 StoreKitManager 检查苹果内购订阅
        if let storeKit = dataManager?.storeKitManager {
            return storeKit.hasAnyProSubscription
        }
        return dataManager?.isSubscriptionActive ?? false
    }
    
    var remainingCalls: Int {
        guard let usage = usageInfo else {
            return freeMonthlyLimit - localUsageCount
        }
        return usage.callsRemaining
    }
    
    var hasReachedLimit: Bool {
        if isPro { return false }
        return remainingCalls <= 0
    }
    
    var canSendMessage: Bool {
        !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !isLoading
    }
    
    // Local usage count for offline tracking
    private var localUsageCount: Int {
        get {
            let currentMonth = currentMonthString()
            let savedMonth = UserDefaults.standard.string(forKey: usageMonthKey)
            if savedMonth != currentMonth {
                // Reset count for new month
                UserDefaults.standard.set(0, forKey: usageCountKey)
                UserDefaults.standard.set(currentMonth, forKey: usageMonthKey)
                return 0
            }
            return UserDefaults.standard.integer(forKey: usageCountKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: usageCountKey)
            UserDefaults.standard.set(currentMonthString(), forKey: usageMonthKey)
        }
    }
    
    // MARK: - Initialization
    
    init(dataManager: DataManager? = nil, memoryManager: AIMemoryManager = .shared) {
        self.dataManager = dataManager
        self.memoryManager = memoryManager
        
        // Load saved persona
        if let savedRawValue = UserDefaults.standard.string(forKey: "ai_selected_persona"),
           let persona = AIPersonaType(rawValue: savedRawValue) {
            self.selectedPersona = persona
        } else {
            self.selectedPersona = .bestieBigSis
        }
        
        memoryManager.cleanupExpiredMemories()
        loadSessions()
        loadCurrentSession()
        latestJobCards = memoryManager.restoreCurrentSearchResults(for: currentSessionId)
        memoryManager.updatePreferredPersona(selectedPersona)
        
        // 欢迎消息由 onTabAppear 处理，初始化时不添加
        
        // 确保初始状态正确
        isLoading = false
        currentTask = nil
        
        // 监听语言变化
        setupLanguageChangeObserver()
        
        print("🤖 AIChatViewModel initialized - Sessions: \(chatSessions.count), Current: \(currentSessionId?.uuidString.prefix(8) ?? "none"), Persona: \(selectedPersona.rawValue)")
    }
    
    /// 设置语言变化监听
    private func setupLanguageChangeObserver() {
        languageChangeCancellable = NotificationCenter.default
            .publisher(for: NSNotification.Name("LanguageChanged"))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.handleLanguageChange()
            }
    }
    
    /// 处理语言变化
    private func handleLanguageChange() {
        // 检查是否只有欢迎消息（没有用户消息）
        let hasUserMessage = messages.contains { $0.role == .user }
        
        if !hasUserMessage && !messages.isEmpty {
            // 用户还没有提问，刷新欢迎消息
            print("🌐 Language changed, refreshing welcome message")
            
            // 取消当前欢迎消息流
            welcomeTask?.cancel()
            welcomeTask = nil
            
            // 清空消息并重新流式显示欢迎消息
            messages.removeAll()
            streamWelcomeMessage(for: selectedPersona)
        }
    }
    
    func setDataManager(_ dataManager: DataManager) {
        self.dataManager = dataManager
        refreshLongTermMemorySnapshot()
    }

    var currentJobStage: AIJobSearchStage {
        AIJobSearchStage.fromStoredStage(memoryManager.userProfile?.data.userStage)
    }

    var entryHeadline: String {
        selectedPersona.stageOpening(for: currentJobStage)
    }

    var entrySuggestion: String {
        selectedPersona.stageSuggestion(for: currentJobStage)
    }

    var entrySuggestionReason: String {
        selectedPersona.recommendationReason(for: currentJobStage, keyword: preferredPositionForEntry)
    }

    var entryQuickChips: [String] {
        Array(selectedPersona.homeQuickChips(for: currentJobStage).prefix(6))
    }

    var dailyRecommendationPackage: [String] {
        let nextAction = selectedPersona.proactiveReminder(for: currentJobStage)

        switch currentJobStage {
        case .exploring, .resumePolishing:
            return [
                "今日推荐岗位 3 个：先从\(preferredPositionForEntry ?? "目标岗位")开始。",
                "今日可跟进 1 项：完成一次简历关键段改写。",
                "今日最建议动作：\(nextAction)"
            ]
        case .activeApplying:
            return [
                "今日推荐岗位 3 个：扩大相邻岗位池，避免重复机会。",
                "今日可跟进 2 个：优先联系等待超过 3 天的投递。",
                "今日最建议动作：\(nextAction)"
            ]
        case .interviewPreparing:
            return [
                "今日推荐岗位 3 个：保底投递不断档。",
                "今日可跟进 2 个：同步维护已有投递进展。",
                "今日最建议动作：\(nextAction)"
            ]
        case .waitingResults:
            return [
                "今日推荐岗位 3 个：补齐等待期的机会池。",
                "今日可跟进 2 个：已面试或已投递岗位各 1 个。",
                "今日最建议动作：\(nextAction)"
            ]
        case .decisionComparing:
            let offerCount = memoryManager.userProfile?.data.stats.totalOffers ?? 0
            return [
                "今日推荐岗位 3 个：保留议价和谈判筹码。",
                "今日可跟进 2 个：确认 Offer 细节与入职条件。",
                "今日最建议动作：当前有 \(offerCount) 个 Offer，优先完成结构化比较。"
            ]
        }
    }

    var currentPersonaModeTitle: String {
        "\(selectedPersona.displayName)模式"
    }

    var currentPersonaModeSubtitle: String {
        switch selectedPersona {
        case .eunuchMode:
            return "说话更利落直接，适合快速推进。"
        case .youngerPuppy:
            return "更鼓励陪伴，适合降低求职压力。"
        case .sweetGirl:
            return "更轻松亲和，适合日常交流。"
        case .iceQueen:
            return "更冷静克制，适合要判断和结论的时候。"
        case .bestieBigSis:
            return "像靠谱朋友一样陪你拆下一步。"
        case .ceoAlpha:
            return "更结果导向，适合快速定优先级。"
        case .royalServant:
            return "更细致周到，适合慢慢补齐信息。"
        case .consultantPro:
            return "更专业结构化，适合做分析和比较。"
        }
    }

    var activeTaskTitle: String {
        switch currentJobStage {
        case .exploring:
            return "当前任务：先定求职方向"
        case .resumePolishing:
            return "当前任务：把简历改到可投"
        case .activeApplying:
            return "当前任务：继续推进投递"
        case .interviewPreparing:
            return "当前任务：准备下一场面试"
        case .waitingResults:
            return "当前任务：跟进结果并保留机会池"
        case .decisionComparing:
            return "当前任务：比较 Offer 并做决策"
        }
    }

    var activeTaskSubtitle: String {
        let position = preferredPositionForEntry ?? memoryManager.latestRecentSearch()?.filters.keyword ?? "目标岗位"
        switch currentJobStage {
        case .exploring:
            return "先明确 \(position) 的方向、城市和最低可接受条件。"
        case .resumePolishing:
            return "围绕 \(position) 把简历改到可投。"
        case .activeApplying:
            return "保持投递节奏，优先跟进高潜机会。"
        case .interviewPreparing:
            return "先把近期面试的关键追问准备扎实。"
        case .waitingResults:
            return "等待反馈时继续保底补投。"
        case .decisionComparing:
            return "把 Offer 放到同一张表里比较。"
        }
    }

    var softHeaderModel: AISoftHeaderModel {
        let stageTag = currentJobStage.displayName
        switch homePageState {
        case .firstEntry:
            return AISoftHeaderModel(
                title: "第一次来没关系，我们先从你现在最想解决的开始。",
                tag: "一起开始",
                summary: "你可以直接说想找什么工作，也可以把简历发我，我会先帮你理清下一步。"
            )
        case .working:
            return AISoftHeaderModel(
                title: "我在接着帮你往前推。",
                tag: stageTag,
                summary: workingStatusText
            )
        case .warmMemory:
            return AISoftHeaderModel(
                title: "我在，咱们接着来。",
                tag: stageTag,
                summary: resumableTaskHint
            )
        case .readyToAdvance:
            return AISoftHeaderModel(
                title: softHeaderTitle,
                tag: stageTag,
                summary: softHeaderSummary
            )
        }
    }

    var softHeaderTitle: String {
        switch currentJobStage {
        case .exploring:
            return "你这会儿更适合先把方向收一收。"
        case .resumePolishing:
            return "这会儿先把简历再推一小步最划算。"
        case .activeApplying:
            return "先把最值得推进的岗位排出来，会更省力。"
        case .interviewPreparing:
            return "离面试更近了，我们先抓最关键的部分。"
        case .waitingResults:
            return "先把跟进和保底节奏稳住，不用自己硬扛。"
        case .decisionComparing:
            return "现在更需要判断，而不是继续乱投。"
        }
    }

    var softHeaderSummary: String {
        switch currentJobStage {
        case .exploring:
            return "你最近还在看不同方向，我先帮你把目标岗位、城市和优先级收拢一下。"
        case .resumePolishing:
            return "你已经有可继续用的简历基础了，现在补强结果表达，会比重新开始更有效。"
        case .activeApplying:
            return "你手上已经有一批机会，先排优先级，再配合定向简历推进，命中率会更稳。"
        case .interviewPreparing:
            return "这会儿重点不是继续铺信息，而是把这场面试最可能问到的内容讲顺。"
        case .waitingResults:
            return "你已经推进到等待反馈阶段了，先跟进结果，同时保留补投节奏会更安心。"
        case .decisionComparing:
            return "你已经走到选择阶段，先把几个机会放到一套标准里看，会比凭感觉判断更稳。"
        }
    }

    var homePageState: AIHomePageState {
        switch pageState {
        case .streamingReply:
            return .working
        case .continuationReady:
            return .warmMemory
        case .emptyColdStart:
            return .firstEntry
        case .readyToAdvance, .activeConversation, .errorRecovery, .limitedState:
            return .readyToAdvance
        }
    }

    var pageState: AIChatPageState {
        if hasReachedLimit {
            return .limitedState
        }
        if shouldShowErrorRecovery {
            return .errorRecovery
        }
        if isLoading {
            return .streamingReply
        }
        if messages.contains(where: { $0.role == .user }) {
            return .activeConversation
        }
        if shouldPrioritizeContinuation {
            return .continuationReady
        }
        return hasContinuationContext ? .readyToAdvance : .emptyColdStart
    }

    private var continuationReferenceDate: Date? {
        let recentResumeDate = memoryManager.recentResumes?.data.resumes.first?.uploadTime
        let recentSearchDate = memoryManager.latestRecentSearch()?.timestamp
        let recentSummaryDate = memoryManager.conversationSummaries?.data.summaries.first?.timestamp
        return [recentResumeDate, recentSearchDate, recentSummaryDate]
            .compactMap { $0 }
            .max()
    }

    private var isContinuationFresh: Bool {
        guard let referenceDate = continuationReferenceDate else { return false }
        return Date().timeIntervalSince(referenceDate) <= 72 * 60 * 60
    }

    var shouldPrioritizeContinuation: Bool {
        guard hasStrongContinuationContext else { return false }
        guard isContinuationFresh else { return false }
        return !messages.contains(where: { $0.role == .user })
    }

    private var hasStrongContinuationContext: Bool {
        memoryManager.recentResumes?.data.resumes.first != nil ||
        memoryManager.latestRecentSearch() != nil ||
        (memoryManager.conversationSummaries?.data.summaries.first?.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
    }

    private var hasContinuationContext: Bool {
        hasStrongContinuationContext || hasWeakContinuationContext
    }

    private var hasWeakContinuationContext: Bool {
        let hasProfile = memoryManager.userProfile?.data.jobIntent?.position?.isEmpty == false
        let hasStage = !(memoryManager.userProfile?.data.userStage.isEmpty ?? true)
        return hasProfile || hasStage
    }

    var primaryTaskCardModel: AIPrimaryRecommendationCardModel? {
        guard !messages.contains(where: { $0.role == .user }) else { return nil }
        guard pageState == .readyToAdvance || pageState == .errorRecovery || pageState == .limitedState else { return nil }
        guard !shouldPrioritizeContinuation else { return nil }
        return AIPrimaryRecommendationCardModel(
            title: activeTaskCardTitle,
            reason: primaryTaskReasonText,
            primaryCTA: primaryTaskPrimaryCTA,
            secondaryCTA: primaryTaskSecondaryCTA,
            evidence: recommendationEvidence
        )
    }

    var recommendationEvidence: [String] {
        var evidence: [String] = []

        if let latestResume = dataManager?.resumes.sorted(by: { $0.lastUpdated > $1.lastUpdated }).first {
            evidence.append("基于你最近在处理的《\(latestResume.name)》")
        }

        if let latestSearch = memoryManager.latestRecentSearch() {
            let keyword = latestSearch.filters.keyword ?? latestSearch.query
            let city = latestSearch.filters.city ?? (latestSearch.filters.remote == true ? "远程优先" : nil)
            if let city {
                evidence.append("基于你最近搜索的 \(keyword) · \(city)")
            } else {
                evidence.append("基于你最近搜索的 \(keyword)")
            }
        }

        let upcomingInterviewCount = dataManager?.interviews.filter { $0.status == .scheduled || $0.status == .rescheduled }.count ?? 0
        if upcomingInterviewCount > 0 {
            evidence.append("基于你当前待准备的 \(upcomingInterviewCount) 场面试")
        }

        if let stage = memoryManager.userProfile?.data.userStage, !stage.isEmpty {
            evidence.append("基于你当前所处的求职阶段：\(currentJobStage.displayName)")
        }

        return Array(evidence.prefix(3))
    }

    var continuationCheckpointText: String? {
        if let latestResume = dataManager?.resumes.sorted(by: { $0.lastUpdated > $1.lastUpdated }).first {
            return "上次进行到：正在处理《\(latestResume.name)》"
        }
        if let latestSearch = memoryManager.latestRecentSearch() {
            let keyword = latestSearch.filters.keyword ?? latestSearch.query
            let city = latestSearch.filters.city ?? (latestSearch.filters.remote == true ? "远程优先" : "未限定城市")
            return "上次进行到：搜索 \(keyword) · \(city)"
        }
        if let summary = memoryManager.conversationSummaries?.data.summaries.first,
           !summary.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "上次进行到：\(summary.summary)"
        }
        return nil
    }

    var continuationEvidence: [String] {
        recommendationEvidence
    }

    var activeTaskCardTitle: String {
        switch currentJobStage {
        case .exploring:
            return "先把目标岗位方向收一收"
        case .resumePolishing:
            return "先把这份主简历改到更能投"
        case .activeApplying:
            return "先筛出最值得优先投的岗位"
        case .interviewPreparing:
            return "先过一轮这场面试最可能问到的问题"
        case .waitingResults:
            return "先跟进最关键的结果点"
        case .decisionComparing:
            return "先把这几个机会做一轮结构化比较"
        }
    }

    var primaryTaskReasonText: String {
        let position = preferredPositionForEntry ?? memoryManager.latestRecentSearch()?.filters.keyword ?? "目标岗位"
        switch currentJobStage {
        case .exploring:
            return "你现在的信息还比较散，先把 \(position) 的方向和范围定清楚，后面改简历和投递都会更准。"
        case .resumePolishing:
            return "你已经有一版基础简历了，现在优先补结果表达和岗位贴合度，会比重写更划算。"
        case .activeApplying:
            return "你手里已经不缺岗位，先分出高优先级，再去投和跟进，效率会明显更高。"
        case .interviewPreparing:
            return "现在最值得花时间的是临场表达准备，先把高频追问顺下来，会更安心。"
        case .waitingResults:
            return "这个阶段最怕完全被动等待，先盯住关键机会，再保留补投节奏，会更稳。"
        case .decisionComparing:
            return "你现在更需要判断标准，而不是继续堆信息，先比较清楚，后面每一步都会更确定。"
        }
    }

    var primaryTaskPrimaryCTA: String {
        switch currentJobStage {
        case .exploring:
            return "帮我定方向"
        case .resumePolishing:
            return "继续改这份简历"
        case .activeApplying:
            return "帮我排优先级"
        case .interviewPreparing:
            return "开始模拟面试"
        case .waitingResults:
            return "帮我跟进结果"
        case .decisionComparing:
            return "帮我比较机会"
        }
    }

    var primaryTaskSecondaryCTA: String? {
        switch currentJobStage {
        case .exploring:
            return "我先看看岗位"
        case .resumePolishing:
            return "换个岗位方向"
        case .activeApplying:
            return "继续找岗位"
        case .interviewPreparing:
            return "先整理自我介绍"
        case .waitingResults:
            return "继续补投"
        case .decisionComparing:
            return "先写跟进消息"
        }
    }

    var continuationCardModel: AITaskContinuationCardModel? {
        guard hasContinuationContext else { return nil }
        guard !messages.contains(where: { $0.role == .user }) else { return nil }
        guard shouldPrioritizeContinuation || pageState == .readyToAdvance || pageState == .streamingReply else { return nil }
        return AITaskContinuationCardModel(
            title: resumableTaskTitle,
            summary: whyContinueLastTaskText,
            reason: nextStepAfterResumeText,
            cta: continuationCTA,
            checkpoint: continuationCheckpointText,
            evidence: continuationEvidence
        )
    }

    var whyContinueLastTaskText: String {
        switch currentJobStage {
        case .exploring:
            return "先把上次看到一半的方向接上，比重新从头看更容易收敛目标。"
        case .resumePolishing:
            return "你已经有基础稿了，接着往下补关键点，会比重新起草更快到可投状态。"
        case .activeApplying:
            return "之前已经积累了一批机会，顺着上次的筛选继续，比继续扩列表更有效。"
        case .interviewPreparing:
            return "准备面试最怕断节奏，接着上次的内容练，会更容易把表达讲顺。"
        case .waitingResults:
            return "结果跟进本来就需要连续性，顺着上次的节点继续，更不容易漏掉关键机会。"
        case .decisionComparing:
            return "Offer 判断需要放在同一套标准里连续看，接着上次的比较会更清晰。"
        }
    }

    var nextStepAfterResumeText: String {
        switch currentJobStage {
        case .exploring:
            return "接下来我会帮你把方向、城市和优先级收成更清楚的一版。"
        case .resumePolishing:
            return "接着做的话，我会优先补项目结果和岗位贴合表达。"
        case .activeApplying:
            return "接下来更适合把高优先岗位挑出来，再决定先投谁、跟进谁。"
        case .interviewPreparing:
            return "接下来我会先带你走一轮高频追问，再补容易卡住的部分。"
        case .waitingResults:
            return "继续的话，我会先帮你整理最该跟进的对象和补投节奏。"
        case .decisionComparing:
            return "继续的话，我会把几个机会放到一张表里，帮你看清差异。"
        }
    }

    var continuationCTA: String {
        switch currentJobStage {
        case .exploring:
            return "继续定方向"
        case .resumePolishing:
            return "继续优化简历"
        case .activeApplying:
            return "继续筛岗位"
        case .interviewPreparing:
            return "继续准备面试"
        case .waitingResults:
            return "继续跟进"
        case .decisionComparing:
            return "继续比较"
        }
    }

    var judgementSuggestions: [String] {
        switch currentJobStage {
        case .exploring:
            return [
                "你现在看的岗位跨度有点大，先收成 1~2 个主方向会更稳。",
                "先把方向定清楚，后面简历和投递都会省很多力气。"
            ]
        case .resumePolishing:
            return [
                "这版简历框架已经有了，现在最缺的是结果和数据表达。",
                "如果准备投目标岗，优先补项目成果，会比继续改措辞更值。"
            ]
        case .activeApplying:
            return [
                "你现在更需要优先级，而不是继续无差别扩岗位列表。",
                "先筛出高潜机会，再配定向简历推进，效率会更高。"
            ]
        case .interviewPreparing:
            return [
                "这会儿最值得练的是表达和追问应对，不是继续刷泛题库。",
                "先把最可能被问到的几类问题走一遍，临场会更稳。"
            ]
        case .waitingResults:
            return [
                "等待期最怕完全停住，适度跟进加保底补投会更安心。",
                "先盯紧高优先结果点，再补新机会，比两边都散着做更好。"
            ]
        case .decisionComparing:
            return [
                "现在更重要的是统一比较标准，不然很容易在几个机会之间反复摇摆。",
                "如果还要谈薪，先把底线和优先项理清，会更有底气。"
            ]
        }
    }

    var visibleTaskQuickActions: [String] {
        Array(taskQuickActions.prefix(homePageState == .firstEntry ? 4 : 3))
    }

    var compactInputActions: [String] {
        Array(taskQuickActions.prefix(3))
    }

    var shouldShowWelcomeCards: Bool {
        messages.isEmpty
    }

    var shouldShowErrorRecovery: Bool {
        if let errorMessage, !errorMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return true
        }
        return messages.last?.status.isFailed ?? false
    }

    var errorRecoveryTitle: String {
        hasReachedLimit ? "本次对话暂时受限" : "这次回复没成功"
    }

    var errorRecoveryMessage: String {
        if hasReachedLimit {
            return isPro ? "当前能力暂时不可用，请稍后重试。" : "本月免费次数已用完，升级后可以继续使用 AI 助手。"
        }
        if let errorMessage, !errorMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return errorMessage
        }
        if case let .failed(message)? = messages.last?.status {
            return message
        }
        return "网络或服务有点不稳定，你可以重试刚才的问题，或者换个说法继续。"
    }

    var emptyStateTips: [String] {
        var tips: [String] = []
        if dataManager?.resumes.isEmpty ?? true {
            tips.append("你还没有上传简历，可以先从简历优化开始。")
        }
        if preferredPositionForEntry?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true,
           memoryManager.latestRecentSearch() == nil {
            tips.append("你还没明确目标岗位，告诉我想找什么方向，我可以先帮你收一收。")
        }
        if (dataManager?.interviews.filter { $0.status == .scheduled || $0.status == .rescheduled }.isEmpty ?? true) {
            tips.append("如果你最近有面试，也可以直接把面试信息丢给我来帮你准备。")
        }
        return Array(tips.prefix(2))
    }

    var shouldShowInputQuickActions: Bool {
        pageState == .emptyColdStart && !isLoading
    }

    var shouldShowCollapsedQuickEntry: Bool {
        pageState == .activeConversation || pageState == .errorRecovery || pageState == .limitedState
    }

    var collapsedQuickEntryTitle: String {
        if shouldShowErrorRecovery {
            return "试试这些快捷入口"
        }
        return "快捷入口"
    }

    var headerSubtitle: String {
        if homePageState == .working {
            return workingStatusText.compactSingleLine
        }
        if let continuation = continuationCardModel,
           homePageState != .firstEntry {
            return continuation.summary.compactSingleLine
        }
        return currentPersonaModeSubtitle.compactSingleLine
    }

    var usageBadgeText: String {
        if hasReachedLimit {
            return "ai.upgrade.pro".localized
        }
        return "本月还剩 \(remainingCalls) 次"
    }

    var headerModeTitle: String {
        currentPersonaModeTitle
    }


    var taskStatusSummary: String {
        switch currentJobStage {
        case .exploring:
            let city = memoryManager.userProfile?.data.jobIntent?.city ?? memoryManager.latestMentionedCity() ?? "待补充城市"
            return "当前阶段：\(currentJobStage.displayName) · 目标：\(preferredPositionForEntry ?? "待确定岗位") / \(city)"
        case .resumePolishing:
            let resumeCount = dataManager?.resumes.count ?? 0
            return "当前阶段：\(currentJobStage.displayName) · 已有简历 \(resumeCount) 份，先把主简历改到可投。"
        case .activeApplying:
            let applications = memoryManager.userProfile?.data.stats.totalApplications ?? 0
            return "当前阶段：\(currentJobStage.displayName) · 已投递 \(applications) 个岗位，下一步优先跟进高潜机会。"
        case .interviewPreparing:
            let count = dataManager?.interviews.filter { $0.status == .scheduled || $0.status == .rescheduled }.count ?? 0
            return "当前阶段：\(currentJobStage.displayName) · 近期待准备面试 \(count) 场。"
        case .waitingResults:
            let applications = memoryManager.userProfile?.data.stats.totalApplications ?? 0
            return "当前阶段：\(currentJobStage.displayName) · 已推进 \(applications) 个岗位，当前重点是跟进与保底补投。"
        case .decisionComparing:
            let offers = memoryManager.userProfile?.data.stats.totalOffers ?? 0
            return "当前阶段：\(currentJobStage.displayName) · 当前 Offer 数：\(offers)。"
        }
    }

    var workingStatusText: String {
        if isLoading {
            return "正在整理你的求职进度…"
        }
        if let recentSearch = memoryManager.latestRecentSearch() {
            let city = recentSearch.filters.city ?? (recentSearch.filters.remote == true ? "远程优先" : "未限定城市")
            let resultCount = max(recentSearch.resultCount, 0)
            let resultSummary = resultCount > 0 ? "，上次已经筛到 \(resultCount) 个结果" : ""
            return "最近看过 \(recentSearch.filters.keyword ?? recentSearch.query) · \(city)\(resultSummary)，可以继续往下筛。"
        }
        if let latestResume = dataManager?.resumes.sorted(by: { $0.lastUpdated > $1.lastUpdated }).first {
            return "最近在处理《\(latestResume.name)》，适合继续优化。"
        }
        return "正在为你判断下一步更适合推进什么。"
    }

    var suggestedPromptPlaceholder: String {
        if messages.contains(where: { $0.role == .user }) {
            switch currentJobStage {
            case .exploring:
                return "先说说你现在更想冲什么方向，我帮你一起收一收"
            case .resumePolishing:
                return "把想投的岗位发我，或者直接说：继续改这份简历"
            case .activeApplying:
                return "你可以直接说：帮我排优先级 / 继续找岗位"
            case .interviewPreparing:
                return "你可以直接说：开始模拟面试 / 帮我顺一遍自我介绍"
            case .waitingResults:
                return "你可以直接说：帮我跟进结果 / 继续补投"
            case .decisionComparing:
                return "你可以直接说：帮我比较机会 / 给我一个更稳的判断"
            }
        }

        switch currentJobStage {
        case .exploring:
            return homePageState == .firstEntry
                ? "直接说你想找什么工作，或者直接说：帮我找工作"
                : "告诉我你的目标岗位，或直接说：帮我找工作"
        case .resumePolishing:
            return "发我 JD，或直接说：继续改这份简历"
        case .activeApplying:
            return "可以直接说：继续上次任务 / 帮我跟进投递"
        case .interviewPreparing:
            return "可以直接说：准备下一场面试 / 帮我模拟提问"
        case .waitingResults:
            return "可以直接说：继续上次任务 / 帮我跟进结果"
        case .decisionComparing:
            return "可以直接说：比较 Offer / 帮我给结论"
        }
    }

    var modeQuickActions: [String] {
        var actions = [
            "帮我改简历",
            "给我推荐岗位",
            "看看这份简历匹不匹配",
            "陪我模拟面试"
        ]
        if hasContinuationContext {
            actions.append(AIChatMode.continueLastTask.title)
        }
        return actions
    }


    var taskQuickActions: [String] {
        modeQuickActions
    }


    func sendQuickAction(_ text: String) {
        let normalizedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch normalizedText {
        case AIChatMode.resumeOptimize.title, "帮我改简历":
            selectMode(.resumeOptimize)
            return
        case AIChatMode.jobRecommendation.title, "给我推荐岗位":
            selectMode(.jobRecommendation)
            return
        case AIChatMode.resumeMatch.title, "看看这份简历匹不匹配":
            selectMode(.resumeMatch)
            return
        case AIChatMode.interviewMock.title, "陪我模拟面试":
            selectMode(.interviewMock)
            return
        case AIChatMode.continueLastTask.title, "接着上次继续":
            selectMode(.continueLastTask)
            return
        default:
            inputText = text
            sendMessage()
        }
    }

    func selectMode(_ mode: AIChatMode) {
        switch mode {
        case .resumeOptimize:
            _ = handleResumeIntent("修改简历")
        case .jobRecommendation:
            Task { _ = await handleJobSearchIntent("推荐工作") }
        case .resumeMatch:
            _ = handleResumeMatchIntent()
        case .interviewMock:
            _ = handleInterviewModeIntent()
        case .continueLastTask:
            _ = handleResumeLastTaskIntent()
        }
    }


    func followUpSuggestions(for message: ChatMessage) -> [String] {
        guard message.role == .assistant else { return [] }
        if let custom = message.followUpSuggestions, !custom.isEmpty {
            return Array(custom.prefix(4))
        }

        let hasResume = !(dataManager?.resumes.isEmpty ?? true)
        let hasPosition = !(preferredPositionForEntry?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) || memoryManager.latestRecentSearch() != nil
        let hasInterview = !(dataManager?.interviews.filter { $0.status == .scheduled || $0.status == .rescheduled }.isEmpty ?? true)
        let hasOffers = (memoryManager.userProfile?.data.stats.totalOffers ?? 0) >= 2
        let hasResumeTarget = hasResume && hasPosition

        switch currentJobStage {
        case .exploring:
            return hasPosition
                ? ["推荐工作", "缩小岗位方向", "告诉我想找哪座城市"]
                : ["补充想找的岗位", "告诉我想找哪座城市", "推荐工作"]
        case .resumePolishing:
            if !hasResume {
                return ["上传简历", "看看简历需要准备什么", "推荐工作"]
            }
            if hasResumeTarget {
                return ["继续优化简历", "开始简历匹配分析", "先看简历问题"]
            }
            return ["开始简历优化", "上传目标 JD", "先看简历问题"]
        case .activeApplying:
            return hasPosition
                ? ["继续筛岗位", "排一下投递优先级", "生成沟通话术"]
                : ["补充想找的岗位", "推荐工作", "告诉我想找哪座城市"]
        case .interviewPreparing:
            return hasInterview || hasPosition
                ? ["开始模拟面试", "继续追问项目细节", "整理面试反问"]
                : ["告诉我面试岗位", "先练自我介绍", "模拟面试"]
        case .waitingResults:
            return ["写一条跟进消息", "继续补投", "看看下一步"]
        case .decisionComparing:
            return hasOffers
                ? ["拉表比较 Offer", "直接给我建议", "补一版谈薪策略"]
                : ["推荐工作", "继续补投", "看看下一步"]
        }
    }

    private var hasResumeForActions: Bool {
        !(dataManager?.resumes.isEmpty ?? true)
    }

    private var hasJobPreferenceForActions: Bool {
        !(preferredPositionForEntry?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) || memoryManager.latestRecentSearch() != nil
    }

    private var hasUpcomingInterviewForActions: Bool {
        !(dataManager?.interviews.filter { $0.status == .scheduled || $0.status == .rescheduled }.isEmpty ?? true)
    }

    private var hasJDContextForActions: Bool {
        navigationCoordinatorShouldMatchContextAvailable || hasJobPreferenceForActions
    }

    private var navigationCoordinatorShouldMatchContextAvailable: Bool {
        false
    }

    private func updateMessage(
        id: UUID,
        _ mutate: (inout ChatMessage) -> Void
    ) {
        guard let index = messages.firstIndex(where: { $0.id == id }) else { return }
        var updatedMessages = messages
        mutate(&updatedMessages[index])
        messages = updatedMessages
    }

    private func startStreamWatchdog(for loadingMessageId: UUID) {
        cancelStreamWatchdog()
        loadingStartedAt = Date()
        lastStreamActivityAt = loadingStartedAt
        didReceiveFirstChunk = false
        streamTimeoutTask = Task { @MainActor [weak self] in
            guard let self = self else { return }
            try? await Task.sleep(nanoseconds: self.streamFirstProgressDelayNanoseconds)
            guard !Task.isCancelled, self.isLoading else { return }
            if let index = self.messages.firstIndex(where: { $0.id == loadingMessageId && $0.status == .streaming }),
               self.messages[index].content.isEmpty {
                self.updateMessage(id: loadingMessageId) { message in
                    message.content = "还在努力整理结果…"
                }
            }

            try? await Task.sleep(nanoseconds: self.streamStillWorkingDelayNanoseconds)
            guard !Task.isCancelled, self.isLoading else { return }
            if let index = self.messages.firstIndex(where: { $0.id == loadingMessageId && $0.status == .streaming }),
               self.messages[index].content == "还在努力整理结果…" {
                self.updateMessage(id: loadingMessageId) { message in
                    message.content = "模型还在生成，稍等一下…"
                }
            }

            while !Task.isCancelled, self.isLoading {
                try? await Task.sleep(nanoseconds: self.streamWatchdogPollDelayNanoseconds)
                guard !Task.isCancelled, self.isLoading else { return }

                if Self.shouldFailStreamForInactivity(
                    startedAt: self.loadingStartedAt,
                    lastActivityAt: self.lastStreamActivityAt
                ) {
                    self.handleStreamTimeout(loadingMessageId: loadingMessageId)
                    return
                }
            }
        }
    }

    private func cancelStreamWatchdog() {
        streamTimeoutTask?.cancel()
        streamTimeoutTask = nil
        loadingStartedAt = nil
        lastStreamActivityAt = nil
        didReceiveFirstChunk = false
    }

    static func shouldFailStreamForInactivity(
        startedAt: Date?,
        lastActivityAt: Date?,
        now: Date = Date(),
        timeout: TimeInterval = streamInactivityTimeoutSeconds
    ) -> Bool {
        guard let referenceDate = lastActivityAt ?? startedAt else {
            return false
        }
        return now.timeIntervalSince(referenceDate) >= timeout
    }

    private func markStreamActivity() {
        lastStreamActivityAt = Date()
    }

    private func handleStreamTimeout(loadingMessageId: UUID) {
        currentTask?.cancel()
        currentTask = nil
        isLoading = false
        if messages.firstIndex(where: { $0.id == loadingMessageId }) != nil {
            updateMessage(id: loadingMessageId) { message in
                message.content = "这次模型响应超过 150 秒，你可以重试。"
                message.status = .failed("请求超时，请重试")
            }
        }
        errorMessage = "请求超时，请重试"
        saveMessages()
    }

    var resumableTaskTitle: String {
        if let latestResume = memoryManager.recentResumes?.data.resumes.first {
            return "上次做到：简历《\(latestResume.fileName)》还可以继续优化"
        }
        if let latestSearch = memoryManager.latestRecentSearch() {
            let keyword = latestSearch.filters.keyword ?? latestSearch.query
            let city = latestSearch.filters.city ?? (latestSearch.filters.remote == true ? "远程" : "未限定城市")
            return "上次做到：搜索 \(keyword) · \(city)"
        }
        if let summary = memoryManager.conversationSummaries?.data.summaries.first,
           !summary.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "上次做到：\(summary.summary)"
        }
        return activeTaskTitle
    }

    var resumableTaskHint: String {
        if let latestResume = memoryManager.recentResumes?.data.resumes.first {
            return "我可以继续围绕《\(latestResume.fileName)》做定向优化，或者接着同步职业档案。"
        }
        if let latestSearch = memoryManager.latestRecentSearch() {
            let keyword = latestSearch.filters.keyword ?? latestSearch.query
            return "上次已经帮你搜过 \(keyword)，可以继续筛职位、加入首页管理，或改成定向简历。"
        }
        if let summary = memoryManager.conversationSummaries?.data.summaries.first,
           !summary.keyTopics.isEmpty {
            return "最近一次对话重点：\(summary.keyTopics.prefix(3).joined(separator: " / "))。现在可以直接续上。"
        }
        return activeTaskSubtitle
    }
    
    // MARK: - Public Methods
    
    /// Send a message to the AI assistant
    func sendMessage() {
        print("💬 sendMessage called")
        
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            print("💬 Empty text, returning")
            return
        }
        
        print("💬 Sending: \(text.prefix(50))")
        
        // Check usage limit
        if hasReachedLimit {
            #if DEBUG
            print("💬 Rate limit reached")
            #endif
            showUpgradePrompt = true
            return
        }
        
        // Cancel welcome message streaming if in progress
        cancelWelcomeStreaming()
        
        // Cancel any existing streaming task
        if let existingTask = currentTask {
            #if DEBUG
            print("💬 Cancelling previous task")
            #endif
            existingTask.cancel()
            currentTask = nil
            isLoading = false
            
            // Clean up any streaming messages
            if let index = messages.lastIndex(where: { $0.status == .streaming }) {
                if messages[index].content.isEmpty {
                    messages.remove(at: index)
                } else {
                    updateMessage(id: messages[index].id) { message in
                        message.status = .sent
                    }
                }
            }
        }
        
        // Create user message
        let userMessage = ChatMessage(
            role: .user,
            content: text,
            status: .sent,
            sceneType: selectedScene
        )
        messages.append(userMessage)
        rememberUserHints(from: text)
        
        // 标记用户已回复开场白（使临时开场白变为正式消息）
        markUserRepliedToGreeting()
        
        // Clear input and scene
        inputText = ""
        let scene = selectedScene ?? .general
        selectedScene = nil

        currentTask = Task {
            if scene == .general, await handleLocalAgentIntentIfNeeded(text) {
                await MainActor.run {
                    self.isLoading = false
                    self.saveMessages()
                }
                return
            }

            await MainActor.run {
                self.startStreamingMessage(text: text, scene: scene)
            }
        }
    }
    
    /// Select a scene and fill prompt template
    func selectScene(_ scene: ChatSceneType) {
        selectedScene = scene
        if !scene.promptTemplate.isEmpty {
            inputText = scene.promptTemplate
        }
    }
    
    private func startStreamingMessage(text: String, scene: ChatSceneType) {
        let loadingMessage = ChatMessage.loadingMessage(content: "AI 正在思考…")
        messages.append(loadingMessage)

        isLoading = true
        errorMessage = nil
        startStreamWatchdog(for: loadingMessage.id)

        let history = messages.filter {
            $0.role != .system &&
            $0.status != .streaming &&
            $0.id != loadingMessage.id
        }

        let context = dataManager.flatMap { AIChatService.buildContextSummary(from: $0) }

        currentTask = Task {
            await streamChat(
                message: text,
                scene: scene,
                context: context,
                history: history,
                loadingMessageId: loadingMessage.id
            )
        }
    }

    /// Retry failed message
    func retryMessage(_ messageId: UUID) {
        guard let index = messages.firstIndex(where: { $0.id == messageId }),
              case .failed = messages[index].status else {
            return
        }
        
        // Find the user message before this failed assistant message
        var userMessageIndex: Int?
        for i in stride(from: index - 1, through: 0, by: -1) {
            if messages[i].role == .user {
                userMessageIndex = i
                break
            }
        }
        
        guard let userIdx = userMessageIndex else { return }
        
        let userMessage = messages[userIdx]
        
        // Remove failed message
        messages.remove(at: index)
        
        // Re-send with the original user message
        inputText = userMessage.content
        selectedScene = userMessage.sceneType
        
        // Remove the user message too (will be re-added)
        if let idx = messages.firstIndex(where: { $0.id == userMessage.id }) {
            messages.remove(at: idx)
        }
        
        sendMessage()
    }
    
    /// Clear all messages and start new session
    func clearMessages() {
        // 保存当前会话到历史（如果有内容）
        saveCurrentSessionToHistory()
        memoryManager.clearSessionMemories()
        latestJobCards = []
        
        // 创建新会话
        startNewSession()
    }
    
    /// Start a new chat session
    func startNewSession() {
        // Cancel any existing welcome streaming
        welcomeTask?.cancel()
        
        // 保存当前会话
        saveCurrentSessionToHistory()
        
        // 创建新会话（使用当前人格）
        let newSession = ChatSession(personaType: selectedPersona)
        currentSessionId = newSession.id
        messages = []
        latestJobCards = []
        memoryManager.clearSessionMemories()
        
        // Stream welcome message with typing animation
        streamWelcomeMessage(for: selectedPersona)
        
        // 保存当前会话 ID
        UserDefaults.standard.set(newSession.id.uuidString, forKey: currentSessionKey)
    }
    
    /// Load a specific session from history
    func loadSession(_ session: ChatSession) {
        // Cancel any existing welcome streaming
        welcomeTask?.cancel()
        
        // 保存当前会话
        saveCurrentSessionToHistory()
        
        // 加载选中的会话，限制消息数量防止内存溢出
        currentSessionId = session.id
        let loadedMessages = session.messages.suffix(maxMessagesPerSession).map { $0.toChatMessage() }
        messages = Array(loadedMessages)
        latestJobCards = memoryManager.restoreCurrentSearchResults(for: session.id)
        
        // 切换到该会话使用的人格
        selectedPersona = session.personaType
        
        // 如果消息为空，添加欢迎消息（带打字动画）
        if messages.isEmpty {
            streamWelcomeMessage(for: session.personaType)
        }
        
        // 保存当前会话 ID
        UserDefaults.standard.set(session.id.uuidString, forKey: currentSessionKey)
        
        print("📂 Loaded session: \(session.id.uuidString.prefix(8)), persona: \(session.personaType.rawValue)")
    }
    
    /// Delete a session from history
    func deleteSession(_ session: ChatSession) {
        chatSessions.removeAll { $0.id == session.id }
        saveSessions()
        
        // 如果删除的是当前会话，创建新会话
        if session.id == currentSessionId {
            startNewSession()
        }
    }
    
    /// Get sorted sessions (most recent first)
    var sortedSessions: [ChatSession] {
        chatSessions.sorted { $0.updatedAt > $1.updatedAt }
    }
    
    /// Fetch usage info from server
    func fetchUsageInfo() async {
        do {
            usageInfo = try await chatService.getUsage()
        } catch {
            #if DEBUG
            print("❌ Failed to fetch usage: \(error)")
            #endif
        }
    }
    
    /// Cancel current streaming
    func cancelStreaming() {
        currentTask?.cancel()
        currentTask = nil
        cancelStreamWatchdog()
        isLoading = false
        
        // Update loading message to cancelled state - 保留已输出的内容
        if let index = messages.lastIndex(where: { $0.status == .streaming }) {
            if messages[index].content.isEmpty {
                messages.remove(at: index)
            } else {
                updateMessage(id: messages[index].id) { message in
                    message.status = .failed("已停止")
                }
            }
        }
        
        // 无论如何都保存当前状态
        saveMessages()
    }
    
    // MARK: - Private Methods
    
    private func streamChat(
        message: String,
        scene: ChatSceneType,
        context: String?,
        history: [ChatMessage],
        loadingMessageId: UUID
    ) async {
        print("🚀 streamChat called - message: \(message.prefix(50))")
        
        do {
            var fullContent = ""
            var usageCountResult: Int = 0
            var agentTraceResult: AIChatAgentTrace?
            
            print("🔄 Starting stream loop...")
            
            for try await event in chatService.streamChatAsync(
                message: message,
                sceneType: scene,
                contextSummary: context,
                history: Array(history.suffix(10)),
                isPro: isPro,
                persona: selectedPersona
            ) {
                // Check for cancellation
                if Task.isCancelled {
                    print("⚠️ Task cancelled, breaking loop")
                    break
                }

                markStreamActivity()
                
                switch event {
                case .message(let content, _, let truncated):
                    if !didReceiveFirstChunk {
                        didReceiveFirstChunk = true
                    }
                    fullContent += content
                    // 如果响应被截断，追加提示
                    if truncated {
                        fullContent += "\n\n---\n*[回复过长，已自动截断。请尝试拆分问题或要求更简洁的回答。]*"
                    }
                    if messages.firstIndex(where: { $0.id == loadingMessageId }) != nil {
                        let streamingContent = fullContent
                        updateMessage(id: loadingMessageId) { message in
                            if message.status == .streaming {
                                message.content = streamingContent
                            }
                        }
                    }
                    
                case .done(let usageCount, let agentTrace):
                    print("🎉 ViewModel received .done event, fullContent length: \(fullContent.count)")
                    usageCountResult = usageCount
                    agentTraceResult = agentTrace
                    
                case .error(let code, let errorMsg):
                    print("❌ ViewModel received .error event: \(code) - \(errorMsg)")
                    cancelStreamWatchdog()
                    
                    // Handle error immediately
                    if messages.firstIndex(where: { $0.id == loadingMessageId }) != nil {
                        if code == "RATE_LIMIT_EXCEEDED" {
                            updateMessage(id: loadingMessageId) { message in
                                message.status = .failed("ai.error.rate.limit".localized)
                                message.content = fullContent.isEmpty ? "ai.error.no.response".localized : fullContent
                            }
                            showUpgradePrompt = true
                            // 更新使用次数为0，确保UI显示正确
                            localUsageCount = freeMonthlyLimit
                            usageInfo = AIUsageInfo(
                                callsUsed: freeMonthlyLimit,
                                callsLimit: freeMonthlyLimit,
                                callsRemaining: 0,
                                isPro: false
                            )
                        } else {
                            updateMessage(id: loadingMessageId) { message in
                                message.status = .failed(errorMsg)
                                message.content = fullContent.isEmpty ? "ai.error.no.response".localized : fullContent
                            }
                        }
                    }
                    
                    errorMessage = errorMsg
                    isLoading = false
                    return
                }
            }
            
            print("🔚 Stream loop ended, fullContent length: \(fullContent.count)")
            
            // Check for cancellation before starting animation
            if Task.isCancelled {
                print("⚠️ Task cancelled after stream loop")
                return
            }
            
            // Start typing animation for the response
            guard !fullContent.isEmpty else {
                cancelStreamWatchdog()
                if messages.firstIndex(where: { $0.id == loadingMessageId }) != nil {
                    updateMessage(id: loadingMessageId) { message in
                        message.content = "ai.error.no.response".localized
                        message.status = .sent
                    }
                }
                isLoading = false
                return
            }
            
            // Animate the response with typing effect
            await animateTyping(
                content: fullContent,
                messageId: loadingMessageId,
                usageCount: usageCountResult,
                agentTrace: agentTraceResult
            )
            
        } catch {
            cancelStreamWatchdog()
            // Handle streaming error
            if messages.firstIndex(where: { $0.id == loadingMessageId }) != nil {
                updateMessage(id: loadingMessageId) { message in
                    message.status = .failed(error.localizedDescription)
                    message.content = "ai.error.request.failed".localized
                }
            }
            
            errorMessage = error.localizedDescription
            isLoading = false
        }
    }
    
    /// Finalize AI response immediately after stream completion.
    /// 不再做二次打字动画，避免中长回复卡在半截、必须切页才刷新的问题。
    private func animateTyping(
        content: String,
        messageId: UUID,
        usageCount: Int,
        agentTrace: AIChatAgentTrace? = nil
    ) async {
        var displayContent = content
        var pendingAction: AIAction?

        if let parsed = parseAIAction(from: content) {
            displayContent = parsed.displayContent
            pendingAction = parsed.action
            print("🎯 Found AI action in response, display content length: \(displayContent.count)")
        }

        if messages.firstIndex(where: { $0.id == messageId }) != nil {
            updateMessage(id: messageId) { message in
                message.content = displayContent
                message.status = .sent
            }
        }

        if isPro {
            usageInfo = AIUsageInfo(
                callsUsed: 0,
                callsLimit: -1,
                callsRemaining: -1,
                isPro: true
            )
        } else {
            let remaining = max(0, usageCount)
            let used = freeMonthlyLimit - remaining
            localUsageCount = used
            usageInfo = AIUsageInfo(
                callsUsed: used,
                callsLimit: freeMonthlyLimit,
                callsRemaining: remaining,
                isPro: false
            )
        }

        cancelStreamWatchdog()
        isLoading = false
        print("✅ Response finalized immediately, remaining: \(usageCount)")
        saveMessages()

        appendMemoryUpdateCardsIfNeeded(from: agentTrace)

        if let action = pendingAction {
            await executeAIAction(action, messageId: messageId)
        }
    }

    private func appendMemoryUpdateCardsIfNeeded(from trace: AIChatAgentTrace?) {
        guard let trace else { return }

        let written = trace.writtenMemories
        let candidates = trace.memoryCandidates
        let blocked = trace.blockedMemories
        guard !written.isEmpty || !candidates.isEmpty || !blocked.isEmpty else { return }

        var cards: [AIAgentCard] = []
        cards.append(contentsOf: written.prefix(2).map { memoryUpdateCard(for: $0, mode: .saved) })
        cards.append(contentsOf: candidates.prefix(2).map { memoryUpdateCard(for: $0, mode: .candidate) })
        cards.append(contentsOf: blocked.prefix(1).map { memoryUpdateCard(for: $0, mode: .blocked) })
        cards = Array(cards.prefix(3))

        let content: String
        if !written.isEmpty && candidates.isEmpty {
            content = "我顺手更新了一点关于你的求职记忆。"
        } else if !candidates.isEmpty {
            content = "我发现几条可能值得长期记住的信息，先放在这里等你确认。"
        } else {
            content = "有些信息我判断不适合自动记住，只作为本次对话提示。"
        }

        appendAssistantCardMessage(content: content, cards: cards)
    }

    private enum MemoryUpdateCardMode {
        case saved
        case candidate
        case blocked
    }

    private func memoryUpdateCard(for memory: AIMemoryTraceItem, mode: MemoryUpdateCardMode) -> AIAgentCard {
        let typeLabel = displayName(forMemoryType: memory.resolvedType)
        let keyLabel = displayName(forMemoryKey: memory.key)
        let confidenceText = memory.confidence.map { "置信度 \(Int(($0 * 100).rounded()))%" }
        let subtitle = [typeLabel, keyLabel, confidenceText].compactMap { $0 }.joined(separator: " · ")
        let value = memory.value?.trimmingCharacters(in: .whitespacesAndNewlines)
        let bodyParts = [
            value.map { "“\(String($0.prefix(180)))\($0.count > 180 ? "..." : "")”" },
            memory.decisionReason
        ].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }

        let title: String
        let status: String
        var buttons: [AIAgentCardButton] = []

        switch mode {
        case .saved:
            title = "Jojo 已记住"
            status = "已用于后续个性化推荐"
            if let memoryId = memory.memoryId {
                buttons.append(
                    AIAgentCardButton(
                        title: "撤销这条记忆",
                        action: AIAgentAction(
                            actionType: .archiveMemory,
                            cardType: .memoryUpdate,
                            payload: ["memory_id": memoryId],
                            confirmRequired: false,
                            successCallback: "已撤销",
                            errorCallback: "撤销失败"
                        )
                    )
                )
            }
        case .candidate:
            title = "候选记忆"
            status = "等待你确认"
            if let memoryId = memory.memoryId {
                buttons.append(
                    AIAgentCardButton(
                        title: "保存为长期记忆",
                        action: AIAgentAction(
                            actionType: .approveMemory,
                            cardType: .memoryUpdate,
                            payload: ["memory_id": memoryId],
                            confirmRequired: false,
                            successCallback: "已保存",
                            errorCallback: "保存失败"
                        )
                    )
                )
                buttons.append(
                    AIAgentCardButton(
                        title: "先不保存",
                        action: AIAgentAction(
                            actionType: .archiveMemory,
                            cardType: .memoryUpdate,
                            payload: ["memory_id": memoryId],
                            confirmRequired: false,
                            successCallback: "已忽略",
                            errorCallback: "操作失败"
                        )
                    )
                )
            }
        case .blocked:
            title = "未保存的提示"
            status = "仅用于本次对话"
        }

        return AIAgentCard(
            cardType: .memoryUpdate,
            title: title,
            subtitle: subtitle.isEmpty ? nil : subtitle,
            body: bodyParts.joined(separator: "\n"),
            status: status,
            buttons: buttons
        )
    }

    private func displayName(forMemoryType type: String) -> String {
        switch type {
        case "goal":
            return "目标"
        case "preference":
            return "偏好"
        case "skill":
            return "技能"
        case "profile":
            return "画像"
        case "conversation_summary":
            return "阶段摘要"
        case "explicit":
            return "明确记忆"
        default:
            return "记忆"
        }
    }

    private func displayName(forMemoryKey key: String?) -> String? {
        guard let key, !key.isEmpty else { return nil }
        switch key {
        case "target_role":
            return "目标岗位"
        case "job_preference":
            return "岗位偏好"
        case "career_preference":
            return "求职偏好"
        default:
            return key.replacingOccurrences(of: "_", with: " ")
        }
    }

    private func approveMemory(memoryId: String) async {
        do {
            _ = try await chatService.updateAgentMemoryStatus(memoryId: memoryId, status: "active")
            updateLatestCard(
                matchingActionType: .approveMemory,
                status: "已保存为长期记忆",
                disableMatchingActions: [.approveMemory, .archiveMemory]
            )
            appendAssistantMessage("好，我已经把这条保存为长期记忆。")
        } catch {
            updateLatestCard(matchingActionType: .approveMemory, status: "保存失败")
            appendAssistantMessage("保存这条记忆失败：\(error.localizedDescription)")
        }
    }

    private func archiveMemory(memoryId: String) async {
        do {
            try await chatService.archiveAgentMemory(memoryId: memoryId)
            updateLatestCard(
                matchingActionType: .archiveMemory,
                status: "已撤销 / 已忽略",
                disableMatchingActions: [.approveMemory, .archiveMemory]
            )
            appendAssistantMessage("已处理，这条不会再用于后续个性化。")
        } catch {
            updateLatestCard(matchingActionType: .archiveMemory, status: "操作失败")
            appendAssistantMessage("处理这条记忆失败：\(error.localizedDescription)")
        }
    }
    
    // MARK: - Local Agent Intents

    private func handleLocalAgentIntentIfNeeded(_ text: String) async -> Bool {
        let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return false }

        if text.contains("模拟面试") || text.contains("开始面试") {
            return handleInterviewModeIntent()
        }

        if text.contains("简历匹配") || text.contains("匹配分析") {
            return handleResumeMatchIntent()
        }

        if isResumeLastTaskIntent(normalized) {
            return handleResumeLastTaskIntent()
        }

        if isProgressIntent(normalized) {
            return handleProgressIntent()
        }

        if isFollowUpApplicationsIntent(normalized) {
            return handleFollowUpApplicationsIntent()
        }

        if isInterviewPrepIntent(normalized) {
            return handleInterviewPrepIntent()
        }

        if isOfferComparisonIntent(normalized) {
            return handleOfferComparisonIntent()
        }

        if isDirectionSelectionIntent(normalized) {
            return handleDirectionSelectionIntent(normalized)
        }

        if isResumeIntent(normalized) {
            return handleResumeIntent(normalized)
        }

        if isModifyJobIntent(normalized) {
            return handleModifyJobIntent(normalized)
        }

        if await handlePendingSearchInquiryIfNeeded(normalized) {
            return true
        }

        if isJobSearchIntent(normalized) {
            return await handleJobSearchIntent(normalized)
        }

        if normalized.contains("查看") && (normalized.contains("职位") || normalized.contains("详情")) {
            return handleViewJobDetailIntent(normalized)
        }

        if isApplyJobIntent(normalized) {
            return await handleApplyJobIntent(normalized)
        }

        if normalized.contains("取消收藏") || normalized.contains("移除收藏") {
            return await handleUnsaveJobIntent(normalized)
        }

        if normalized.contains("收藏") {
            return await handleSaveJobIntent(normalized)
        }

        if normalized.contains("加入首页") || normalized.contains("加入首页管理") || normalized.contains("加入求职管理") {
            return await handleAddJobToDashboardIntent(normalized)
        }

        return false
    }

    private func handlePendingSearchInquiryIfNeeded(_ text: String) async -> Bool {
        guard let sessionId = currentSessionId,
              let inquiryState = memoryManager.inquiryState,
              inquiryState.sessionId == sessionId.uuidString,
              inquiryState.data.currentIntent == "search_jobs" else {
            return false
        }

        let extractedPosition = extractJobKeyword(from: text)
        let extractedCity = extractCity(from: text)
        let containsRemotePreference = text.contains("远程") || text.contains("remote") || text.contains("不限")
        let isLikelySearchFollowUp = extractedPosition != nil || extractedCity != nil || containsRemotePreference

        guard isLikelySearchFollowUp else {
            return false
        }

        var collectedParams = inquiryState.data.collectedParams
        if let extractedPosition, collectedParams["position"]?.isEmpty != false {
            collectedParams["position"] = extractedPosition
        }
        if let extractedCity {
            collectedParams["city"] = extractedCity
        }
        if containsRemotePreference {
            collectedParams["remote"] = "1"
        }

        let historyItem = inquiryState.data.lastInquiry.map {
            AIInquiryHistoryItem(asked: $0, answered: text)
        }

        var missingParams: [String] = []
        if (collectedParams["position"] ?? "").isEmpty {
            missingParams.append("position")
        }
        if (collectedParams["city"] ?? "").isEmpty && collectedParams["remote"] != "1" {
            missingParams.append("city")
        }

        if missingParams.contains("position") {
            memoryManager.setInquiryState(
                sessionId: currentSessionId,
                intent: "search_jobs",
                requiredParams: ["position", "city"],
                collectedParams: collectedParams,
                missingParams: ["position"],
                lastInquiry: "你想找什么岗位？",
                appendHistory: historyItem
            )
            appendAssistantMessage("我先记下你的偏好，还差一个关键信息：你想找什么岗位？")
            return true
        }

        if missingParams.contains("city") {
            memoryManager.setInquiryState(
                sessionId: currentSessionId,
                intent: "search_jobs",
                requiredParams: ["position", "city"],
                collectedParams: collectedParams,
                missingParams: ["city"],
                lastInquiry: "在哪个城市？",
                appendHistory: historyItem
            )
            let position = collectedParams["position"] ?? "这个岗位"
            appendAssistantCardMessage(
                content: "收到，先按“\(position)”继续。还差一个条件：你想在哪个城市找？",
                cards: [
                    AIAgentCard(
                        cardType: .form,
                        title: "补充目标城市",
                        subtitle: "一次只补一个关键条件",
                        body: "你也可以直接回复：上海 / 深圳 / 杭州 / 远程。",
                        status: "待填写",
                        buttons: quickCityButtons(keyword: position)
                    )
                ]
            )
            return true
        }

        memoryManager.clearInquiryState()

        var query = "帮我找\(collectedParams["position"] ?? text)职位"
        if let city = collectedParams["city"], !city.isEmpty {
            query += "，\(city)"
        } else if collectedParams["remote"] == "1" {
            query += "，远程"
        }
        return await handleJobSearchIntent(query)
    }

    private func isResumeLastTaskIntent(_ text: String) -> Bool {
        text.contains("继续上次任务") || text.contains("继续之前的任务") || text.contains("继续刚才") || text.contains("接着上次") || text.contains("恢复上次任务")
    }

    private func isProgressIntent(_ text: String) -> Bool {
        text.contains("求职进度") || text.contains("投递统计") || text.contains("投递情况") || text.contains("进度")
    }

    private func isFollowUpApplicationsIntent(_ text: String) -> Bool {
        (text.contains("跟进") && (text.contains("投递") || text.contains("申请") || text.contains("岗位"))) ||
        text.contains("跟催") ||
        text.contains("催进度") ||
        text.contains("查看已投递")
    }

    private func isInterviewPrepIntent(_ text: String) -> Bool {
        text.contains("面试准备") || (text.contains("准备") && text.contains("面试")) || text.contains("帮我准备面试")
    }

    private func isResumeIntent(_ text: String) -> Bool {
        text.contains("简历") || text.contains("职业档案") || text.contains("上传文件") || text.contains("看我简历问题")
    }

    private func isDirectionSelectionIntent(_ text: String) -> Bool {
        (text.contains("方向") && (text.contains("怎么选") || text.contains("怎么定") || text.contains("怎么判断"))) ||
        text.contains("看看方向怎么选") ||
        text.contains("先定目标岗位")
    }

    private func isModifyJobIntent(_ text: String) -> Bool {
        text.contains("修改求职意向") ||
        text.contains("更新求职意向") ||
        text.contains("调整求职意向") ||
        text.contains("改求职意向") ||
        text.contains("意向改成") ||
        text.contains("目标岗位改成") ||
        text.contains("目标城市改成")
    }

    private func isJobSearchIntent(_ text: String) -> Bool {
        (text.contains("找") && (text.contains("工作") || text.contains("职位") || text.contains("岗位"))) ||
        text.contains("搜职位") || text.contains("搜工作") || text.contains("推荐职位")
    }

    private func isApplyJobIntent(_ text: String) -> Bool {
        (text.contains("投递") || text.contains("申请")) && text.contains("职位")
    }

    private func isOfferComparisonIntent(_ text: String) -> Bool {
        (text.contains("offer") || text.contains("Offer")) &&
        (text.contains("对比") || text.contains("比较") || text.contains("怎么选"))
    }

    private func handleResumeLastTaskIntent() -> Bool {
        if let latestResume = memoryManager.recentResumes?.data.resumes.first {
            appendAssistantCardMessage(
                content: "我先把你上次做到的简历任务接上。现在最值得继续的是把这份简历再往目标岗位收一轮。",
                cards: [
                    AIAgentCard(
                        cardType: .resumeResult,
                        title: resumableTaskTitle,
                        subtitle: latestResume.fileName,
                        body: resumableTaskHint,
                        status: "可继续推进",
                        buttons: [
                            AIAgentCardButton(
                                title: "继续优化这份简历",
                                action: AIAgentAction(
                                    actionType: .optimizeResume,
                                    cardType: .resumeResult,
                                    payload: ["resume_id": latestResume.resumeId.uuidString, "resume_name": latestResume.fileName, "source": "resume_last_task"],
                                    confirmRequired: true,
                                    successCallback: "已进入简历优化",
                                    errorCallback: "进入简历优化失败"
                                )
                            ),
                            AIAgentCardButton(
                                title: "同步职业档案",
                                action: AIAgentAction(
                                    actionType: .parseResumeProfile,
                                    cardType: .resumeResult,
                                    payload: ["resume_id": latestResume.resumeId.uuidString, "resume_name": latestResume.fileName, "source": "resume_last_task"],
                                    confirmRequired: true,
                                    successCallback: "已进入职业档案解析",
                                    errorCallback: "进入职业档案解析失败"
                                )
                            )
                        ]
                    )
                ]
            )
            return true
        }

        if let latestSearch = memoryManager.latestRecentSearch() {
            var payload: [String: String] = ["keyword": latestSearch.filters.keyword ?? latestSearch.query]
            if let city = latestSearch.filters.city, !city.isEmpty { payload["city"] = city }
            if latestSearch.filters.remote == true { payload["remote"] = "1" }
            appendAssistantCardMessage(
                content: "我先把你上次的搜索任务接上，直接从最近一轮结果继续往下推。",
                cards: [
                    AIAgentCard(
                        cardType: .jobResult,
                        title: resumableTaskTitle,
                        subtitle: "上次共拿到 \(latestSearch.resultCount) 个结果",
                        body: resumableTaskHint,
                        status: "可继续筛选",
                        buttons: [
                            AIAgentCardButton(
                                title: "继续搜这类职位",
                                action: AIAgentAction(
                                    actionType: .searchJobs,
                                    cardType: .jobResult,
                                    payload: payload,
                                    confirmRequired: false,
                                    successCallback: "已继续搜索职位",
                                    errorCallback: "搜索职位失败"
                                )
                            ),
                            AIAgentCardButton(
                                title: "看看当前进展",
                                action: AIAgentAction(
                                    actionType: .viewRecommendations,
                                    cardType: .jobResult,
                                    payload: ["source": "resume_last_task_search"],
                                    confirmRequired: false,
                                    successCallback: "已打开当前建议",
                                    errorCallback: "查看当前建议失败"
                                )
                            )
                        ]
                    )
                ]
            )
            return true
        }

        appendAssistantCardMessage(
            content: "我先按你当前阶段给你续上任务。现在最值得做的，就是先把眼前这一步推进掉。",
            cards: [
                AIAgentCard(
                    cardType: .suggestion,
                    title: activeTaskTitle,
                    subtitle: taskStatusSummary,
                    body: resumableTaskHint,
                    status: "现在开始",
                    buttons: [
                        AIAgentCardButton(
                            title: taskQuickActions.first ?? "继续推进",
                            action: AIAgentAction(
                                actionType: .collectPreference,
                                cardType: .suggestion,
                                payload: ["source": "resume_last_task_fallback", "stage": currentJobStage.rawValue],
                                confirmRequired: false,
                                successCallback: "已开始继续当前任务",
                                errorCallback: "继续任务失败"
                            )
                        )
                    ]
                )
            ]
        )
        return true
    }

    private func handleProgressIntent() -> Bool {
        guard let dataManager else {
            appendAssistantMessage("当前还拿不到求职数据，稍后再试一次。")
            return true
        }

        let activeJobs = dataManager.jobs.filter { !$0.isArchived }
        let applications = activeJobs.filter { $0.status != .wishlist }.count
        let interviews = dataManager.interviews.filter { interview in
            activeJobs.contains(where: { $0.id == interview.jobId })
        }
        let offers = activeJobs.filter { $0.status == .offer }.count
        let interviewingJobs = activeJobs.filter { $0.status == .interviewing }.count
        let responseRate = applications > 0 ? Double(interviewingJobs + offers) / Double(applications) : 0
        let interviewRate = applications > 0 ? Double(interviews.count) / Double(applications) : 0

        memoryManager.recordFeatureUsage("track_progress")
        appendAssistantCardMessage(
            content: "这是你当前的求职进度，我先把关键数字摊平给你。",
            cards: [
                AIAgentCard(
                    cardType: .progress,
                    title: "求职进度卡",
                    subtitle: "投递 \(applications) · 面试 \(interviews.count) · Offer \(offers)",
                    body: "响应率：\(Int(responseRate * 100))%\n面试率：\(Int(interviewRate * 100))%\n进行中岗位：\(interviewingJobs)",
                    status: applications == 0 ? "建议先开始投递" : "可继续推进",
                    buttons: [
                        AIAgentCardButton(
                            title: "继续搜职位",
                            action: AIAgentAction(
                                actionType: .searchJobs,
                                cardType: .progress,
                                payload: ["keyword": memoryManager.userProfile?.data.jobIntent?.position ?? memoryManager.latestMentionedPosition() ?? "产品经理"],
                                confirmRequired: false,
                                successCallback: "已开始搜索职位",
                                errorCallback: "搜索职位失败"
                            )
                        ),
                        AIAgentCardButton(
                            title: "继续优化简历",
                            action: AIAgentAction(
                                actionType: .optimizeResume,
                                cardType: .progress,
                                payload: ["source": "progress_card"],
                                confirmRequired: true,
                                successCallback: "已进入简历优化",
                                errorCallback: "进入简历优化失败"
                            )
                        )
                    ]
                )
            ]
        )
        return true
    }

    private func handleFollowUpApplicationsIntent() -> Bool {
        guard let dataManager else {
            appendAssistantMessage("当前还拿不到投递记录，稍后再试一次。")
            return true
        }

        let activeJobs = dataManager.jobs.filter { !$0.isArchived }
        let followUpJobs = activeJobs
            .filter { $0.status == .applied || $0.status == .interviewing }
            .sorted { followUpAnchor(for: $0) < followUpAnchor(for: $1) }

        let defaultKeyword = UserProfileManager.shared.jobIntention?.position
            ?? memoryManager.userProfile?.data.jobIntent?.position
            ?? memoryManager.latestMentionedPosition()
            ?? "产品经理"

        guard !followUpJobs.isEmpty else {
            appendAssistantCardMessage(
                content: "你现在还没有需要跟进的投递记录，先把投递池补起来更划算。",
                cards: [
                    AIAgentCard(
                        cardType: .suggestion,
                        title: "先补投递池",
                        subtitle: "当前没有已投递 / 面试中的岗位",
                        body: "建议先继续搜职位，或者把简历再优化一轮，方便后面提高响应率。",
                        status: "待开始",
                        buttons: [
                            AIAgentCardButton(
                                title: "继续搜职位",
                                action: AIAgentAction(
                                    actionType: .searchJobs,
                                    cardType: .suggestion,
                                    payload: ["keyword": defaultKeyword],
                                    confirmRequired: false,
                                    successCallback: "已开始搜索职位",
                                    errorCallback: "搜索职位失败"
                                )
                            ),
                            AIAgentCardButton(
                                title: "继续优化简历",
                                action: AIAgentAction(
                                    actionType: .optimizeResume,
                                    cardType: .suggestion,
                                    payload: ["source": "follow_up_empty_state"],
                                    confirmRequired: true,
                                    successCallback: "已进入简历优化",
                                    errorCallback: "进入简历优化失败"
                                )
                            )
                        ]
                    )
                ]
            )
            return true
        }

        let prioritizedJobs = Array(followUpJobs.prefix(3))
        let body = prioritizedJobs.enumerated().map { index, job in
            let waitingDays = max(1, daysSince(followUpAnchor(for: job)))
            let updatedText = job.status == .interviewing ? "最近状态 \(waitingDays) 天未更新" : "已等待 \(waitingDays) 天"
            return "\(index + 1). \(job.companyName) / \(job.position) · \(job.status.displayName) · \(updatedText)"
        }.joined(separator: "\n")

        memoryManager.recordFeatureUsage("follow_up_applications")
        appendAssistantCardMessage(
            content: "我先帮你挑出最值得跟进的几条投递，今天先盯这几条就够了。",
            cards: [
                AIAgentCard(
                    cardType: .progress,
                    title: "投递跟进建议",
                    subtitle: "优先跟进 \(prioritizedJobs.count) 个岗位",
                    body: body + "\n建议：优先联系等待时间更久、但还处在已投递 / 面试中的岗位。",
                    status: "可立即执行",
                    buttons: [
                        AIAgentCardButton(
                            title: "继续搜职位",
                            action: AIAgentAction(
                                actionType: .searchJobs,
                                cardType: .progress,
                                payload: ["keyword": defaultKeyword],
                                confirmRequired: false,
                                successCallback: "已开始搜索职位",
                                errorCallback: "搜索职位失败"
                            )
                        ),
                        AIAgentCardButton(
                            title: "继续优化简历",
                            action: AIAgentAction(
                                actionType: .optimizeResume,
                                cardType: .progress,
                                payload: ["source": "follow_up_card"],
                                confirmRequired: true,
                                successCallback: "已进入简历优化",
                                errorCallback: "进入简历优化失败"
                            )
                        )
                    ]
                )
            ]
        )
        return true
    }

    private func handleInterviewPrepIntent() -> Bool {
        guard let dataManager else {
            appendAssistantMessage("当前还拿不到面试数据，稍后再试一次。")
            return true
        }

        let now = Date()
        let upcomingInterviews = dataManager.interviews
            .filter { $0.date >= now && ($0.status == .scheduled || $0.status == .rescheduled) }
            .sorted { $0.date < $1.date }

        guard let interview = upcomingInterviews.first else {
            appendAssistantCardMessage(
                content: "你现在还没有可直接模拟的面试信息，先告诉我面试岗位，或者先练一版自我介绍。",
                cards: [
                    AIAgentCard(
                        cardType: .interviewPrep,
                        title: "开始模拟面试",
                        subtitle: "当前缺少面试信息",
                        body: "你可以直接回复：面试岗位名称 / 公司 / 面试轮次。我拿到这些信息后就能继续模拟。",
                        status: "待补充"
                    )
                ],
                sceneType: .interviewPrep
            )
            return true
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "MM-dd HH:mm"
        let interviewTime = formatter.string(from: interview.date)

        memoryManager.recordFeatureUsage("prepare_interview")
        appendAssistantCardMessage(
            content: "我先帮你锁定最近这场面试，准备重点已经给你列出来了。",
            cards: [
                AIAgentCard(
                    cardType: .interviewPrep,
                    title: "面试准备结果",
                    subtitle: "\(interview.companyName) · \(interview.jobTitle) · \(interviewTime)",
                    body: "建议准备：\n1. 公司背景与业务\n2. 该岗位常见问题\n3. 你的项目故事与亮点\n4. 针对性自我介绍",
                    status: "可开始",
                    buttons: [
                        AIAgentCardButton(
                            title: "开始模拟面试",
                            action: AIAgentAction(
                                actionType: .viewRecommendations,
                                cardType: .interviewPrep,
                                payload: ["stage": "interviewing"],
                                confirmRequired: false,
                                successCallback: "已开始模拟面试",
                                errorCallback: "开始模拟面试失败"
                            )
                        )
                    ]
                )
            ],
            sceneType: .interviewPrep
        )
        return true
    }

    private func handleInterviewModeIntent() -> Bool {
        handleInterviewPrepIntent()
    }

    private func handleResumeMatchIntent() -> Bool {
        let latestResume = dataManager?.resumes.sorted(by: { $0.lastUpdated > $1.lastUpdated }).first
        let position = preferredPositionForEntry ?? memoryManager.latestRecentSearch()?.filters.keyword ?? memoryManager.latestMentionedPosition()

        guard let latestResume else {
            appendAssistantCardMessage(
                content: "要做简历匹配，得先有一份简历。你先上传简历，我再帮你和岗位做匹配分析。",
                cards: [
                    AIAgentCard(
                        cardType: .resumeFile,
                        title: "上传简历",
                        subtitle: "当前缺少简历",
                        body: "上传完成后，我就可以继续做岗位匹配分析。",
                        status: "待上传",
                        buttons: [
                            AIAgentCardButton(
                                title: "上传简历",
                                action: AIAgentAction(
                                    actionType: .optimizeResume,
                                    cardType: .resumeFile,
                                    payload: ["source": "resume_match_missing_resume", "mode": "upload"],
                                    confirmRequired: true,
                                    successCallback: "已进入简历上传",
                                    errorCallback: "进入简历上传失败"
                                )
                            )
                        ]
                    )
                ]
            )
            return true
        }

        guard let position, !position.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            appendAssistantCardMessage(
                content: "我已经拿到你的简历了。接下来再补一个目标岗位或 JD，我就能开始做匹配分析。",
                cards: [
                    AIAgentCard(
                        cardType: .suggestion,
                        title: "开始简历匹配分析",
                        subtitle: "当前缺少目标岗位 / JD",
                        body: "你可以直接回复岗位名称、JD 链接，或者一句‘我想投 iOS 工程师’。",
                        status: "待补充"
                    )
                ]
            )
            return true
        }

        appendAssistantCardMessage(
            content: "我已经拿到简历和目标岗位了，现在可以开始做匹配分析。",
            cards: [
                AIAgentCard(
                    cardType: .resumeResult,
                    title: "开始简历匹配分析",
                    subtitle: "\(latestResume.name) · 目标岗位：\(position)",
                    body: "下一步我会先看简历和岗位要求的贴合度，再告诉你最值得补强的部分。",
                    status: "可执行",
                    buttons: [
                        AIAgentCardButton(
                            title: "继续优化简历",
                            action: AIAgentAction(
                                actionType: .optimizeResume,
                                cardType: .resumeResult,
                                payload: [
                                    "resume_id": latestResume.id.uuidString,
                                    "resume_name": latestResume.name,
                                    "source": "resume_match_ready"
                                ],
                                confirmRequired: true,
                                successCallback: "已进入简历优化",
                                errorCallback: "进入简历优化失败"
                            )
                        )
                    ]
                )
            ]
        )
        return true
    }

    private func handleOfferComparisonIntent() -> Bool {
        guard let offerCard = buildOfferComparisonCard() else {
            appendAssistantCardMessage(
                content: "你现在还没有足够的 Offer 可对比，至少拿到 2 个 Offer 后我再帮你放进同一张卡里。",
                cards: [
                    AIAgentCard(
                        cardType: .offerComparison,
                        title: "Offer 对比卡",
                        subtitle: "至少需要 2 个 Offer",
                        body: "你可以先继续投递、补充面试机会，等 Offer 数量够了我会自动给你对比卡。",
                        status: "待触发"
                    )
                ]
            )
            return true
        }

        memoryManager.recordFeatureUsage("offer_compare")
        appendAssistantCardMessage(
            content: "我先把你手上的 Offer 摆到一张卡里，方便你直接比较。",
            cards: [offerCard]
        )
        return true
    }

    private func handleModifyJobIntent(_ text: String) -> Bool {
        var intention = UserProfileManager.shared.jobIntention ?? JobIntention.empty()
        var didUpdate = false

        if let position = extractJobKeyword(from: text), intention.position != position {
            intention.position = position
            didUpdate = true
        }

        let extractedCity = extractCity(from: text)
        let wantsRemote = text.contains("远程")
        if extractedCity != nil || wantsRemote {
            var workCities: [String] = []
            if let extractedCity {
                workCities.append(extractedCity)
            }
            if wantsRemote {
                workCities.append("远程")
            }
            if workCities != intention.workCities {
                intention.workCities = workCities
                didUpdate = true
            }
        }

        if let salaryRange = extractSalaryRange(from: text), intention.salaryRange != salaryRange {
            intention.salaryRange = salaryRange
            didUpdate = true
        }

        if text.contains("全职"), intention.jobType != .fullTime {
            intention.jobType = .fullTime
            didUpdate = true
        } else if text.contains("兼职"), intention.jobType != .partTime {
            intention.jobType = .partTime
            didUpdate = true
        } else if text.contains("实习"), intention.jobType != .internship {
            intention.jobType = .internship
            didUpdate = true
        } else if text.contains("自由职业"), intention.jobType != .freelance {
            intention.jobType = .freelance
            didUpdate = true
        }

        guard didUpdate else {
            appendAssistantCardMessage(
                content: "可以，我来帮你改求职意向。你先告诉我想改成什么岗位，或补一个城市也行。",
                cards: [
                    AIAgentCard(
                        cardType: .form,
                        title: "修改求职意向",
                        subtitle: "一次补 1~2 个关键信息就够",
                        body: "例如：产品经理，上海 / iOS，深圳，可远程 / 产品经理 25-35K。",
                        status: "待补充"
                    )
                ]
            )
            return true
        }

        intention.updatedAt = Date()
        UserProfileManager.shared.setJobIntention(intention)
        refreshLongTermMemorySnapshot()
        memoryManager.recordFeatureUsage("modify_job_intention")

        let positionText = intention.position.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "岗位待补充"
            : intention.position
        let cityText = intention.workCities.isEmpty ? "城市未设置" : intention.workCities.joined(separator: "、")
        let salaryText = (intention.salaryRange.min > 0 || intention.salaryRange.max > 0)
            ? intention.salaryRange.displayText
            : "面议"

        var buttons: [AIAgentCardButton] = []
        if !intention.position.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            var payload: [String: String] = ["keyword": intention.position]
            if let city = intention.workCities.first(where: { $0 != "远程" }) {
                payload["city"] = city
            }
            if intention.workCities.contains("远程") {
                payload["remote"] = "1"
            }
            buttons.append(
                AIAgentCardButton(
                    title: "按新意向搜职位",
                    action: AIAgentAction(
                        actionType: .searchJobs,
                        cardType: .suggestion,
                        payload: payload,
                        confirmRequired: false,
                        successCallback: "已按新意向开始搜索",
                        errorCallback: "职位搜索失败"
                    )
                )
            )
        }

        buttons.append(
            AIAgentCardButton(
                title: (dataManager?.resumes.isEmpty ?? true) ? "上传并优化简历" : "按新意向优化简历",
                action: AIAgentAction(
                    actionType: .optimizeResume,
                    cardType: .suggestion,
                    payload: ["source": "job_intent_update"],
                    confirmRequired: true,
                    successCallback: "已进入简历优化",
                    errorCallback: "进入简历优化失败"
                )
            )
        )

        appendAssistantCardMessage(
            content: "已帮你更新求职意向，后面的职位推荐和简历优化都会按这个方向走。",
            cards: [
                AIAgentCard(
                    cardType: .suggestion,
                    title: "新的求职意向",
                    subtitle: "\(positionText) · \(cityText)",
                    body: "期望薪资：\(salaryText)\n工作类型：\(intention.jobType.displayName)",
                    status: "已更新",
                    buttons: buttons
                )
            ]
        )
        return true
    }

    private func handleResumeIntent(_ text: String) -> Bool {
        let wantsParse = text.contains("解析职业档案") || text.contains("补全职业档案") || text.contains("解析档案")
        let wantsOptimize = text.contains("优化简历") || text.contains("改简历") || text.contains("润色简历") || text.contains("看我简历问题") || text.contains("修改简历")

        let latestResume = dataManager?.resumes.sorted(by: { $0.lastUpdated > $1.lastUpdated }).first
        let resumeName = latestResume?.name

        let content: String
        if wantsParse {
            content = resumeName == nil
                ? "你现在还没有简历，先上传一份简历，我再帮你解析职业档案。"
                : "我识别到你要解析职业档案。你可以直接用当前简历继续，或者上传替换文件。"
        } else if wantsOptimize {
            content = resumeName == nil
                ? "你现在还没有简历，先上传简历，我才能继续帮你优化。"
                : "我先基于你当前这份简历来拆问题。你可以直接开始简历优化，或者上传新文件替换。"
        } else {
            content = "你可以在这里直接上传简历文件（PDF/TXT），然后我帮你优化简历或解析职业档案。"
        }

        var buttons: [AIAgentCardButton] = [
            AIAgentCardButton(
                title: wantsOptimize ? "上传简历" : "上传并优化简历",
                action: AIAgentAction(
                    actionType: .optimizeResume,
                    cardType: .resumeFile,
                    payload: ["source": "chat_resume_card", "mode": "upload"],
                    confirmRequired: true,
                    successCallback: "已进入简历优化",
                    errorCallback: "进入简历优化失败"
                )
            ),
            AIAgentCardButton(
                title: "上传并解析职业档案",
                action: AIAgentAction(
                    actionType: .parseResumeProfile,
                    cardType: .resumeFile,
                    payload: ["source": "chat_resume_card", "mode": "upload"],
                    confirmRequired: true,
                    successCallback: "已进入职业档案解析",
                    errorCallback: "进入职业档案解析失败"
                )
            )
        ]

        if let latestResume {
            buttons.append(
                AIAgentCardButton(
                    title: wantsOptimize ? "开始简历优化" : "继续优化当前简历（\(latestResume.name)）",
                    action: AIAgentAction(
                        actionType: .optimizeResume,
                        cardType: .resumeFile,
                        payload: [
                            "source": "existing_resume",
                            "resume_id": latestResume.id.uuidString,
                            "resume_name": latestResume.name
                        ],
                        confirmRequired: true,
                        successCallback: "已进入简历优化",
                        errorCallback: "进入简历优化失败"
                    )
                )
            )
        }

        appendAssistantCardMessage(
            content: content,
            cards: [
                AIAgentCard(
                    cardType: .resumeFile,
                    title: latestResume == nil ? "上传简历" : (wantsOptimize ? "开始简历优化" : "简历文件"),
                    subtitle: resumeName.map { "当前文件：\($0)" } ?? "当前未上传简历",
                    body: resumeName == nil
                        ? "先上传一份 PDF/TXT，我就能开始看简历问题、优化简历，或解析职业档案。"
                        : "支持继续优化当前简历，或上传新文件后重新分析。",
                    status: resumeName == nil ? "待上传" : "可执行",
                    buttons: buttons
                )
            ]
        )

        return true
    }

    private func handleDirectionSelectionIntent(_ text: String) -> Bool {
        let baseCity = UserProfileManager.shared.jobIntention?.workCities.first(where: { !$0.isEmpty && $0 != "远程" })
            ?? memoryManager.latestMentionedCity()

        let directions: [(title: String, subtitle: String, body: String, payload: [String: String])] = [
            (
                "产品方向",
                "适合偏沟通、推进、业务理解",
                "如果你更擅长跨团队协作、需求拆解、推动项目落地，这条路更顺。常见起点：产品助理 / 产品经理 / AI 产品。",
                mergePayload(["keyword": "产品经理", "direction_label": "产品方向"], extra: baseCity.map { ["city": $0] } ?? [:])
            ),
            (
                "运营方向",
                "适合偏增长、内容、用户洞察",
                "如果你对用户反馈、内容策略、数据复盘更敏感，可以先从用户运营、增长运营、内容运营切入。",
                mergePayload(["keyword": "运营", "direction_label": "运营方向"], extra: baseCity.map { ["city": $0] } ?? [:])
            ),
            (
                "技术 / AI 方向",
                "适合偏实现、分析、工具能力",
                "如果你更喜欢搭系统、写代码、做自动化或数据分析，可以先看 iOS / 前端 / AI 应用 / 数据分析这类岗位。",
                mergePayload(["keyword": "AI 产品", "direction_label": "技术 / AI 方向", "followup": "technology_ai"], extra: baseCity.map { ["city": $0] } ?? [:])
            )
        ]

        let cards = directions.map { direction in
            AIAgentCard(
                cardType: .suggestion,
                title: direction.title,
                subtitle: direction.subtitle,
                body: direction.body,
                status: "点一下我就展开讲",
                buttons: [
                    AIAgentCardButton(
                        title: "选这个方向",
                        action: AIAgentAction(
                            actionType: .chooseDirection,
                            cardType: .suggestion,
                            payload: direction.payload,
                            confirmRequired: false,
                            successCallback: "已选定方向",
                            errorCallback: "方向选择失败"
                        )
                    )
                ]
            )
        }

        appendAssistantCardMessage(
            content: "我先不给你反问，直接把常见的 3 个方向摊开。你点一个，我就顺着这个方向继续给你建议和岗位入口。",
            cards: cards
        )
        return true
    }

    private func handleJobSearchIntent(_ text: String) async -> Bool {
        let recentSearch = memoryManager.latestRecentSearch()
        let keyword = extractJobKeyword(from: text)
            ?? UserProfileManager.shared.jobIntention?.position.trimmingCharacters(in: .whitespacesAndNewlines)
            ?? memoryManager.latestMentionedPosition()
            ?? recentSearch?.filters.keyword
        let city = extractCity(from: text)
            ?? UserProfileManager.shared.jobIntention?.workCities.first(where: { !$0.isEmpty && $0 != "远程" })
            ?? memoryManager.latestMentionedCity()
            ?? recentSearch?.filters.city
        let acceptsRemote = text.contains("远程") || UserProfileManager.shared.jobIntention?.workCities.contains("远程") == true || recentSearch?.filters.remote == true

        if text.contains("推荐工作") && (keyword == nil || keyword?.isEmpty == true) {
            appendAssistantCardMessage(
                content: "可以，我来推荐工作。先告诉我你想找什么岗位，或者先补一个目标城市。",
                cards: [
                    buildJobSearchPreferenceFormCard(
                        title: "补充求职偏好",
                        subtitle: "先补岗位 / 城市，我再继续推荐",
                        keyword: keyword,
                        city: city,
                        acceptsRemote: acceptsRemote
                    )
                ]
            )
            return true
        }

        guard let resolvedKeyword = keyword, !resolvedKeyword.isEmpty else {
            memoryManager.setInquiryState(
                sessionId: currentSessionId,
                intent: "search_jobs",
                requiredParams: ["position", "city"],
                collectedParams: city.map { ["city": $0] } ?? [:],
                missingParams: ["position"],
                lastInquiry: "你想找什么岗位？"
            )
            appendAssistantCardMessage(
                content: "我可以直接帮你搜职位。先补一个关键信息：你想找什么岗位？",
                cards: [
                    buildJobSearchPreferenceFormCard(
                        title: "先补岗位方向",
                        subtitle: city.map { "当前城市偏好：\($0)" } ?? "当前还没拿到岗位关键词",
                        keyword: keyword,
                        city: city,
                        acceptsRemote: acceptsRemote
                    )
                ]
            )
            return true
        }

        var filter = JobSearchFilter()
        filter.keyword = resolvedKeyword
        filter.city = city
        filter.isRemote = acceptsRemote ? true : nil
        filter.days = 30

        do {
            let response = try await JobListingService.shared.fetchJobs(filter: filter, page: 1, pageSize: 6)
            let items = Array(response.items.prefix(2))
            latestJobCards = items

            guard !items.isEmpty else {
                var collectedParams: [String: String] = ["position": resolvedKeyword]
                if let city {
                    collectedParams["city"] = city
                }
                memoryManager.setInquiryState(
                    sessionId: currentSessionId,
                    intent: "search_jobs",
                    requiredParams: ["position", "city"],
                    collectedParams: collectedParams,
                    missingParams: city == nil ? ["city"] : [],
                    lastInquiry: city == nil ? "在哪个城市？" : nil
                )
                appendAssistantCardMessage(
                    content: "我按“\(resolvedKeyword)”帮你搜了一轮，暂时没找到合适结果。你可以换个岗位关键词，或者告诉我目标城市。",
                    cards: [
                        buildJobSearchPreferenceFormCard(
                            title: "换一组搜索条件",
                            subtitle: "补城市 / 调远程 / 抬薪资底线",
                            keyword: resolvedKeyword,
                            city: city,
                            acceptsRemote: acceptsRemote
                        )
                    ]
                )
                return true
            }

            let cards = items.enumerated().map { index, item in
                jobCard(for: item, index: index)
            }

            let cityText = city ?? (acceptsRemote ? "远程优先" : "不限城市")
            memoryManager.clearInquiryState()
            memoryManager.recordSearch(
                query: [resolvedKeyword, city].compactMap { $0 }.joined(separator: " "),
                filter: filter,
                results: items,
                displayedCount: cards.count,
                sessionId: currentSessionId
            )
            appendAssistantCardMessage(
                content: "我先按“\(resolvedKeyword)”给你筛了 2 个可操作结果。你可以直接点卡片收藏，或者继续说‘收藏第 2 个职位’、‘把第 1 个职位加入首页’。",
                cards: cards,
                sceneType: .general
            )
            appendAssistantMessage("当前筛选：岗位=\(resolvedKeyword)；城市=\(cityText)")
            return true
        } catch {
            appendAssistantMessage("职位搜索失败：\(error.localizedDescription)。你可以稍后再试，或者先换一个更具体的岗位关键词。")
            return true
        }
    }

    private func handleSaveJobIntent(_ text: String, confirmed: Bool = false) async -> Bool {
        guard !latestJobCards.isEmpty else {
            appendAssistantMessage("我这边还没有可引用的职位结果。先说一句“帮我找产品经理职位”之类的，我再继续收藏。")
            return true
        }
        guard let item = resolveReferencedJob(from: text),
              let index = extractOrdinalIndex(from: text) ?? latestJobCards.firstIndex(where: { $0.id == item.id }) else {
            appendAssistantMessage("我当前只保留了最近这轮展示的 \(latestJobCards.count) 个职位结果。你可以说‘收藏第 1 个职位’，或者先重新搜一轮。")
            return true
        }

        if !confirmed {
            appendAssistantCardMessage(
                content: "你是要收藏这个职位吗？我先等你确认再写入收藏。",
                cards: [confirmationCard(for: item, index: index, actionType: .saveJob, title: "确认收藏职位")]
            )
            return true
        }

        let success = await SavedJobsService.shared.saveJob(jobId: item.id)
        updateAgentCard(
            jobId: item.id,
            cardType: .confirm,
            matchingActionType: .saveJob,
            status: success ? "已确认并收藏" : "收藏失败",
            collapse: true
        )
        updateAgentCard(
            jobId: item.id,
            cardType: .jobResult,
            matchingActionType: .saveJob,
            status: success ? "已收藏" : "收藏失败",
            disableMatchingActions: success ? [.saveJob] : []
        )
        appendAssistantMessage(success ? "已帮你收藏：\(item.company) / \(item.title)" : "收藏失败：\(item.company) / \(item.title)。你可以稍后重试。")
        return true
    }

    private func handleViewJobDetailIntent(_ text: String) -> Bool {
        guard !latestJobCards.isEmpty else {
            appendAssistantMessage("我这边还没有职位结果。先搜一轮职位，我再帮你打开详情。")
            return true
        }
        guard let item = resolveReferencedJob(from: text),
              let index = extractOrdinalIndex(from: text) ?? latestJobCards.firstIndex(where: { $0.id == item.id }) else {
            appendAssistantMessage("我当前只保留了最近这轮展示的 \(latestJobCards.count) 个职位结果。你可以先说‘查看第 1 个职位详情’。")
            return true
        }

        appendAssistantCardMessage(
            content: "我帮你定位到这个职位了，点下面按钮就能查看完整 JD 详情。",
            cards: [
                AIAgentCard(
                    cardType: .jobResult,
                    title: "查看职位详情",
                    subtitle: "\(item.company) · \(item.title)",
                    body: "地点：\(item.formattedCity ?? "城市待定")｜薪资：\(item.formattedSalary)",
                    status: item.matchScore.map { "匹配度 \(Int($0))" } ?? "可查看",
                    buttons: [
                        AIAgentCardButton(
                            title: "查看详情",
                            action: AIAgentAction(
                                actionType: .viewJobDetail,
                                cardType: .jobResult,
                                payload: ["job_id": String(item.id), "index": String(index + 1)],
                                confirmRequired: false,
                                successCallback: "已打开职位详情",
                                errorCallback: "打开职位详情失败"
                            )
                        )
                    ]
                )
            ]
        )
        return true
    }

    private func handleUnsaveJobIntent(_ text: String, confirmed: Bool = false) async -> Bool {
        guard !latestJobCards.isEmpty else {
            appendAssistantMessage("我这边还没有可引用的职位结果。先搜一轮职位，我再继续取消收藏。")
            return true
        }
        guard let item = resolveReferencedJob(from: text),
              let index = extractOrdinalIndex(from: text) ?? latestJobCards.firstIndex(where: { $0.id == item.id }) else {
            appendAssistantMessage("我当前只保留了最近这轮展示的 \(latestJobCards.count) 个职位结果。你可以先重新搜一轮，再指定要取消收藏的职位。")
            return true
        }

        if !confirmed {
            appendAssistantCardMessage(
                content: "你是要取消收藏这个职位吗？我先等你确认。",
                cards: [confirmationCard(for: item, index: index, actionType: .unsaveJob, title: "确认取消收藏")]
            )
            return true
        }

        let success = await SavedJobsService.shared.unsaveJob(jobId: item.id)
        updateAgentCard(
            jobId: item.id,
            cardType: .confirm,
            matchingActionType: .unsaveJob,
            status: success ? "已确认并取消收藏" : "取消收藏失败",
            collapse: true
        )
        updateAgentCard(jobId: item.id, cardType: .jobResult, status: success ? "已取消收藏" : "取消收藏失败")
        appendAssistantMessage(success ? "已取消收藏：\(item.company) / \(item.title)" : "取消收藏失败：\(item.company) / \(item.title)。你可以稍后重试。")
        return true
    }

    private func handleAddJobToDashboardIntent(_ text: String, confirmed: Bool = false) async -> Bool {
        guard let dataManager else { return false }
        guard !latestJobCards.isEmpty else {
            appendAssistantMessage("我这边还没有可引用的职位结果。先搜一轮职位，我再帮你加入首页职位管理。")
            return true
        }
        guard let item = resolveReferencedJob(from: text),
              let index = extractOrdinalIndex(from: text) ?? latestJobCards.firstIndex(where: { $0.id == item.id }) else {
            appendAssistantMessage("我当前只保留了最近这轮展示的 \(latestJobCards.count) 个职位结果。你可以先重新搜一轮，再指定要加入首页的职位。")
            return true
        }

        if !confirmed {
            appendAssistantCardMessage(
                content: "这个动作会把职位写入首页职位管理，我先等你确认。",
                cards: [confirmationCard(for: item, index: index, actionType: .addJobToDashboard, title: "确认加入首页职位管理")]
            )
            return true
        }

        if !dataManager.canAddNewJob() {
            updateAgentCard(
                jobId: item.id,
                cardType: .confirm,
                matchingActionType: .addJobToDashboard,
                status: "加入失败：已达上限",
                collapse: true
            )
            appendAssistantMessage("加入首页失败：已达到当前可添加职位上限。")
            return true
        }

        let job = Job(
            companyName: item.company,
            position: item.title,
            status: .wishlist,
            salary: item.formattedSalary,
            location: item.formattedCity,
            description: nil,
            jobUrl: item.url
        )
        dataManager.addJob(job)
        updateAgentCard(
            jobId: item.id,
            cardType: .confirm,
            matchingActionType: .addJobToDashboard,
            status: "已确认并加入首页",
            collapse: true
        )
        updateAgentCard(
            jobId: item.id,
            cardType: .jobResult,
            matchingActionType: .addJobToDashboard,
            status: "已加入首页",
            disableMatchingActions: [.addJobToDashboard]
        )
        appendAssistantMessage("已加入首页求职管理：\(item.company) / \(item.title)")
        return true
    }

    private func handleApplyJobIntent(_ text: String, confirmed: Bool = false) async -> Bool {
        guard !latestJobCards.isEmpty else {
            appendAssistantMessage("我这边还没有可引用的职位结果。先搜一轮职位，我再帮你直接投递。")
            return true
        }
        guard let item = resolveReferencedJob(from: text),
              let index = extractOrdinalIndex(from: text) ?? latestJobCards.firstIndex(where: { $0.id == item.id }) else {
            appendAssistantMessage("我当前只保留了最近这轮展示的 \(latestJobCards.count) 个职位结果。你可以先重新搜一轮，再指定要投递的职位。")
            return true
        }

        if !confirmed {
            appendAssistantCardMessage(
                content: "这个动作会直接跳转到投递链接，我先给你一张确认卡。",
                cards: [confirmationCard(for: item, index: index, actionType: .applyJob, title: "确认立即投递")]
            )
            return true
        }

        do {
            let redirectURLString = try await JobListingService.shared.trackApplyClick(jobId: item.id)
            guard let redirectURL = URL(string: redirectURLString) else {
                throw URLError(.badURL)
            }

            updateAgentCard(
                jobId: item.id,
                cardType: .confirm,
                matchingActionType: .applyJob,
                status: "已确认，准备跳转投递",
                collapse: true
            )
            updateAgentCard(
                jobId: item.id,
                cardType: .jobResult,
                matchingActionType: .applyJob,
                status: "已跳转投递",
                disableMatchingActions: [.applyJob]
            )
            pendingApplyURL = redirectURL
            appendAssistantMessage("已为你打开投递链接：\(item.company) / \(item.title)。投完后记得回到 JobPal 更新状态。")
            return true
        } catch {
            updateAgentCard(
                jobId: item.id,
                cardType: .confirm,
                matchingActionType: .applyJob,
                status: "投递跳转失败",
                collapse: true
            )
            updateAgentCard(
                jobId: item.id,
                cardType: .jobResult,
                matchingActionType: .applyJob,
                status: "投递跳转失败"
            )
            appendAssistantMessage("打开投递链接失败：\(item.company) / \(item.title)。你可以稍后重试。")
            return true
        }
    }

    func beginViewingJobDetail(with action: AIAgentAction) -> Int? {
        guard let jobIdString = action.payload["job_id"], let jobId = Int(jobIdString) else {
            appendAssistantMessage(action.errorCallback ?? "打开职位详情失败")
            return nil
        }

        let openedStatus = action.successCallback ?? "已打开职位详情"
        updateAgentCard(
            jobId: jobId,
            cardType: .jobResult,
            matchingActionType: .viewJobDetail,
            status: openedStatus
        )

        let ordinalText = action.payload["index"].map { "第\($0)个职位" } ?? "这个职位"
        appendAssistantMessage("\(ordinalText)详情已打开。你看完后还可以继续收藏或加入首页。")
        return jobId
    }

    func finishViewingJobDetail(jobId: Int) {
        updateAgentCard(
            jobId: jobId,
            cardType: .jobResult,
            matchingActionType: .viewJobDetail,
            status: "已查看详情，可继续操作"
        )
    }

    func clearPendingApplyURL() {
        pendingApplyURL = nil
    }

    func handleAgentCardAction(_ action: AIAgentAction) {
        Task {
            switch action.actionType {
            case .saveJob:
                let confirmed = action.payload["confirmed"] == "1"
                _ = await handleSaveJobIntent("收藏第\(action.payload["index"] ?? "1")个职位", confirmed: confirmed)
            case .unsaveJob:
                let confirmed = action.payload["confirmed"] == "1"
                _ = await handleUnsaveJobIntent("取消收藏第\(action.payload["index"] ?? "1")个职位", confirmed: confirmed)
            case .applyJob:
                let confirmed = action.payload["confirmed"] == "1"
                _ = await handleApplyJobIntent("投递第\(action.payload["index"] ?? "1")个职位", confirmed: confirmed)
            case .addJobToDashboard:
                let confirmed = action.payload["confirmed"] == "1"
                _ = await handleAddJobToDashboardIntent("把第\(action.payload["index"] ?? "1")个职位加入首页", confirmed: confirmed)
            case .searchJobs:
                if let keyword = action.payload["keyword"] {
                    var query = "帮我找\(keyword)职位"
                    if let city = action.payload["city"], !city.isEmpty {
                        query += "，\(city)"
                    }
                    if action.payload["remote"] == "1" {
                        query += "，远程"
                    }
                    _ = await handleJobSearchIntent(query)
                }
            case .viewJobDetail:
                _ = beginViewingJobDetail(with: action)
            case .approveMemory:
                if let memoryId = action.payload["memory_id"] {
                    await approveMemory(memoryId: memoryId)
                }
            case .archiveMemory:
                if let memoryId = action.payload["memory_id"] {
                    await archiveMemory(memoryId: memoryId)
                }
            case .submitForm:
                if action.payload["form_kind"] == "job_search_preferences" {
                    var query = "帮我找"
                    let keyword = action.payload["position"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    query += keyword.isEmpty ? "职位" : "\(keyword)职位"

                    let selectedCities = (action.payload["cities"] ?? "")
                        .split(separator: ",")
                        .map { String($0) }
                        .filter { !$0.isEmpty }
                    let remotePreference = action.payload["delivery_mode"] == "remote_first"
                    let cityCandidates = selectedCities.filter { $0 != "远程" }
                    if let primaryCity = cityCandidates.first {
                        query += "，\(primaryCity)"
                    }
                    if remotePreference || selectedCities.contains("远程") {
                        query += "，远程"
                    }
                    if let salaryFloor = action.payload["salary_floor"], !salaryFloor.isEmpty {
                        query += "，\(salaryFloor)K+"
                    }
                    _ = await handleJobSearchIntent(query)
                }
            case .compareOffers:
                appendAssistantMessage(action.payload["suggestion"] ?? "建议优先比较薪资、地点和成长性，再决定最终去向。")
            case .viewRecommendations:
                let stagePayload = action.payload["stage"] ?? ""
                if stagePayload == "interviewing" || stagePayload == AIJobSearchStage.interviewPreparing.rawValue {
                    _ = handleInterviewPrepIntent()
                } else if stagePayload == "applied" || stagePayload == AIJobSearchStage.activeApplying.rawValue {
                    _ = handleFollowUpApplicationsIntent()
                } else {
                    appendStageSuggestionIfNeeded()
                }
            case .optimizeResume:
                if let latestResume = dataManager?.resumes.sorted(by: { $0.lastUpdated > $1.lastUpdated }).first {
                    memoryManager.recordResumeUsage(latestResume, usageType: "优化")
                }
                memoryManager.recordFeatureUsage("optimize_resume")
                appendAssistantMessage("准备进入简历优化流程…")
            case .parseResumeProfile:
                if let latestResume = dataManager?.resumes.sorted(by: { $0.lastUpdated > $1.lastUpdated }).first {
                    memoryManager.recordResumeUsage(latestResume, usageType: "解析")
                }
                memoryManager.recordFeatureUsage("parse_resume_profile")
                appendAssistantMessage("准备进入职业档案解析流程…")
            case .chooseDirection:
                let directionLabel = action.payload["direction_label"] ?? "这个方向"
                let keyword = action.payload["keyword"] ?? directionLabel
                let city = action.payload["city"]
                let remote = action.payload["remote"] == "1"
                let detail: String
                switch directionLabel {
                case "产品方向":
                    detail = "如果你先走产品方向，建议优先盯 3 件事：\n1. 先把目标岗位收窄到产品助理 / 产品经理 / AI 产品其一\n2. 简历里补清楚你做过的项目、指标、推进结果\n3. 先投和你背景最接近的行业，不要一上来铺太散。"
                case "运营方向":
                    detail = "如果你先走运营方向，建议重点补 3 类证据：\n1. 用户增长或内容运营案例\n2. 复盘数据和指标变化\n3. 你怎么发现问题、怎么优化、结果怎样。"
                default:
                    detail = "如果你先走技术 / AI 方向，建议先确认你要打哪一类：开发、AI 应用、自动化、数据分析。然后简历里重点放项目、工具栈、落地结果，不要只写会什么。"
                }

                var payload: [String: String] = ["keyword": keyword]
                if let city, !city.isEmpty { payload["city"] = city }
                if remote { payload["remote"] = "1" }

                appendAssistantCardMessage(
                    content: "你点的是“\(directionLabel)”。我先把这个方向的判断标准和起步方式给你展开。",
                    cards: [
                        AIAgentCard(
                            cardType: .suggestion,
                            title: directionLabel,
                            subtitle: city.map { "优先城市：\($0)" } ?? "先从匹配度最高的岗位开始",
                            body: detail,
                            status: "已展开",
                            buttons: [
                                AIAgentCardButton(
                                    title: "按这个方向搜职位",
                                    action: AIAgentAction(
                                        actionType: .searchJobs,
                                        cardType: .suggestion,
                                        payload: payload,
                                        confirmRequired: false,
                                        successCallback: "已按该方向开始搜索",
                                        errorCallback: "搜索职位失败"
                                    )
                                ),
                                AIAgentCardButton(
                                    title: "按这个方向改简历",
                                    action: AIAgentAction(
                                        actionType: .optimizeResume,
                                        cardType: .suggestion,
                                        payload: ["source": "direction_selection", "direction_label": directionLabel, "keyword": keyword],
                                        confirmRequired: true,
                                        successCallback: "已进入简历优化",
                                        errorCallback: "进入简历优化失败"
                                    )
                                )
                            ]
                        )
                    ]
                )
            case .collectPreference:
                if let jobIdString = action.payload["job_id"],
                   let jobId = Int(jobIdString),
                   let targetRawValue = action.payload["target_action"],
                   let targetAction = AIAgentActionType(rawValue: targetRawValue) {
                    updateAgentCard(
                        jobId: jobId,
                        cardType: .confirm,
                        matchingActionType: targetAction,
                        status: "已取消",
                        collapse: true
                    )
                }
                appendAssistantMessage(action.payload["message"] ?? "已取消操作")
            }
        }
    }

    func handleResumeBuilderCompletion(savedResume: Resume) {
        memoryManager.recordResumeUsage(savedResume, usageType: "保存优化结果")
        memoryManager.recordFeatureUsage("save_resume_from_ai_chat")
        updateLatestCard(
            matchingActionType: .optimizeResume,
            status: "已生成并保存",
            disableMatchingActions: [.optimizeResume]
        )
        appendAssistantCardMessage(
            content: "这份优化后的简历已经保存好了，你可以继续沿着它往下改。",
            cards: [
                AIAgentCard(
                    cardType: .resumeResult,
                    title: "简历优化结果已保存",
                    subtitle: "\(savedResume.name) · \(savedResume.fileType.uppercased()) · \(savedResume.fileSize)",
                    body: "已写入简历库，可继续优化这份简历，或顺手把它解析到职业档案。",
                    status: "已保存",
                    buttons: [
                        AIAgentCardButton(
                            title: "继续优化这份简历",
                            action: AIAgentAction(
                                actionType: .optimizeResume,
                                cardType: .resumeResult,
                                payload: [
                                    "resume_id": savedResume.id.uuidString,
                                    "resume_name": savedResume.name,
                                    "source": "saved_resume_card"
                                ],
                                confirmRequired: true,
                                successCallback: "已进入简历优化",
                                errorCallback: "进入简历优化失败"
                            )
                        ),
                        AIAgentCardButton(
                            title: "解析到职业档案",
                            action: AIAgentAction(
                                actionType: .parseResumeProfile,
                                cardType: .resumeResult,
                                payload: [
                                    "resume_id": savedResume.id.uuidString,
                                    "resume_name": savedResume.name,
                                    "source": "saved_resume_card"
                                ],
                                confirmRequired: true,
                                successCallback: "已进入职业档案解析",
                                errorCallback: "进入职业档案解析失败"
                            )
                        )
                    ]
                )
            ]
        )
        saveMessages()
    }

    func handleResumeProfileParseCompletion(sourceResume: Resume?) {
        if let sourceResume {
            memoryManager.recordResumeUsage(sourceResume, usageType: "解析并同步职业档案")
        }
        memoryManager.recordFeatureUsage("parse_resume_profile_complete")
        updateLatestCard(
            matchingActionType: .parseResumeProfile,
            status: "已解析并同步",
            disableMatchingActions: [.parseResumeProfile]
        )

        let position = UserProfileManager.shared.jobIntention?.position.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            ? UserProfileManager.shared.jobIntention?.position
            : memoryManager.userProfile?.data.jobIntent?.position ?? memoryManager.latestMentionedPosition()
        let city = UserProfileManager.shared.jobIntention?.workCities.first(where: { !$0.isEmpty && $0 != "远程" })
            ?? memoryManager.latestMentionedCity()
        let allowsRemote = UserProfileManager.shared.jobIntention?.workCities.contains("远程") == true

        var buttons: [AIAgentCardButton] = []
        if let sourceResume {
            buttons.append(
                AIAgentCardButton(
                    title: "继续优化这份简历",
                    action: AIAgentAction(
                        actionType: .optimizeResume,
                        cardType: .suggestion,
                        payload: [
                            "resume_id": sourceResume.id.uuidString,
                            "resume_name": sourceResume.name,
                            "source": "parsed_resume_profile"
                        ],
                        confirmRequired: true,
                        successCallback: "已进入简历优化",
                        errorCallback: "进入简历优化失败"
                    )
                )
            )
        }

        if let position, !position.isEmpty {
            var payload: [String: String] = ["keyword": position]
            if let city, !city.isEmpty {
                payload["city"] = city
            }
            if allowsRemote {
                payload["remote"] = "1"
            }
            buttons.append(
                AIAgentCardButton(
                    title: "按最新方向搜职位",
                    action: AIAgentAction(
                        actionType: .searchJobs,
                        cardType: .suggestion,
                        payload: payload,
                        confirmRequired: false,
                        successCallback: "已按最新方向开始搜索",
                        errorCallback: "职位搜索失败"
                    )
                )
            )
        }

        appendAssistantCardMessage(
            content: "职业档案已经根据简历同步好了，后面的推荐和生成会直接用上这份信息。",
            cards: [
                AIAgentCard(
                    cardType: .suggestion,
                    title: "职业档案已更新",
                    subtitle: sourceResume?.name ?? "已同步当前简历内容",
                    body: "现在可以继续优化简历，或者直接按最新方向继续搜职位。",
                    status: "已同步",
                    buttons: buttons
                )
            ]
        )
        saveMessages()
    }

    private func jobCard(for item: JobListingItem, index: Int) -> AIAgentCard {
        AIAgentCard(
            cardType: .jobResult,
            title: "第\(index + 1)个职位：\(item.title)",
            subtitle: "\(item.company) · \(item.formattedCity ?? "城市待定") · \(item.formattedSalary)",
            body: item.matchReasons?.joined(separator: "、") ?? "来源：\(item.sourceDisplayName)",
            status: item.matchScore.map { "匹配度 \(Int($0))" } ?? "可操作",
            buttons: [
                AIAgentCardButton(
                    title: "查看职位详情",
                    action: AIAgentAction(
                        actionType: .viewJobDetail,
                        cardType: .jobResult,
                        payload: ["job_id": String(item.id), "index": String(index + 1)],
                        confirmRequired: false,
                        successCallback: "已打开职位详情",
                        errorCallback: "打开职位详情失败"
                    )
                ),
                AIAgentCardButton(
                    title: "立即投递",
                    action: AIAgentAction(
                        actionType: .applyJob,
                        cardType: .jobResult,
                        payload: ["job_id": String(item.id), "index": String(index + 1)],
                        confirmRequired: true,
                        successCallback: "已打开投递链接",
                        errorCallback: "打开投递链接失败"
                    )
                ),
                AIAgentCardButton(
                    title: "收藏职位",
                    action: AIAgentAction(
                        actionType: .saveJob,
                        cardType: .jobResult,
                        payload: ["job_id": String(item.id), "index": String(index + 1)],
                        confirmRequired: true,
                        successCallback: "已收藏职位",
                        errorCallback: "收藏失败"
                    )
                ),
                AIAgentCardButton(
                    title: "加入首页职位管理",
                    action: AIAgentAction(
                        actionType: .addJobToDashboard,
                        cardType: .jobResult,
                        payload: ["job_id": String(item.id), "index": String(index + 1)],
                        confirmRequired: true,
                        successCallback: "已加入首页",
                        errorCallback: "加入首页失败"
                    )
                )
            ]
        )
    }

    private func confirmationCard(for item: JobListingItem, index: Int, actionType: AIAgentActionType, title: String) -> AIAgentCard {
        AIAgentCard(
            cardType: .confirm,
            title: title,
            subtitle: "\(item.company) · \(item.title)",
            body: "确认后会执行写入动作。",
            status: "待确认",
            buttons: [
                AIAgentCardButton(
                    title: "确认",
                    action: AIAgentAction(
                        actionType: actionType,
                        cardType: .confirm,
                        payload: ["job_id": String(item.id), "index": String(index + 1), "confirmed": "1"],
                        confirmRequired: false
                    )
                ),
                AIAgentCardButton(
                    title: "取消",
                    action: AIAgentAction(
                        actionType: .collectPreference,
                        cardType: .confirm,
                        payload: [
                            "message": "已取消这次操作",
                            "job_id": String(item.id),
                            "index": String(index + 1),
                            "target_action": actionType.rawValue
                        ],
                        confirmRequired: false
                    )
                )
            ]
        )
    }

    func buildJobSearchPreferenceFormCard(
        title: String,
        subtitle: String,
        keyword: String?,
        city: String?,
        acceptsRemote: Bool,
        salaryFloor: Double = 25
    ) -> AIAgentCard {
        let defaultCities = [city, "上海", "北京", "深圳", "杭州", acceptsRemote ? "远程" : nil]
            .compactMap { $0 }
            .uniqued()
            .prefix(5)
            .map { AIAgentFormOption(label: $0, value: $0) }

        let fields = [
            AIAgentFormField(
                fieldId: "position",
                fieldType: .text,
                label: "目标岗位",
                placeholder: "例如：产品经理 / iOS 工程师",
                required: true,
                textValue: keyword
            ),
            AIAgentFormField(
                fieldId: "delivery_mode",
                fieldType: .radio,
                label: "搜索方式",
                options: [
                    AIAgentFormOption(label: "城市优先", value: "city_first"),
                    AIAgentFormOption(label: "远程优先", value: "remote_first"),
                ],
                selectedValue: acceptsRemote ? "remote_first" : "city_first"
            ),
            AIAgentFormField(
                fieldId: "cities",
                fieldType: .multiSelect,
                label: "目标城市",
                options: defaultCities,
                selectedValues: city.map { [$0] } ?? (acceptsRemote ? ["远程"] : [])
            ),
            AIAgentFormField(
                fieldId: "salary_floor",
                fieldType: .slider,
                label: "最低月薪（K）",
                sliderValue: salaryFloor,
                minValue: 10,
                maxValue: 60,
                step: 5
            ),
        ]

        return AIAgentCard(
            cardType: .form,
            title: title,
            subtitle: subtitle,
            body: "用一张卡补完搜索条件：岗位、城市、远程偏好和薪资底线。",
            status: "待填写",
            buttons: [
                AIAgentCardButton(
                    title: "按这组条件开始搜索",
                    action: AIAgentAction(
                        actionType: .submitForm,
                        cardType: .form,
                        payload: ["form_kind": "job_search_preferences"],
                        confirmRequired: false,
                        successCallback: "已补齐搜索条件",
                        errorCallback: "补齐搜索条件失败"
                    )
                )
            ],
            formFields: fields
        )
    }

    func buildOfferComparisonCard() -> AIAgentCard? {
        guard let dataManager else { return nil }
        let offerJobs = dataManager.jobs
            .filter { !$0.isArchived && $0.status == .offer }
            .sorted { ($0.salary.numericUpperBound ?? 0) > ($1.salary.numericUpperBound ?? 0) }

        guard offerJobs.count >= 2 else { return nil }

        let topJobs = Array(offerJobs.prefix(3))
        let preferredCities = Set(UserProfileManager.shared.jobIntention?.workCities ?? [])
        let comparisonLines = topJobs.enumerated().map { index, job in
            let city = job.location?.isEmpty == false ? (job.location ?? "地点待定") : "地点待定"
            let cityTag = preferredCities.contains(city) ? " · 城市匹配" : ""
            return "\(index + 1). \(job.companyName) / \(job.position) · \(job.salary) · \(city)\(cityTag)"
        }

        let bestSalaryJob = topJobs.max { ($0.salary.numericUpperBound ?? 0) < ($1.salary.numericUpperBound ?? 0) }
        let remoteFriendlyJob = topJobs.first { ($0.location ?? "").contains("远程") }
        let suggestion = comparisonSuggestion(
            bestSalaryJob: bestSalaryJob,
            remoteFriendlyJob: remoteFriendlyJob
        )

        return AIAgentCard(
            cardType: .offerComparison,
            title: "Offer 对比结果",
            subtitle: "当前可对比 \(topJobs.count) 个 Offer",
            body: comparisonLines.joined(separator: "\n") + "\n建议：\(suggestion)",
            status: "可直接决策",
            buttons: [
                AIAgentCardButton(
                    title: "给我一句取舍建议",
                    action: AIAgentAction(
                        actionType: .compareOffers,
                        cardType: .offerComparison,
                        payload: ["suggestion": suggestion],
                        confirmRequired: false,
                        successCallback: "已输出取舍建议",
                        errorCallback: "Offer 对比失败"
                    )
                )
            ]
        )
    }

    private func comparisonSuggestion(bestSalaryJob: Job?, remoteFriendlyJob: Job?) -> String {
        if let remoteFriendlyJob, let bestSalaryJob, remoteFriendlyJob.id != bestSalaryJob.id {
            return "如果你优先看总包，先考虑 \(bestSalaryJob.companyName)；如果你更看重灵活性，\(remoteFriendlyJob.companyName) 更稳。"
        }
        if let bestSalaryJob {
            return "\(bestSalaryJob.companyName) 当前薪资更强，适合作为优先谈判选项。"
        }
        return "先按薪资、地点和成长性三项排序，再做最终决定。"
    }

    private func quickSearchButtons(city: String?, acceptsRemote: Bool) -> [AIAgentCardButton] {
        let roles = ["产品经理", "iOS 工程师", "运营", "设计师"]
        return roles.map { role in
            var payload: [String: String] = ["keyword": role]
            if let city, !city.isEmpty {
                payload["city"] = city
            }
            if acceptsRemote {
                payload["remote"] = "1"
            }
            return AIAgentCardButton(
                title: role,
                action: AIAgentAction(
                    actionType: .searchJobs,
                    cardType: .form,
                    payload: payload,
                    confirmRequired: false,
                    successCallback: "已发起职位搜索",
                    errorCallback: "职位搜索失败"
                )
            )
        }
    }

    private var preferredPositionForEntry: String? {
        if let value = memoryManager.userProfile?.data.jobIntent?.position, !value.isEmpty {
            return value
        }
        if let value = memoryManager.latestMentionedPosition(), !value.isEmpty {
            return value
        }
        return nil
    }

    private func quickCityButtons(keyword: String) -> [AIAgentCardButton] {
        let cities = ["上海", "北京", "深圳", "杭州", "远程"]
        return cities.map { city in
            var payload: [String: String] = ["keyword": keyword]
            if city == "远程" {
                payload["remote"] = "1"
            } else {
                payload["city"] = city
            }
            return AIAgentCardButton(
                title: city,
                action: AIAgentAction(
                    actionType: .searchJobs,
                    cardType: .form,
                    payload: payload,
                    confirmRequired: false,
                    successCallback: "已补充搜索条件",
                    errorCallback: "补充搜索条件失败"
                )
            )
        }
    }

    private func appendAssistantCardMessage(content: String, cards: [AIAgentCard], sceneType: ChatSceneType? = nil) {
        let personaCards = cards.map(personaStyledCard(_:))

        if shouldUseLightStreaming(for: content, hasCards: true) {
            streamLocalAssistantResponse(
                content: content,
                sceneType: sceneType,
                actionCards: personaCards,
                cardDelayNanoseconds: 180_000_000
            )
            return
        }

        let message = ChatMessage(
            role: .assistant,
            content: content,
            status: .sent,
            sceneType: sceneType,
            actionCards: personaCards,
            followUpSuggestions: followUpSuggestions(for: ChatMessage(role: .assistant, content: content, status: .sent, sceneType: sceneType, actionCards: personaCards))
        )
        messages.append(message)
    }

    private func personaStyledCard(_ card: AIAgentCard) -> AIAgentCard {
        var styled = card

        if styled.cardType == .suggestion {
            let reason = selectedPersona.recommendationReason(for: currentJobStage, keyword: preferredPositionForEntry)
            if let body = styled.body, !body.contains("推荐理由：") {
                styled.body = "\(body)\n推荐理由：\(reason)"
            } else if styled.body == nil {
                styled.body = "推荐理由：\(reason)"
            }
        }

        styled.buttons = styled.buttons.map { button in
            var copy = button
            if let replacement = personaActionTitle(for: copy.action.actionType) {
                let originalTitle = copy.title
                let shouldKeepExplicitCTA = [
                    "上传简历",
                    "开始简历优化",
                    "继续优化当前简历",
                    "继续优化这份简历",
                    "上传并解析职业档案",
                    "解析到职业档案",
                    "开始简历匹配分析",
                    "开始模拟面试",
                    "查看职位详情",
                    "立即投递",
                    "收藏职位",
                    "加入首页职位管理",
                    "按这组条件开始搜索",
                    "按最新方向搜职位"
                ].contains(where: { originalTitle.contains($0) })

                if !shouldKeepExplicitCTA {
                    copy.title = replacement
                }
            }
            return copy
        }

        return styled
    }

    private func personaActionTitle(for actionType: AIAgentActionType) -> String? {
        switch actionType {
        case .searchJobs:
            return selectedPersona.actionTitle(for: .search)
        case .optimizeResume, .parseResumeProfile:
            return selectedPersona.actionTitle(for: .resume)
        case .compareOffers:
            return selectedPersona.actionTitle(for: .offer)
        case .viewRecommendations:
            return selectedPersona.actionTitle(for: .followUp)
        default:
            return nil
        }
    }

    private func appendStageSuggestionIfNeeded() {
        guard let profile = memoryManager.userProfile else { return }

        let stage = AIJobSearchStage.fromStoredStage(profile.data.userStage)
        let position = profile.data.jobIntent?.position ?? memoryManager.latestMentionedPosition() ?? "产品经理"
        let city = profile.data.jobIntent?.city ?? memoryManager.latestMentionedCity()
        let stageSuggestion = selectedPersona.stageSuggestion(for: stage)
        let reason = selectedPersona.recommendationReason(for: stage, keyword: position)
        let packageText = dailyRecommendationPackage.joined(separator: "\n")

        var buttons: [AIAgentCardButton] = [
            AIAgentCardButton(
                title: selectedPersona.actionTitle(for: .search),
                action: AIAgentAction(
                    actionType: .searchJobs,
                    cardType: .suggestion,
                    payload: mergePayload(["keyword": position], extra: city.map { ["city": $0] } ?? [:]),
                    confirmRequired: false,
                    successCallback: "已开始搜索职位",
                    errorCallback: "搜索职位失败"
                )
            ),
            AIAgentCardButton(
                title: selectedPersona.actionTitle(for: .resume),
                action: AIAgentAction(
                    actionType: .optimizeResume,
                    cardType: .suggestion,
                    payload: ["source": "stage_suggestion"],
                    confirmRequired: true,
                    successCallback: "已进入简历优化",
                    errorCallback: "进入简历优化失败"
                )
            ),
            AIAgentCardButton(
                title: selectedPersona.actionTitle(for: .followUp),
                action: AIAgentAction(
                    actionType: .viewRecommendations,
                    cardType: .suggestion,
                    payload: ["stage": stage.rawValue],
                    confirmRequired: false,
                    successCallback: "已刷新主动建议",
                    errorCallback: "刷新主动建议失败"
                )
            )
        ]

        if stage == .interviewPreparing {
            buttons.insert(
                AIAgentCardButton(
                    title: selectedPersona.actionTitle(for: .interview),
                    action: AIAgentAction(
                        actionType: .viewRecommendations,
                        cardType: .interviewPrep,
                        payload: ["stage": "interviewing"],
                        confirmRequired: false,
                        successCallback: "已生成面试建议",
                        errorCallback: "生成面试建议失败"
                    )
                ),
                at: 0
            )
        }

        var cards: [AIAgentCard] = [
            AIAgentCard(
                cardType: .suggestion,
                title: "当前阶段建议",
                subtitle: "\(stage.displayName) · 目标岗位：\(position)",
                body: "\(stageSuggestion)\n推荐理由：\(reason)",
                status: "建议执行",
                buttons: buttons
            ),
            AIAgentCard(
                cardType: .suggestion,
                title: "今日推荐结果",
                subtitle: "3 岗位 + 2 跟进 + 1 关键动作",
                body: packageText,
                status: "动态更新"
            )
        ]

        if stage == .decisionComparing {
            if let offerCard = buildOfferComparisonCard() {
                cards.append(offerCard)
            } else {
                cards.append(
                    AIAgentCard(
                        cardType: .offerComparison,
                        title: "Offer 对比结果",
                        subtitle: "当前 Offer 数：\(profile.data.stats.totalOffers)",
                        body: "至少需要 2 个 Offer 才能自动对比，我先继续帮你维护机会池。",
                        status: "待触发"
                    )
                )
            }
        }

        appendAssistantCardMessage(
            content: selectedPersona.stageOpening(for: stage),
            cards: cards
        )
    }

    private func appendAssistantMessage(_ content: String) {
        if shouldUseLightStreaming(for: content, hasCards: false) {
            streamLocalAssistantResponse(content: content)
            return
        }

        let message = ChatMessage(
            role: .assistant,
            content: content,
            status: .sent,
            followUpSuggestions: followUpSuggestions(for: ChatMessage(role: .assistant, content: content, status: .sent))
        )
        messages.append(message)
    }

    private func shouldUseLightStreaming(for content: String, hasCards: Bool) -> Bool {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        if trimmed.count <= 14 && !hasCards {
            return false
        }

        let shortFeedbackPrefixes = ["已", "正在", "打开", "收藏", "取消", "加入", "准备进入", "当前还拿不到", "失败"]
        if !hasCards && shortFeedbackPrefixes.contains(where: { trimmed.hasPrefix($0) }) && trimmed.count <= 26 {
            return false
        }

        return true
    }

    private func streamLocalAssistantResponse(
        content: String,
        sceneType: ChatSceneType? = nil,
        actionCards: [AIAgentCard]? = nil,
        cardDelayNanoseconds: UInt64 = 180_000_000
    ) {
        let message = ChatMessage(
            role: .assistant,
            content: "",
            status: .streaming,
            sceneType: sceneType
        )
        messages.append(message)
        let messageId = message.id
        let finalContent = content.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalFollowUps = followUpSuggestions(for: ChatMessage(role: .assistant, content: finalContent, status: .sent, sceneType: sceneType, actionCards: actionCards))

        typingTask?.cancel()
        typingTask = Task { @MainActor [weak self] in
            guard let self = self else { return }

            let chunks = self.lightStreamingChunks(from: finalContent)
            var currentContent = ""

            for (index, chunk) in chunks.enumerated() {
                if Task.isCancelled { return }

                currentContent += chunk
                if self.messages.firstIndex(where: { $0.id == messageId }) != nil {
                    let visibleContent = currentContent
                    self.updateMessage(id: messageId) { message in
                        message.content = visibleContent
                    }
                }

                if index < chunks.count - 1 {
                    let delay = self.lightStreamingDelay(after: chunk)
                    try? await Task.sleep(nanoseconds: delay)
                }
            }

            if self.messages.firstIndex(where: { $0.id == messageId }) != nil {
                self.updateMessage(id: messageId) { message in
                    message.content = finalContent
                    message.status = .sent
                    message.followUpSuggestions = finalFollowUps
                }
            }

            self.saveMessages()

            guard let actionCards, !actionCards.isEmpty else { return }

            try? await Task.sleep(nanoseconds: cardDelayNanoseconds)
            if Task.isCancelled { return }

            if self.messages.firstIndex(where: { $0.id == messageId }) != nil {
                self.updateMessage(id: messageId) { message in
                    message.actionCards = actionCards
                    message.followUpSuggestions = finalFollowUps
                }
            }

            self.saveMessages()
        }
    }

    private func lightStreamingChunks(from content: String) -> [String] {
        guard !content.isEmpty else { return [] }

        let punctuationSet = CharacterSet(charactersIn: "，。！？；：,.!?;:\n")
        var chunks: [String] = []
        var current = ""

        for scalar in content.unicodeScalars {
            current.unicodeScalars.append(scalar)

            if punctuationSet.contains(scalar) || current.count >= 8 {
                chunks.append(current)
                current = ""
            }
        }

        if !current.isEmpty {
            chunks.append(current)
        }

        return chunks
    }

    private func lightStreamingDelay(after chunk: String) -> UInt64 {
        if chunk.contains("\n") {
            return 160_000_000
        }
        if let last = chunk.last, "，。！？；：,.!?;:".contains(last) {
            return 130_000_000
        }
        return 70_000_000
    }

    private func rememberUserHints(from text: String) {
        if let position = extractJobKeyword(from: text) {
            memoryManager.recordMentionedPosition(position)
        }
        if let city = extractCity(from: text) {
            memoryManager.recordMentionedCity(city)
        }
        refreshLongTermMemorySnapshot()
    }

    private func mergePayload(_ base: [String: String], extra: [String: String]) -> [String: String] {
        base.merging(extra) { _, new in new }
    }

    private func updateAgentCard(
        jobId: Int,
        cardType: AIAgentCardType,
        matchingActionType: AIAgentActionType? = nil,
        status: String,
        collapse: Bool = false,
        disableMatchingActions: Set<AIAgentActionType> = []
    ) {
        let jobIdString = String(jobId)

        for messageIndex in stride(from: messages.count - 1, through: 0, by: -1) {
            guard var cards = messages[messageIndex].actionCards else { continue }
            var updated = false

            for cardIndex in cards.indices {
                guard cards[cardIndex].cardType == cardType else { continue }
                let matches = cards[cardIndex].buttons.contains { button in
                    guard button.action.payload["job_id"] == jobIdString else { return false }
                    if let matchingActionType {
                        return button.action.actionType == matchingActionType
                    }
                    return true
                }
                guard matches else { continue }

                if collapse {
                    cards[cardIndex] = cards[cardIndex].consumed(status: status)
                } else if !disableMatchingActions.isEmpty {
                    cards[cardIndex] = cards[cardIndex].disablingActions(disableMatchingActions, status: status)
                } else {
                    cards[cardIndex].status = status
                }
                updated = true
            }

            if updated {
                let messageId = messages[messageIndex].id
                updateMessage(id: messageId) { message in
                    message.actionCards = cards
                }
                break
            }
        }
    }

    private func updateLatestCard(
        matchingActionType: AIAgentActionType,
        status: String,
        disableMatchingActions: Set<AIAgentActionType> = [],
        collapse: Bool = false
    ) {
        for messageIndex in stride(from: messages.count - 1, through: 0, by: -1) {
            guard var cards = messages[messageIndex].actionCards else { continue }
            var updated = false

            for cardIndex in cards.indices {
                let matches = cards[cardIndex].buttons.contains { $0.action.actionType == matchingActionType }
                guard matches else { continue }

                if collapse {
                    cards[cardIndex] = cards[cardIndex].consumed(status: status)
                } else if !disableMatchingActions.isEmpty {
                    cards[cardIndex] = cards[cardIndex].disablingActions(disableMatchingActions, status: status)
                } else {
                    cards[cardIndex].status = status
                }
                updated = true
                break
            }

            if updated {
                let messageId = messages[messageIndex].id
                updateMessage(id: messageId) { message in
                    message.actionCards = cards
                }
                break
            }
        }
    }

    private func resolveReferencedJob(from text: String) -> JobListingItem? {
        guard !latestJobCards.isEmpty else { return nil }
        if let ordinal = extractOrdinalIndex(from: text) {
            guard ordinal >= 0, ordinal < latestJobCards.count else { return nil }
            return latestJobCards[ordinal]
        }
        return latestJobCards.first
    }

    private func extractOrdinalIndex(from text: String) -> Int? {
        if let match = text.range(of: #"第\s*(\d+)\s*个"#, options: .regularExpression) {
            let fragment = String(text[match])
            if let digitMatch = fragment.range(of: #"\d+"#, options: .regularExpression),
               let number = Int(fragment[digitMatch]) {
                return max(0, number - 1)
            }
        }
        let mapping: [String: Int] = ["第一": 0, "第二": 1, "第三": 2, "第四": 3]
        for (key, value) in mapping where text.contains(key) {
            return value
        }
        return nil
    }

    private func extractCity(from text: String) -> String? {
        let knownCities = ["北京", "上海", "深圳", "广州", "杭州", "成都", "南京", "苏州", "武汉", "西安"]
        return knownCities.first(where: { text.contains($0) })
    }

    private func extractSalaryRange(from text: String) -> SalaryRange? {
        let patterns = [
            #"(\\d{1,3})\\s*(?:-|~|到|至)\\s*(\\d{1,3})\\s*[kK]?"#,
            #"(\\d{1,3})\\s*[kK]\\s*(?:-|~|到|至)\\s*(\\d{1,3})\\s*[kK]?"#
        ]

        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(text.startIndex..., in: text)
            guard let match = regex.firstMatch(in: text, options: [], range: range),
                  let minRange = Range(match.range(at: 1), in: text),
                  let maxRange = Range(match.range(at: 2), in: text),
                  let min = Int(text[minRange]),
                  let max = Int(text[maxRange]) else {
                continue
            }
            return SalaryRange(min: min, max: max)
        }
        return nil
    }

    private func extractJobKeyword(from text: String) -> String? {
        let keywords = ["产品经理", "产品", "iOS", "Android", "运营", "设计", "前端", "后端", "测试", "数据分析"]
        if let hit = keywords.first(where: { text.localizedCaseInsensitiveContains($0) }) {
            return hit
        }
        return nil
    }

    private func followUpAnchor(for job: Job) -> Date {
        job.statusUpdatedAt ?? job.applicationDate ?? job.createdAt
    }

    private func daysSince(_ date: Date) -> Int {
        Calendar.current.dateComponents([.day], from: date, to: Date()).day ?? 0
    }

    // MARK: - Persistence
    
    private func loadSessions() {
        guard let data = UserDefaults.standard.data(forKey: sessionsStorageKey),
              let sessions = try? JSONDecoder().decode([ChatSession].self, from: data) else {
            return
        }
        chatSessions = sessions
    }
    
    private func saveSessions() {
        // 限制会话数量
        let sessionsToSave = Array(chatSessions.prefix(maxSessions))
        
        if let data = try? JSONEncoder().encode(sessionsToSave) {
            UserDefaults.standard.set(data, forKey: sessionsStorageKey)
        }
    }
    
    private func loadCurrentSession() {
        // 尝试加载上次的会话
        if let sessionIdString = UserDefaults.standard.string(forKey: currentSessionKey),
           let sessionId = UUID(uuidString: sessionIdString),
           let session = chatSessions.first(where: { $0.id == sessionId }) {
            currentSessionId = sessionId
            // 限制加载的消息数量，防止内存溢出
            let loadedMessages = session.messages.suffix(maxMessagesPerSession).map { $0.toChatMessage() }
            messages = Array(loadedMessages)
            latestJobCards = memoryManager.restoreCurrentSearchResults(for: sessionId)
            // 恢复该会话使用的人格
            selectedPersona = session.personaType
        } else {
            // 创建新会话（使用当前人格）
            let newSession = ChatSession(personaType: selectedPersona)
            currentSessionId = newSession.id
            messages = []
        }
    }
    
    private func saveCurrentSessionToHistory() {
        guard let sessionId = currentSessionId else { return }
        
        // 只保存有实际内容的会话（排除只有欢迎消息的情况）
        let userMessages = messages.filter { $0.role == .user && $0.status == .sent }
        guard !userMessages.isEmpty else { return }
        
        // 保存所有有内容的消息（包括正在流式输出的消息）
        // 限制消息数量，只保留最近的消息，防止内存溢出
        let filteredMessages = messages
            .filter { msg in
                // 保存已发送的消息，以及有内容的流式消息
                switch msg.status {
                case .sent:
                    return true
                case .streaming:
                    return !msg.content.isEmpty  // 流式消息只要有内容就保存
                default:
                    return false
                }
            }
        
        // 如果消息太多，只保留最新的消息
        let limitedMessages = filteredMessages.count > maxMessagesPerSession
            ? Array(filteredMessages.suffix(maxMessagesPerSession))
            : filteredMessages
        
        let savedMessages = limitedMessages.map { SavedChatMessage(from: $0) }
        
        if let existingIndex = chatSessions.firstIndex(where: { $0.id == sessionId }) {
            // 更新现有会话
            chatSessions[existingIndex].messages = savedMessages
            chatSessions[existingIndex].updatedAt = Date()
            chatSessions[existingIndex].personaType = selectedPersona
            chatSessions[existingIndex].generateTitle()
        } else {
            // 创建新会话（包含当前人格）
            var newSession = ChatSession(
                id: sessionId,
                messages: savedMessages,
                createdAt: messages.first?.timestamp ?? Date(),
                updatedAt: Date(),
                personaType: selectedPersona
            )
            newSession.generateTitle()
            chatSessions.insert(newSession, at: 0)
        }
        
        saveSessions()
    }
    
    func saveMessages() {
        saveCurrentSessionToHistory()
        syncSessionMemory()
    }
    
    private func currentMonthString() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM"
        return formatter.string(from: Date())
    }
    
    // MARK: - Persona Persistence
    
    private func savePersona() {
        UserDefaults.standard.set(selectedPersona.rawValue, forKey: personaStorageKey)
    }
    
    /// Change persona - saves current session and starts a new one
    func changePersona(to persona: AIPersonaType) {
        // Don't do anything if persona is the same
        guard persona != selectedPersona else { return }
        
        // Save current session to history before switching
        saveCurrentSessionToHistory()
        
        // Update persona
        selectedPersona = persona
        
        // Create new session with new persona
        let newSession = ChatSession(personaType: persona)
        currentSessionId = newSession.id
        messages = []
        
        // Stream welcome message with typing animation for new persona
        streamWelcomeMessage(for: persona)
        
        // Save current session ID
        UserDefaults.standard.set(newSession.id.uuidString, forKey: currentSessionKey)
        
        print("🔄 Persona changed to \(persona.rawValue), started new session: \(newSession.id.uuidString.prefix(8))")
    }
    
    // MARK: - JD Match Context Handling
    
    /// Process pending JD match context from NavigationCoordinator
    /// This saves the current session and starts a new one with the JD match prompt
    func processJDMatchContext(_ context: JDMatchContext) {
        // Save current session to history (if has content)
        saveCurrentSessionToHistory()
        
        // Cancel any existing welcome streaming
        welcomeTask?.cancel()
        
        // Cancel any existing streaming task
        currentTask?.cancel()
        currentTask = nil
        isLoading = false
        
        // Keep user's selected persona (don't force change)
        // selectedPersona stays as is - using user's last selected persona
        
        // Create new session
        let newSession = ChatSession(personaType: selectedPersona)
        currentSessionId = newSession.id
        messages = []
        
        // Add a brief welcome message (not streaming for faster experience)
        let welcomeMessage = ChatMessage(
            role: .assistant,
            content: "好的，我来帮你分析这份简历与「\(context.job.companyName) - \(context.job.position)」职位的匹配度。",
            status: .sent
        )
        messages.append(welcomeMessage)
        
        // 显示给用户的简短消息（不包含职位详情和简历内容）
        let displayMessage = context.displayPrompt
        // 发送给 AI 的完整内容
        let fullPrompt = context.generatePrompt()
        
        // 创建用户消息（显示简短版本）
        let userMessage = ChatMessage(
            role: .user,
            content: displayMessage,
            status: .sent,
            sceneType: .jobAnalysis
        )
        messages.append(userMessage)
        
        // 创建 AI 回复的 loading 消息
        let loadingMessage = ChatMessage.loadingMessage()
        messages.append(loadingMessage)
        
        isLoading = true
        errorMessage = nil
        
        // Save current session ID
        UserDefaults.standard.set(newSession.id.uuidString, forKey: currentSessionKey)
        
        print("📊 Started JD match analysis for \(context.job.companyName) - \(context.job.position)")
        
        // Get conversation history (excluding loading message)
        let history = messages.filter { 
            $0.role != .system && 
            $0.status != .streaming &&
            $0.id != loadingMessage.id
        }
        
        // Build context (不包含简历，因为已经在 fullPrompt 中)
        let contextSummary = dataManager.flatMap { AIChatService.buildContextSummary(from: $0) }
        
        // 发送完整的 prompt 给 AI（而不是显示的简短消息）
        currentTask = Task {
            await streamChat(
                message: fullPrompt,
                scene: .jobAnalysis,
                context: contextSummary,
                history: history,
                loadingMessageId: loadingMessage.id
            )
        }
    }
    
    // MARK: - Welcome Message Streaming
    
    /// Stream welcome message with typing animation effect
    /// - Parameters:
    ///   - persona: The AI persona to use
    ///   - replaceFirst: Whether to replace the first message (for persona change)
    func streamWelcomeMessage(for persona: AIPersonaType, replaceFirst: Bool = false) {
        // Cancel any existing welcome task
        welcomeTask?.cancel()
        
        // Get user stage from memory manager for stage-aware welcome message
        let userStage = memoryManager.userProfile?.data.userStage
        
        // Get the full welcome message content with stage-aware suggestions
        let fullContent = persona.getWelcomeMessage(userStage: userStage)
        
        // Create or replace the streaming message
        if replaceFirst && !messages.isEmpty {
            var updatedMessages = messages
            updatedMessages[0] = ChatMessage.streamingWelcomeMessage(for: persona)
            messages = updatedMessages
        } else {
            messages.append(ChatMessage.streamingWelcomeMessage(for: persona))
        }
        
        let messageIndex = replaceFirst ? 0 : messages.count - 1
        let messageId = messages[messageIndex].id
        
        // Start streaming animation
        welcomeTask = Task { [weak self] in
            guard let self = self else { return }
            
            var currentContent = ""
            let characters = Array(fullContent)
            
            // Typing speed: 30-50ms per character for natural feel
            let baseDelay: UInt64 = 35_000_000 // 35ms in nanoseconds
            
            for (index, char) in characters.enumerated() {
                // Check for cancellation
                if Task.isCancelled { break }
                
                currentContent.append(char)
                
                // Update message content
                await MainActor.run {
                    if self.messages.firstIndex(where: { $0.id == messageId }) != nil {
                        let visibleContent = currentContent
                        self.updateMessage(id: messageId) { message in
                            message.content = visibleContent
                        }
                    }
                }
                
                // Variable delay for more natural typing feel
                // Longer pause after punctuation
                var delay = baseDelay
                if "，。！？,.!?;；".contains(char) {
                    delay = 100_000_000 // 100ms pause after punctuation
                } else if char == "\n" {
                    delay = 150_000_000 // 150ms pause after newline
                }
                
                // Skip delay for last character
                if index < characters.count - 1 {
                    try? await Task.sleep(nanoseconds: delay)
                }
            }
            
            // Mark as sent when complete
            await MainActor.run {
                if self.messages.firstIndex(where: { $0.id == messageId }) != nil {
                    self.updateMessage(id: messageId) { message in
                        message.status = .sent
                    }
                }
            }
        }
    }
    
    /// Cancel welcome message streaming
    func cancelWelcomeStreaming() {
        welcomeTask?.cancel()
        welcomeTask = nil
        
        // Mark any streaming welcome message as sent
        if let index = messages.firstIndex(where: { $0.status == .streaming && $0.role == .assistant }) {
            let messageId = messages[index].id
            updateMessage(id: messageId) { message in
                if message.content.isEmpty {
                    message.content = selectedPersona.getWelcomeMessage(userStage: currentJobStage.rawValue)
                }
                message.status = .sent
            }
        }
    }
    
    // MARK: - AI Action Handling
    
    /// AI 操作指令类型
    enum AIAction {
        case addJob(url: String, jobTitle: String?, companyName: String?, location: String?, salary: String?, description: String?)
    }
    
    /// 解析 AI 回复中的操作指令
    /// 格式：<<<ACTION:ADD_JOB>>>{"url": "..."}<<<END_ACTION>>>
    private func parseAIAction(from content: String) -> (displayContent: String, action: AIAction?)? {
        // 查找操作指令
        let actionPattern = "<<<ACTION:(\\w+)>>>(.*?)<<<END_ACTION>>>"
        guard let regex = try? NSRegularExpression(pattern: actionPattern, options: [.dotMatchesLineSeparators]) else {
            return nil
        }
        
        let range = NSRange(content.startIndex..., in: content)
        guard let match = regex.firstMatch(in: content, options: [], range: range) else {
            return nil // 没有操作指令
        }
        
        // 提取操作类型和数据
        guard let actionTypeRange = Range(match.range(at: 1), in: content),
              let dataRange = Range(match.range(at: 2), in: content) else {
            return nil
        }
        
        let actionType = String(content[actionTypeRange])
        let dataString = String(content[dataRange]).trimmingCharacters(in: .whitespacesAndNewlines)
        
        // 移除操作指令，保留显示内容
        let fullMatchRange = Range(match.range, in: content)!
        var displayContent = content
        displayContent.removeSubrange(fullMatchRange)
        displayContent = displayContent.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // 解析具体操作
        var action: AIAction?
        
        switch actionType {
        case "ADD_JOB":
            // 解析 JSON 数据
            if let jsonData = dataString.data(using: .utf8),
               let json = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any],
               let url = json["url"] as? String {
                let jobTitle = json["job_title"] as? String
                let companyName = json["company_name"] as? String
                let location = json["location"] as? String
                let salary = json["salary"] as? String
                let description = json["description"] as? String
                action = .addJob(url: url, jobTitle: jobTitle, companyName: companyName, location: location, salary: salary, description: description)
                print("🎯 Parsed ADD_JOB action: \(companyName ?? "") - \(jobTitle ?? "")")
            }
        default:
            print("⚠️ Unknown action type: \(actionType)")
        }
        
        return (displayContent, action)
    }
    
    /// 执行 AI 操作指令
    private func executeAIAction(_ action: AIAction, messageId: UUID) async {
        switch action {
        case .addJob(let url, let jobTitle, let companyName, let location, let salary, let description):
            await executeAddJobAction(url: url, jobTitle: jobTitle, companyName: companyName, location: location, salary: salary, description: description, messageId: messageId)
        }
    }
    
    /// 执行添加职位操作
    private func executeAddJobAction(url: String, jobTitle: String?, companyName: String?, location: String?, salary: String?, description: String?, messageId: UUID) async {
        guard let dataManager = dataManager else {
            print("❌ DataManager not available")
            appendSystemMessage("添加失败：数据管理器不可用")
            return
        }
        
        print("🚀 Executing ADD_JOB action: \(companyName ?? "") - \(jobTitle ?? "")")
        
        // 添加一条系统消息表示正在处理
        let processingMessage = ChatMessage(
            role: .assistant,
            content: "⏳ 正在添加职位...",
            status: .streaming
        )
        messages.append(processingMessage)
        let processingMessageId = processingMessage.id
        
        // 检查是否有基本的职位信息（职位名称或公司名称）
        let hasBasicInfo = (jobTitle != nil && !jobTitle!.isEmpty) || (companyName != nil && !companyName!.isEmpty)
        
        if hasBasicInfo {
            // AI 已经提取了职位信息，直接使用
            // 检查是否可以添加新职位
            if !dataManager.canAddNewJob() {
                updateProcessingMessage(id: processingMessageId, content: "❌ 添加失败：已达到免费版职位数量上限，请升级 Pro 版本")
                return
            }
            
            // 创建新职位
            let newJob = Job(
                companyName: companyName ?? "未知公司",
                position: jobTitle ?? "未知职位",
                status: .wishlist,
                salary: salary ?? "",
                location: location,
                description: description,
                jobUrl: url
            )
            
            // 添加到 DataManager
            dataManager.addJob(newJob)
            
            // 更新处理消息
            let successMessage = """
            ✅ 职位已添加到求职清单！
            
            【职位信息】
            公司：\(newJob.companyName)
            职位：\(newJob.position)
            地点：\(newJob.location ?? "未知")
            薪资：\(newJob.salary.isEmpty ? "面议" : newJob.salary)
            
            你可以在「首页」查看和管理这个职位。
            """
            updateProcessingMessage(id: processingMessageId, content: successMessage)
            
            print("✅ Job added successfully: \(newJob.companyName) - \(newJob.position)")
            saveMessages()
            return
        }
        
        // 如果 AI 没有提取到信息，尝试调用 API 解析（作为备选方案）
        do {
            let aiService = AIService.shared
            let parseResult = try await aiService.parseJD(jdUrl: url)
            
            if parseResult.parsedSuccess {
                if !dataManager.canAddNewJob() {
                    updateProcessingMessage(id: processingMessageId, content: "❌ 添加失败：已达到免费版职位数量上限，请升级 Pro 版本")
                    return
                }
                
                let newJob = Job(
                    companyName: parseResult.companyName ?? "未知公司",
                    position: parseResult.jobTitle ?? "未知职位",
                    status: .wishlist,
                    salary: parseResult.salaryRange ?? "",
                    location: parseResult.location,
                    description: parseResult.rawTextCleaned,
                    jobUrl: parseResult.sourceUrl ?? url
                )
                
                dataManager.addJob(newJob)
                
                let successMessage = """
                ✅ 职位已添加到求职清单！
                
                【职位信息】
                公司：\(newJob.companyName)
                职位：\(newJob.position)
                地点：\(newJob.location ?? "未知")
                薪资：\(newJob.salary.isEmpty ? "面议" : newJob.salary)
                
                你可以在「首页」查看和管理这个职位。
                """
                updateProcessingMessage(id: processingMessageId, content: successMessage)
                print("✅ Job added via API fallback: \(newJob.companyName) - \(newJob.position)")
            } else {
                updateProcessingMessage(id: processingMessageId, content: "❌ 解析职位信息失败，请直接复制粘贴 JD 文本并告诉我添加。")
            }
        } catch {
            print("❌ Failed to parse JD: \(error)")
            updateProcessingMessage(id: processingMessageId, content: "❌ 添加失败：无法从链接获取职位信息。请直接复制粘贴 JD 文本并告诉我添加。")
        }
        
        saveMessages()
    }
    
    /// 更新处理中的消息
    private func updateProcessingMessage(id: UUID, content: String) {
        if messages.firstIndex(where: { $0.id == id }) != nil {
            updateMessage(id: id) { message in
                message.content = content
                message.status = .sent
            }
        }
    }
    
    /// 添加系统消息
    private func appendSystemMessage(_ content: String) {
        let message = ChatMessage(
            role: .assistant,
            content: content,
            status: .sent
        )
        messages.append(message)
        saveMessages()
    }
    
    // MARK: - Tab Appearance Handling
    
    /// 用户点击进入 AI 页面时调用
    /// - 没有对话内容时：显示新开场白
    /// - 有对话内容时：在底部添加开场白
    func onTabAppear() {
        // 取消之前可能存在的欢迎消息流
        welcomeTask?.cancel()

        let hasUserMessages = messages.contains { $0.role == .user }

        if !hasUserMessages {
            // 只有真正的空会话，才保持首页轻入口
            messages.removeAll()
            temporaryGreetingId = nil
            userHasRepliedToGreeting = false
        } else {
            // 已有真实对话时，回到页面只恢复现场，不再追加任何开场白
            temporaryGreetingId = nil
            userHasRepliedToGreeting = false
        }

        print("👋 AI Tab appeared - Messages: \(messages.count), Has user messages: \(hasUserMessages)")
    }
    
    /// 用户离开 AI 页面时调用
    /// 如果用户没有回复临时开场白，则删除它
    func onTabDisappear() {
        // 切页时只保存现场，不额外删改会话内容
        temporaryGreetingId = nil
        userHasRepliedToGreeting = false
        saveMessages()
        print("👋 AI Tab disappeared")
    }

    private func syncSessionMemory() {
        memoryManager.storeSessionMessages(
            sessionId: currentSessionId,
            messages: messages,
            currentIntent: memoryManager.inquiryState?.data.currentIntent,
            collectedParams: memoryManager.inquiryState?.data.collectedParams ?? [:],
            missingParams: memoryManager.inquiryState?.data.missingParams ?? []
        )
        refreshLongTermMemorySnapshot()
    }

    private func refreshLongTermMemorySnapshot() {
        guard let dataManager else { return }
        memoryManager.updateUserProfile(
            jobIntention: UserProfileManager.shared.jobIntention,
            jobs: dataManager.jobs,
            interviews: dataManager.interviews,
            resumes: dataManager.resumes
        )
    }
    
    /// 添加临时开场白（带打字动画）
    private func addTemporaryGreeting() {
        // 重置追踪状态
        userHasRepliedToGreeting = false
        
        // 创建流式欢迎消息
        let greetingMessage = ChatMessage.streamingWelcomeMessage(for: selectedPersona)
        messages.append(greetingMessage)
        temporaryGreetingId = greetingMessage.id
        
        // 获取完整的欢迎内容
        let fullContent = selectedPersona.getWelcomeMessage(userStage: currentJobStage.rawValue)
        let messageId = greetingMessage.id
        
        // 开始打字动画
        welcomeTask = Task { [weak self] in
            guard let self = self else { return }
            
            var currentContent = ""
            let characters = Array(fullContent)
            let baseDelay: UInt64 = 35_000_000 // 35ms
            
            for (index, char) in characters.enumerated() {
                if Task.isCancelled { break }
                
                currentContent.append(char)
                
                await MainActor.run {
                    if self.messages.firstIndex(where: { $0.id == messageId }) != nil {
                        let visibleContent = currentContent
                        self.updateMessage(id: messageId) { message in
                            message.content = visibleContent
                        }
                    }
                }
                
                var delay = baseDelay
                if "，。！？,.!?;；".contains(char) {
                    delay = 100_000_000
                } else if char == "\n" {
                    delay = 150_000_000
                }
                
                if index < characters.count - 1 {
                    try? await Task.sleep(nanoseconds: delay)
                }
            }
            
            // 完成后标记为已发送
            await MainActor.run {
                if self.messages.firstIndex(where: { $0.id == messageId }) != nil {
                    self.updateMessage(id: messageId) { message in
                        message.status = .sent
                    }
                }
            }
        }
        
        print("✨ Added temporary greeting: \(greetingMessage.id)")
    }
    
    /// 标记用户已回复开场白（在发送消息时调用）
    private func markUserRepliedToGreeting() {
        if temporaryGreetingId != nil {
            userHasRepliedToGreeting = true
            // 用户已回复，将临时开场白转为正式消息（不再删除）
            temporaryGreetingId = nil
            print("✅ User replied to greeting, marking as permanent")
        }
    }
}
