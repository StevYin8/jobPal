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
    
    init(id: UUID = UUID(), title: String = "", messages: [SavedChatMessage] = [], createdAt: Date = Date(), updatedAt: Date = Date(), personaType: AIPersonaType = .eunuchMode) {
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

// MARK: - Saved Message Model

struct SavedChatMessage: Codable {
    let id: UUID
    let role: String
    let content: String
    let timestamp: Date
    let sceneType: String?
    
    init(from message: ChatMessage) {
        self.id = message.id
        self.role = message.role.rawValue
        self.content = message.content
        self.timestamp = message.timestamp
        self.sceneType = message.sceneType?.rawValue
    }
    
    func toChatMessage() -> ChatMessage {
        ChatMessage(
            id: id,
            role: ChatMessageRole(rawValue: role) ?? .user,
            content: content,
            timestamp: timestamp,
            status: .sent,
            sceneType: sceneType.flatMap { ChatSceneType(rawValue: $0) }
        )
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
    @Published var showPersonaSelection: Bool = false
    
    // MARK: - Persona
    
    @Published var selectedPersona: AIPersonaType {
        didSet {
            savePersona()
        }
    }
    
    // MARK: - Dependencies
    
    private let chatService = AIChatService.shared
    private weak var dataManager: DataManager?
    private var currentTask: Task<Void, Never>?
    private var welcomeTask: Task<Void, Never>?
    private var typingTask: Task<Void, Never>?
    private var languageChangeCancellable: AnyCancellable?
    
    // MARK: - Temporary Greeting Tracking
    
    /// 追踪临时开场白的 ID（用户未回复时会被删除）
    private var temporaryGreetingId: UUID?
    /// 标记用户是否已回复过临时开场白
    private var userHasRepliedToGreeting: Bool = false
    
    // MARK: - Constants
    
    private let freeMonthlyLimit = 15
    private let sessionsStorageKey = "ai_chat_sessions"
    private let currentSessionKey = "ai_chat_current_session"
    private let usageCountKey = "ai_chat_usage_count"
    private let usageMonthKey = "ai_chat_usage_month"
    private let personaStorageKey = "ai_selected_persona"
    private let maxSessions = 20 // 最多保存 20 个会话
    private let maxMessagesPerSession = 50 // 每个会话最多保存 50 条消息，防止内存溢出
    
    // MARK: - Computed Properties
    
    var isPro: Bool {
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
    
    init(dataManager: DataManager? = nil) {
        self.dataManager = dataManager
        
        // Load saved persona
        if let savedRawValue = UserDefaults.standard.string(forKey: "ai_selected_persona"),
           let persona = AIPersonaType(rawValue: savedRawValue) {
            self.selectedPersona = persona
        } else {
            self.selectedPersona = .eunuchMode
        }
        
        loadSessions()
        loadCurrentSession()
        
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
                    messages[index].status = .sent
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
        
        // 标记用户已回复开场白（使临时开场白变为正式消息）
        markUserRepliedToGreeting()
        
        // Clear input and scene
        inputText = ""
        let scene = selectedScene ?? .general
        selectedScene = nil
        
        // Create loading message
        let loadingMessage = ChatMessage.loadingMessage()
        messages.append(loadingMessage)
        
        isLoading = true
        errorMessage = nil
        
        // Get conversation history (excluding loading message)
        let history = messages.filter { 
            $0.role != .system && 
            $0.status != .streaming &&
            $0.id != loadingMessage.id
        }
        
        // Build context
        let context = dataManager.flatMap { AIChatService.buildContextSummary(from: $0) }
        
        // Start streaming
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
    
    /// Select a scene and fill prompt template
    func selectScene(_ scene: ChatSceneType) {
        selectedScene = scene
        if !scene.promptTemplate.isEmpty {
            inputText = scene.promptTemplate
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
        isLoading = false
        
        // Update loading message to cancelled state - 保留已输出的内容
        if let index = messages.lastIndex(where: { $0.status == .streaming }) {
            if messages[index].content.isEmpty {
                messages.remove(at: index)
            } else {
                messages[index].status = .sent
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
                
                switch event {
                case .message(let content, _, let truncated):
                    fullContent += content
                    // 如果响应被截断，追加提示
                    if truncated {
                        fullContent += "\n\n---\n*[回复过长，已自动截断。请尝试拆分问题或要求更简洁的回答。]*"
                    }
                    
                case .done(let usageCount):
                    print("🎉 ViewModel received .done event, fullContent length: \(fullContent.count)")
                    usageCountResult = usageCount
                    
                case .error(let code, let errorMsg):
                    print("❌ ViewModel received .error event: \(code) - \(errorMsg)")
                    
                    // Handle error immediately
                    if let index = messages.firstIndex(where: { $0.id == loadingMessageId }) {
                        if code == "RATE_LIMIT_EXCEEDED" {
                            messages[index].status = .failed("ai.error.rate.limit".localized)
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
                            messages[index].status = .failed(errorMsg)
                        }
                        messages[index].content = fullContent.isEmpty ? "ai.error.no.response".localized : fullContent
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
                if let index = messages.firstIndex(where: { $0.id == loadingMessageId }) {
                    messages[index].content = "ai.error.no.response".localized
                    messages[index].status = .sent
                }
                isLoading = false
                return
            }
            
            // Animate the response with typing effect
            await animateTyping(
                content: fullContent,
                messageId: loadingMessageId,
                usageCount: usageCountResult
            )
            
        } catch {
            // Handle streaming error
            if let index = messages.firstIndex(where: { $0.id == loadingMessageId }) {
                messages[index].status = .failed(error.localizedDescription)
                messages[index].content = "ai.error.request.failed".localized
            }
            
            errorMessage = error.localizedDescription
            isLoading = false
        }
    }
    
    /// Animate typing effect for AI response
    private func animateTyping(
        content: String,
        messageId: UUID,
        usageCount: Int
    ) async {
        // 首先检查是否有操作指令
        var displayContent = content
        var pendingAction: AIAction?
        
        if let parsed = parseAIAction(from: content) {
            displayContent = parsed.displayContent
            pendingAction = parsed.action
            print("🎯 Found AI action in response, display content length: \(displayContent.count)")
        }
        
        let characters = Array(displayContent)
        let charCount = characters.count
        
        // 对于超长内容（>1000字符），跳过动画直接显示
        // 因为 MarkdownTextView 渲染复杂内容（表格、列表等）非常耗时
        // 每次 UI 更新都会触发完整的 markdown 重新解析
        if charCount > 1000 {
            print("⚡ Long content (\(charCount) chars), skipping animation for better UX")
            
            if let index = messages.firstIndex(where: { $0.id == messageId }) {
                messages[index].content = displayContent
                messages[index].status = .sent
            }
            
            // Update usage - usageCount 现在是剩余次数（-1 表示无限）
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
            
            isLoading = false
            print("✅ Content displayed immediately, remaining: \(usageCount)")
            saveMessages()
            
            // 执行操作指令
            if let action = pendingAction {
                await executeAIAction(action, messageId: messageId)
            }
            return
        }
        
        // 对于中等长度内容，使用更大批次减少 UI 更新次数
        let batchSize: Int
        let batchDelay: UInt64
        
        if charCount > 500 {
            // 中长内容：每 50 个字符更新一次，间隔 25ms（约20次更新）
            batchSize = 50
            batchDelay = 25_000_000
        } else if charCount > 200 {
            // 中等内容：每 20 个字符更新一次，间隔 30ms
            batchSize = 20
            batchDelay = 30_000_000
        } else {
            // 短内容：每 5 个字符更新一次，间隔 40ms
            batchSize = 5
            batchDelay = 40_000_000
        }
        
        print("⌨️ Starting typing animation: \(charCount) chars, batch: \(batchSize), delay: \(batchDelay / 1_000_000)ms")
        
        // Update status to streaming before starting animation
        if let index = messages.firstIndex(where: { $0.id == messageId }) {
            messages[index].status = .streaming
        }
        
        var currentIndex = 0
        var lastSaveTime = Date()
        let saveInterval: TimeInterval = 3.0 // 每3秒保存一次
        
        while currentIndex < charCount {
            // Check for cancellation
            if Task.isCancelled { break }
            
            // 计算本批次结束位置
            let endIndex = min(currentIndex + batchSize, charCount)
            let currentContent = String(characters[0..<endIndex])
            
            // 批量更新 UI（减少重绘次数）
            if let msgIndex = messages.firstIndex(where: { $0.id == messageId }) {
                messages[msgIndex].content = currentContent
            }
            
            currentIndex = endIndex
            
            // 定期保存
            let now = Date()
            if now.timeIntervalSince(lastSaveTime) >= saveInterval {
                saveMessages()
                lastSaveTime = now
            }
            
            // 等待下一批
            if currentIndex < charCount {
                try? await Task.sleep(nanoseconds: batchDelay)
            }
        }
        
        // Final update - mark as sent
        if let index = messages.firstIndex(where: { $0.id == messageId }) {
            messages[index].content = displayContent // Ensure full content is displayed (without action markers)
            messages[index].status = .sent
        }
        
        // Update usage - usageCount 现在是剩余次数（-1 表示无限）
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
        
        isLoading = false
        print("✅ Typing animation complete, remaining: \(usageCount)")
        saveMessages() // 最终保存
        
        // 执行操作指令（如果有）
        if let action = pendingAction {
            await executeAIAction(action, messageId: messageId)
        }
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
        
        // Get the full welcome message content
        let fullContent = persona.getWelcomeMessage()
        
        // Create or replace the streaming message
        if replaceFirst && !messages.isEmpty {
            messages[0] = ChatMessage.streamingWelcomeMessage(for: persona)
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
                    if let msgIndex = self.messages.firstIndex(where: { $0.id == messageId }) {
                        self.messages[msgIndex].content = currentContent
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
                if let msgIndex = self.messages.firstIndex(where: { $0.id == messageId }) {
                    self.messages[msgIndex].status = .sent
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
            if messages[index].content.isEmpty {
                messages[index].content = selectedPersona.getWelcomeMessage()
            }
            messages[index].status = .sent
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
        if let index = messages.firstIndex(where: { $0.id == id }) {
            messages[index].content = content
            messages[index].status = .sent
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
        
        // 检查是否有真实的用户对话内容（排除 assistant 消息）
        let hasUserMessages = messages.contains { $0.role == .user }
        
        if !hasUserMessages {
            // 没有用户消息，清空并显示新开场白
            messages.removeAll()
            addTemporaryGreeting()
        } else {
            // 有用户消息，在底部添加临时开场白
            addTemporaryGreeting()
        }
        
        print("👋 AI Tab appeared - Messages: \(messages.count), Has user messages: \(hasUserMessages)")
    }
    
    /// 用户离开 AI 页面时调用
    /// 如果用户没有回复临时开场白，则删除它
    func onTabDisappear() {
        // 检查是否有临时开场白且用户没有回复
        if let greetingId = temporaryGreetingId, !userHasRepliedToGreeting {
            // 删除未被回复的临时开场白
            if let index = messages.firstIndex(where: { $0.id == greetingId }) {
                messages.remove(at: index)
                print("🗑️ Removed unanswered greeting message")
            }
        }
        
        // 重置追踪状态
        temporaryGreetingId = nil
        userHasRepliedToGreeting = false
        
        // 保存消息（不包含被删除的临时开场白）
        saveMessages()
        
        print("👋 AI Tab disappeared")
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
        let fullContent = selectedPersona.getWelcomeMessage()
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
                    if let msgIndex = self.messages.firstIndex(where: { $0.id == messageId }) {
                        self.messages[msgIndex].content = currentContent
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
                if let msgIndex = self.messages.firstIndex(where: { $0.id == messageId }) {
                    self.messages[msgIndex].status = .sent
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
