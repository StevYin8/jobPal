//
//  AIChatViewModel.swift
//  JobPal
//
//  ViewModel for AI Chat functionality
//

import Foundation
import Combine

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
    
    // MARK: - Dependencies
    
    private let chatService = AIChatService.shared
    private weak var dataManager: DataManager?
    private var currentTask: Task<Void, Never>?
    
    // MARK: - Constants
    
    private let freeMonthlyLimit = 5
    private let messagesStorageKey = "ai_chat_messages"
    private let usageCountKey = "ai_chat_usage_count"
    private let usageMonthKey = "ai_chat_usage_month"
    
    // MARK: - Computed Properties
    
    var isPro: Bool {
        dataManager?.isSubscriptionActive ?? false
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
        !isLoading &&
        !hasReachedLimit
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
        
        // 临时：清除旧消息缓存，解决卡住的问题
        UserDefaults.standard.removeObject(forKey: messagesStorageKey)
        
        loadMessages()
        
        // Add welcome message if empty
        if messages.isEmpty {
            messages.append(.welcomeMessage())
        }
        
        // 确保初始状态正确
        isLoading = false
        currentTask = nil
        
        print("🤖 AIChatViewModel initialized - DEBUG MODE CHECK")
        print("🤖 isLoading: \(isLoading), canSendMessage will be: \(!inputText.isEmpty && !isLoading)")
    }
    
    func setDataManager(_ dataManager: DataManager) {
        self.dataManager = dataManager
    }
    
    // MARK: - Public Methods
    
    /// Send a message to the AI assistant
    func sendMessage() {
        #if DEBUG
        print("💬 sendMessage called")
        #endif
        
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            #if DEBUG
            print("💬 Empty text, returning")
            #endif
            return
        }
        
        #if DEBUG
        print("💬 Sending: \(text.prefix(50))")
        #endif
        
        // Check usage limit
        if hasReachedLimit {
            #if DEBUG
            print("💬 Rate limit reached")
            #endif
            showUpgradePrompt = true
            return
        }
        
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
    
    /// Clear all messages
    func clearMessages() {
        messages = [.welcomeMessage()]
        saveMessages()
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
        
        // Update loading message to cancelled state
        if let index = messages.lastIndex(where: { $0.status == .streaming }) {
            if messages[index].content.isEmpty {
                messages.remove(at: index)
            } else {
                messages[index].status = .sent
            }
        }
    }
    
    // MARK: - Private Methods
    
    private func streamChat(
        message: String,
        scene: ChatSceneType,
        context: String?,
        history: [ChatMessage],
        loadingMessageId: UUID
    ) async {
        #if DEBUG
        print("🚀 streamChat called - message: \(message.prefix(50))")
        #endif
        
        do {
            var fullContent = ""
            
            #if DEBUG
            print("🔄 Starting stream loop...")
            #endif
            
            for try await event in chatService.streamChatAsync(
                message: message,
                sceneType: scene,
                contextSummary: context,
                history: Array(history.suffix(10)),
                isPro: isPro
            ) {
                // Check for cancellation
                if Task.isCancelled { break }
                
                switch event {
                case .message(let content, _):
                    fullContent += content
                    
                    // Update message content
                    if let index = messages.firstIndex(where: { $0.id == loadingMessageId }) {
                        messages[index].content = fullContent
                        messages[index].status = .streaming
                    }
                    
                case .done(let usageCount):
                    // Mark as complete
                    if let index = messages.firstIndex(where: { $0.id == loadingMessageId }) {
                        messages[index].status = .sent
                    }
                    
                    // Update usage
                    if !isPro {
                        localUsageCount = usageCount
                        usageInfo = AIUsageInfo(
                            callsUsed: usageCount,
                            callsLimit: freeMonthlyLimit,
                            callsRemaining: max(0, freeMonthlyLimit - usageCount),
                            isPro: false
                        )
                    }
                    
                    isLoading = false
                    saveMessages()
                    
                case .error(let code, let errorMsg):
                    // Handle error
                    if let index = messages.firstIndex(where: { $0.id == loadingMessageId }) {
                        if code == "RATE_LIMIT_EXCEEDED" {
                            messages[index].status = .failed("ai.error.rate.limit".localized)
                            showUpgradePrompt = true
                        } else {
                            messages[index].status = .failed(errorMsg)
                        }
                        messages[index].content = fullContent.isEmpty ? "ai.error.no.response".localized : fullContent
                    }
                    
                    errorMessage = errorMsg
                    isLoading = false
                }
            }
            
            // Ensure loading state is reset
            isLoading = false
            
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
    
    // MARK: - Persistence
    
    private func loadMessages() {
        guard let data = UserDefaults.standard.data(forKey: messagesStorageKey),
              let savedMessages = try? JSONDecoder().decode([SavedChatMessage].self, from: data) else {
            return
        }
        
        messages = savedMessages.map { saved in
            ChatMessage(
                id: saved.id,
                role: ChatMessageRole(rawValue: saved.role) ?? .user,
                content: saved.content,
                timestamp: saved.timestamp,
                status: .sent,
                sceneType: saved.sceneType.flatMap { ChatSceneType(rawValue: $0) }
            )
        }
    }
    
    private func saveMessages() {
        let savedMessages = messages
            .filter { $0.status == .sent }
            .suffix(50) // Keep last 50 messages
            .map { SavedChatMessage(from: $0) }
        
        if let data = try? JSONEncoder().encode(savedMessages) {
            UserDefaults.standard.set(data, forKey: messagesStorageKey)
        }
    }
    
    private func currentMonthString() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM"
        return formatter.string(from: Date())
    }
}

// MARK: - Saved Message Model

private struct SavedChatMessage: Codable {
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
}
