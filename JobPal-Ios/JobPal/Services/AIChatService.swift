//
//  AIChatService.swift
//  JobPal
//
//  Streaming AI Chat service using Server-Sent Events (SSE)
//

import Foundation

// MARK: - SSE Event Types

enum SSEEvent {
    case message(content: String, done: Bool, truncated: Bool)
    case done(usageCount: Int, agentTrace: AIChatAgentTrace?)
    case error(code: String, message: String)
}

// MARK: - Chat Service Error

enum AIChatError: LocalizedError {
    case networkError(Error)
    case invalidResponse
    case serverError(String)
    case rateLimitExceeded(String)
    case streamingError(String)
    case decodingError(Error)
    
    var errorDescription: String? {
        switch self {
        case .networkError(let error):
            return "ai.error.network".localized + ": \(error.localizedDescription)"
        case .invalidResponse:
            return "ai.error.invalid.response".localized
        case .serverError(let message):
            return message
        case .rateLimitExceeded(let message):
            return message
        case .streamingError(let message):
            return "ai.error.streaming".localized + ": \(message)"
        case .decodingError(let error):
            return "ai.error.decoding".localized + ": \(error.localizedDescription)"
        }
    }
    
    var isRateLimitError: Bool {
        if case .rateLimitExceeded = self {
            return true
        }
        return false
    }
}

// MARK: - AI Chat Service

class AIChatService {
    static let shared = AIChatService()
    
    private let baseURL = AIServiceConfig.baseURL
    private let session: URLSession
    private let memorySessionId: String
    
    private struct SyncChatData: Decodable {
        let answer: String
        let usageCount: Int
        let agentTrace: AIChatAgentTrace?
        
        enum CodingKeys: String, CodingKey {
            case answer
            case usageCount = "usage_count"
            case agentTrace = "agent_trace"
        }
    }
    
    private struct SyncChatAPIError: Decodable {
        let code: String
        let message: String
    }
    
    private struct SyncChatAPIResponse: Decodable {
        let success: Bool
        let data: SyncChatData?
        let error: SyncChatAPIError?
    }
    
    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 120  // Longer timeout for streaming
        config.timeoutIntervalForResource = 300
        self.session = URLSession(configuration: config)
        self.memorySessionId = "ios-\(UUID().uuidString)"
    }

    private struct EmptyAPIData: Decodable {}

    struct AgentMemoryListResponse: Decodable {
        let memories: [AIMemoryTraceItem]
    }

    struct AgentMemorySyncPolicy: Decodable {
        let ios: String?
        let web: String?
        let writes: String?
    }

    struct AgentMemoryContextWarning: Decodable {
        let code: String?
        let message: String?
    }

    struct AgentMemoryContextSync: Decodable {
        let budgetTokens: Int?
        let usedTokens: Int?
        let omittedCount: Int?
        let nextPageCursor: String?
        let reinforced: Bool?
        let warnings: [AgentMemoryContextWarning]?

        enum CodingKeys: String, CodingKey {
            case budgetTokens = "budget_tokens"
            case usedTokens = "used_tokens"
            case omittedCount = "omitted_count"
            case nextPageCursor = "next_page_cursor"
            case reinforced
            case warnings
        }
    }

    struct AgentMemorySyncResponse: Decodable {
        let authority: String?
        let longTermMemoryAuthority: String?
        let clientCachePolicy: AgentMemorySyncPolicy?
        let memories: [AIMemoryTraceItem]
        let context: AgentMemoryContextSync?

        enum CodingKeys: String, CodingKey {
            case authority
            case longTermMemoryAuthority = "long_term_memory_authority"
            case clientCachePolicy = "client_cache_policy"
            case memories
            case context
        }
    }

    struct AgentMemoryMutationResponse: Decodable {
        let memory: AIMemoryTraceItem?
        let archived: Bool?
        let deleted: Bool?
        let cleared: Bool?
    }

    struct AgentMemoryEventItem: Decodable {
        let eventId: String?
        let eventType: String?
        let subjectType: String?
        let subjectId: String?
        let source: String?
        let occurredAt: String?

        enum CodingKeys: String, CodingKey {
            case eventId = "event_id"
            case eventType = "event_type"
            case subjectType = "subject_type"
            case subjectId = "subject_id"
            case source
            case occurredAt = "occurred_at"
        }
    }

    struct AgentMemoryEventResponse: Decodable {
        let event: AgentMemoryEventItem?
        let writtenMemories: [AIMemoryTraceItem]?
        let memoryCandidates: [AIMemoryTraceItem]?
        let blockedMemories: [AIMemoryTraceItem]?

        enum CodingKeys: String, CodingKey {
            case event
            case writtenMemories = "written_memories"
            case memoryCandidates = "memory_candidates"
            case blockedMemories = "blocked_memories"
        }
    }
    
    private func requestChatSync(bodyData: Data) async throws -> SyncChatData {
        let syncURL = URL(string: baseURL + "/ai/chat/sync")!
        var request = URLRequest(url: syncURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        UserIdentityManager.shared.addAuthHeaders(to: &request)
        request.httpBody = bodyData
        
        print("🔁 Fallback to sync chat endpoint: \(syncURL)")
        
        let (data, response) = try await session.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AIChatError.invalidResponse
        }
        
        guard httpResponse.statusCode == 200 else {
            throw AIChatError.serverError("HTTP \(httpResponse.statusCode)")
        }
        
        let decoder = JSONDecoder()
        let apiResponse = try decoder.decode(SyncChatAPIResponse.self, from: data)
        
        if apiResponse.success, let syncData = apiResponse.data {
            return syncData
        }
        
        if let apiError = apiResponse.error {
            if apiError.code == "RATE_LIMIT_EXCEEDED" {
                throw AIChatError.rateLimitExceeded(apiError.message)
            }
            throw AIChatError.serverError(apiError.message)
        }
        
        throw AIChatError.invalidResponse
    }
    
    // MARK: - Stream Chat
    
    /// Stream chat response from AI assistant
    /// - Parameters:
    ///   - message: User's message
    ///   - sceneType: Current scene type
    ///   - contextSummary: Optional context summary JSON string
    ///   - history: Previous conversation history
    ///   - isPro: Whether user has Pro subscription
    ///   - onChunk: Callback for each content chunk
    ///   - onComplete: Callback when streaming completes
    ///   - onError: Callback for errors
    func streamChat(
        message: String,
        sceneType: ChatSceneType,
        contextSummary: String?,
        history: [ChatMessage],
        isPro: Bool,
        persona: AIPersonaType? = nil,
        onChunk: @escaping (String) -> Void,
        onComplete: @escaping (Int) -> Void,
        onError: @escaping (AIChatError) -> Void
    ) -> URLSessionDataTask? {
        // Build request
        let chatHistory = history.suffix(5).map { ChatHistoryItem(from: $0) }
        let requestBody = ChatRequest(
            userId: UserIdentityManager.shared.anonymousUserId,
            isPro: isPro,
            sceneType: sceneType.rawValue,
            message: message,
            contextSummary: contextSummary,
            history: chatHistory.isEmpty ? nil : Array(chatHistory),
            persona: persona?.rawValue,
            personaPrompt: persona?.systemPrompt,
            agentMode: true
        )
        
        guard let bodyData = try? JSONEncoder().encode(requestBody) else {
            onError(.invalidResponse)
            return nil
        }
        
        let url = URL(string: baseURL + "/ai/chat")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        
        // 使用统一的认证方法：登录后优先使用 Token
        UserIdentityManager.shared.addAuthHeaders(to: &request)
        
        request.httpBody = bodyData
        
        #if DEBUG
        print("📤 Starting chat stream...")
        if let jsonString = String(data: bodyData, encoding: .utf8) {
            print("Request body: \(jsonString.prefix(500))")
        }
        #endif
        
        // Create streaming task
        let task = session.dataTask(with: request) { [weak self] data, response, error in
            if let error = error {
                DispatchQueue.main.async {
                    onError(.networkError(error))
                }
                return
            }
            
            guard let httpResponse = response as? HTTPURLResponse else {
                DispatchQueue.main.async {
                    onError(.invalidResponse)
                }
                return
            }
            
            guard httpResponse.statusCode == 200 else {
                DispatchQueue.main.async {
                    onError(.serverError("HTTP \(httpResponse.statusCode)"))
                }
                return
            }
            
            guard let data = data else {
                DispatchQueue.main.async {
                    onError(.invalidResponse)
                }
                return
            }
            
            self?.parseSSEData(data, onChunk: onChunk, onComplete: onComplete, onError: onError)
        }
        
        task.resume()
        return task
    }
    
    /// Stream chat using async/await with AsyncThrowingStream
    func streamChatAsync(
        message: String,
        sceneType: ChatSceneType,
        contextSummary: String?,
        history: [ChatMessage],
        isPro: Bool,
        persona: AIPersonaType? = nil
    ) -> AsyncThrowingStream<SSEEvent, Error> {
        AsyncThrowingStream { continuation in
            // Build request
            let chatHistory = history.suffix(5).map { ChatHistoryItem(from: $0) }
            let requestBody = ChatRequest(
                userId: UserIdentityManager.shared.anonymousUserId,
                isPro: isPro,
                sceneType: sceneType.rawValue,
                message: message,
                contextSummary: contextSummary,
                history: chatHistory.isEmpty ? nil : Array(chatHistory),
                persona: persona?.rawValue,
                personaPrompt: persona?.systemPrompt,
                agentMode: true
            )
            
            guard let bodyData = try? JSONEncoder().encode(requestBody) else {
                continuation.finish(throwing: AIChatError.invalidResponse)
                return
            }
            
            let url = URL(string: baseURL + "/ai/chat")!
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
            
            // 使用统一的认证方法：登录后优先使用 Token
            UserIdentityManager.shared.addAuthHeaders(to: &request)
            
            request.httpBody = bodyData
            
            print("📤 Starting async chat stream to: \(url)")
            let hasAuth = request.value(forHTTPHeaderField: "Authorization") != nil
            let hasUserId = request.value(forHTTPHeaderField: "X-User-Id") != nil
            print("📤 Chat auth headers | Authorization=\(hasAuth) X-User-Id=\(hasUserId)")
            
            let streamTask = Task {
                do {
                    print("📡 Sending request...")
                    let (bytes, response) = try await self.session.bytes(for: request)

                    print("📡 Got response status: \((response as? HTTPURLResponse)?.statusCode ?? -1)")
                    
                    guard let httpResponse = response as? HTTPURLResponse else {
                        throw AIChatError.invalidResponse
                    }
                    
                    guard httpResponse.statusCode == 200 else {
                        print("❌ Chat HTTP status: \(httpResponse.statusCode)")
                        print("❌ Chat response headers: \(httpResponse.allHeaderFields)")
                        throw AIChatError.serverError("HTTP \(httpResponse.statusCode)")
                    }
                    
                    var yieldedAnyEvent = false
                    var streamFinished = false
                    var eventLines: [String] = []
                    var rawResponsePreview = ""

                    func processRawEvent(_ rawEvent: String) {
                        let events = Self.parseSSEMessages(rawEvent)
                        guard !events.isEmpty else { return }

                        for event in events {
                            yieldedAnyEvent = true
                            continuation.yield(event)

                            if case .done = event {
                                continuation.finish()
                                streamFinished = true
                                break
                            }
                            if case .error = event {
                                continuation.finish()
                                streamFinished = true
                                break
                            }
                        }
                    }

                    for try await line in bytes.lines {
                        if Task.isCancelled {
                            continuation.finish()
                            return
                        }

                        if rawResponsePreview.count < 4_096 {
                            rawResponsePreview += line + "\n"
                        }

                        if line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            let rawEvent = eventLines.joined(separator: "\n")
                            eventLines.removeAll(keepingCapacity: true)
                            processRawEvent(rawEvent)

                            if streamFinished {
                                return
                            }
                            if Task.isCancelled {
                                continuation.finish()
                                return
                            }
                        } else {
                            eventLines.append(line)
                        }
                    }

                    if !eventLines.isEmpty {
                        processRawEvent(eventLines.joined(separator: "\n"))
                        if streamFinished {
                            return
                        }
                    }
                    
                    if !yieldedAnyEvent {
                        // 某些错误路径可能返回 JSON 而不是 SSE
                        let previewData = Data(rawResponsePreview.utf8)
                        if let json = try? JSONSerialization.jsonObject(with: previewData) as? [String: Any],
                           let error = json["error"] as? [String: Any],
                           let code = error["code"] as? String,
                           let message = error["message"] as? String {
                            continuation.yield(.error(code: code, message: message))
                            continuation.finish()
                            return
                        } else {
                            print("⚠️ No SSE events parsed. Raw response preview: \(rawResponsePreview.prefix(300))")
                            throw AIChatError.invalidResponse
                        }
                    }
                    
                    continuation.finish()
                    
                } catch is CancellationError {
                    continuation.finish()
                } catch let urlError as URLError where urlError.code == .cannotParseResponse {
                    print("⚠️ SSE transport parse failed (-1017), trying sync fallback")
                    do {
                        let syncData = try await self.requestChatSync(bodyData: bodyData)
                        continuation.yield(.message(content: syncData.answer, done: true, truncated: false))
                        continuation.yield(.done(usageCount: syncData.usageCount, agentTrace: syncData.agentTrace))
                        continuation.finish()
                    } catch let chatError as AIChatError {
                        continuation.finish(throwing: chatError)
                    } catch {
                        continuation.finish(throwing: AIChatError.networkError(error))
                    }
                } catch let chatError as AIChatError {
                    continuation.finish(throwing: chatError)
                } catch {
                    print("❌ Stream error: \(error)")
                    continuation.finish(throwing: AIChatError.networkError(error))
                }
            }

            continuation.onTermination = { @Sendable _ in
                streamTask.cancel()
            }
        }
    }
    // MARK: - Get Usage
    
    func getUsage() async throws -> AIUsageInfo {
        let url = URL(string: baseURL + "/ai/chat/usage")!
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        
        // 使用统一的认证方法：登录后优先使用 Token
        UserIdentityManager.shared.addAuthHeaders(to: &request)
        
        let (data, response) = try await session.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw AIChatError.invalidResponse
        }
        
        struct APIResponse: Decodable {
            let success: Bool
            let data: AIUsageInfo?
        }
        
        let apiResponse = try JSONDecoder().decode(APIResponse.self, from: data)
        guard let usageInfo = apiResponse.data else {
            throw AIChatError.invalidResponse
        }
        
        return usageInfo
    }

    // MARK: - Agent Memory APIs

    func fetchAgentMemories(includeCandidates: Bool = true) async throws -> [AIMemoryTraceItem] {
        let includeValue = includeCandidates ? "true" : "false"
        let url = URL(string: baseURL + "/agent/memory/list?include_candidates=\(includeValue)")!
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        UserIdentityManager.shared.addAuthHeaders(to: &request)

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw AIChatError.invalidResponse
        }

        let apiResponse = try JSONDecoder().decode(APIResponse<AgentMemoryListResponse>.self, from: data)
        guard apiResponse.success, let payload = apiResponse.data else {
            throw AIChatError.serverError(apiResponse.error?.message ?? "记忆读取失败")
        }
        return payload.memories
    }

    func fetchAgentMemorySync(
        query: String = "",
        intent: String = "general_qa",
        includeCandidates: Bool = true
    ) async throws -> AgentMemorySyncResponse {
        let url = URL(string: baseURL + "/agent/memory/sync")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        UserIdentityManager.shared.addAuthHeaders(to: &request)
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "query": query,
            "intent": intent,
            "include_candidates": includeCandidates,
            "reinforce": false
        ])

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw AIChatError.invalidResponse
        }

        let apiResponse = try JSONDecoder().decode(APIResponse<AgentMemorySyncResponse>.self, from: data)
        guard apiResponse.success, let payload = apiResponse.data else {
            throw AIChatError.serverError(apiResponse.error?.message ?? "记忆同步失败")
        }
        AIMemoryManager.shared.clearBackendAuthoritativeLocalMirrors()
        return payload
    }

    func updateAgentMemoryStatus(memoryId: String, status: String) async throws -> AIMemoryTraceItem? {
        try await updateAgentMemory(memoryId: memoryId, patch: ["status": status])
    }

    func updateAgentMemory(memoryId: String, patch: [String: Any]) async throws -> AIMemoryTraceItem? {
        let url = URL(string: baseURL + "/agent/memory/\(memoryId)")!
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        UserIdentityManager.shared.addAuthHeaders(to: &request)
        request.httpBody = try JSONSerialization.data(withJSONObject: patch)

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw AIChatError.invalidResponse
        }

        let apiResponse = try JSONDecoder().decode(APIResponse<AgentMemoryMutationResponse>.self, from: data)
        guard apiResponse.success else {
            throw AIChatError.serverError(apiResponse.error?.message ?? "记忆更新失败")
        }
        return apiResponse.data?.memory
    }

    func archiveAgentMemory(memoryId: String) async throws {
        let url = URL(string: baseURL + "/agent/memory/\(memoryId)/archive")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        UserIdentityManager.shared.addAuthHeaders(to: &request)

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw AIChatError.invalidResponse
        }

        let apiResponse = try JSONDecoder().decode(APIResponse<AgentMemoryMutationResponse>.self, from: data)
        guard apiResponse.success else {
            throw AIChatError.serverError(apiResponse.error?.message ?? "记忆撤销失败")
        }
    }

    func deleteAgentMemory(memoryId: String) async throws {
        let url = URL(string: baseURL + "/agent/memory/\(memoryId)")!
        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"
        UserIdentityManager.shared.addAuthHeaders(to: &request)

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw AIChatError.invalidResponse
        }

        let apiResponse = try JSONDecoder().decode(APIResponse<AgentMemoryMutationResponse>.self, from: data)
        guard apiResponse.success else {
            throw AIChatError.serverError(apiResponse.error?.message ?? "记忆删除失败")
        }
    }

    func clearAgentMemories() async throws {
        let url = URL(string: baseURL + "/agent/memory/clear")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        UserIdentityManager.shared.addAuthHeaders(to: &request)

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw AIChatError.invalidResponse
        }

        let apiResponse = try JSONDecoder().decode(APIResponse<AgentMemoryMutationResponse>.self, from: data)
        guard apiResponse.success else {
            throw AIChatError.serverError(apiResponse.error?.message ?? "清空记忆失败")
        }
    }

    @discardableResult
    func recordAgentMemoryEvent(
        eventType: String,
        subjectType: String? = nil,
        subjectId: String? = nil,
        sessionId: String? = nil,
        clientEventId: String? = nil,
        text: String? = nil,
        payload: [String: Any] = [:],
        importance: Double? = nil,
        promote: Bool = true,
        source: String = "ios"
    ) async throws -> AgentMemoryEventResponse? {
        let url = URL(string: baseURL + "/agent/memory/events")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        UserIdentityManager.shared.addAuthHeaders(to: &request)

        var body: [String: Any] = [
            "event_type": eventType,
            "client_event_id": clientEventId ?? "\(sessionId ?? memorySessionId):\(eventType):\(subjectId ?? "none"):\(UUID().uuidString)",
            "session_id": sessionId ?? memorySessionId,
            "source": source,
            "payload": payload,
            "promote": promote
        ]
        if let subjectType { body["subject_type"] = subjectType }
        if let subjectId { body["subject_id"] = subjectId }
        if let text { body["text"] = text }
        if let importance { body["importance"] = importance }

        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw AIChatError.invalidResponse
        }

        let apiResponse = try JSONDecoder().decode(APIResponse<AgentMemoryEventResponse>.self, from: data)
        guard apiResponse.success else {
            throw AIChatError.serverError(apiResponse.error?.message ?? "记忆事件记录失败")
        }
        return apiResponse.data
    }
    
    // MARK: - Private Methods
    
    private func parseSSEData(
        _ data: Data,
        onChunk: @escaping (String) -> Void,
        onComplete: @escaping (Int) -> Void,
        onError: @escaping (AIChatError) -> Void
    ) {
        guard let text = String(data: data, encoding: .utf8) else {
            DispatchQueue.main.async {
                onError(.invalidResponse)
            }
            return
        }
        
        #if DEBUG
        print("📥 SSE Data: \(text.prefix(500))")
        #endif
        
        for event in Self.parseSSEMessages(text) {
            DispatchQueue.main.async {
                switch event {
                case .message(let content, _, _):
                    onChunk(content)
                case .done(let usageCount, _):
                    onComplete(usageCount)
                case .error(_, let message):
                    onError(.serverError(message))
                }
            }
        }
    }

    static func parseSSEMessages(_ text: String) -> [SSEEvent] {
        let normalizedText = text.replacingOccurrences(of: "\r\n", with: "\n")
        let lines = normalizedText.components(separatedBy: "\n")
        var rawEvents: [String] = []
        var currentLines: [String] = []

        func flushCurrentEvent() {
            let rawEvent = currentLines.joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !rawEvent.isEmpty {
                rawEvents.append(rawEvent)
            }
            currentLines.removeAll(keepingCapacity: true)
        }

        for line in lines {
            if line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                flushCurrentEvent()
                continue
            }

            if line.hasPrefix("event:"), !currentLines.isEmpty {
                flushCurrentEvent()
            }

            currentLines.append(line)
        }

        flushCurrentEvent()

        return rawEvents.compactMap { parseSSEMessage($0) }
    }

    private static func parseSSEMessage(_ message: String) -> SSEEvent? {
        let normalizedMessage = message.replacingOccurrences(of: "\r\n", with: "\n")
        let lines = normalizedMessage.components(separatedBy: "\n")
        var eventType = "message"
        var dataStr = ""
        
        for line in lines {
            if line.hasPrefix("event:") {
                eventType = String(line.dropFirst(6)).trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("data:") {
                let piece = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                if dataStr.isEmpty {
                    dataStr = piece
                } else {
                    dataStr += "\n" + piece
                }
            }
        }
        
        guard !dataStr.isEmpty,
              let jsonData = dataStr.data(using: .utf8) else {
            return nil
        }
        
        do {
            if let json = try JSONSerialization.jsonObject(with: jsonData) as? [String: Any] {
                // Check for error
                if let error = json["error"] as? [String: Any],
                   let code = error["code"] as? String,
                   let message = error["message"] as? String {
                    return .error(code: code, message: message)
                }
                
                // Check for done event
                if eventType == "done" {
                    let usageCount = json["usage_count"] as? Int ?? 0
                    let agentTrace = decodeAgentTrace(from: json["agent_trace"])
                    return .done(usageCount: usageCount, agentTrace: agentTrace)
                }
                
                // Regular message
                if let content = json["content"] as? String {
                    let done = json["done"] as? Bool ?? false
                    let truncated = json["truncated"] as? Bool ?? false
                    return .message(content: content, done: done, truncated: truncated)
                }
            }
        } catch {
            #if DEBUG
            print("❌ SSE parse error: \(error)")
            #endif
        }
        
        return nil
    }

    private static func decodeAgentTrace(from value: Any?) -> AIChatAgentTrace? {
        guard let value else { return nil }
        guard JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value) else {
            return nil
        }
        return try? JSONDecoder().decode(AIChatAgentTrace.self, from: data)
    }
}

// MARK: - Context Builder

extension AIChatService {
    
    /// Build context summary from DataManager
    static func buildContextSummary(from dataManager: DataManager) -> String? {
        let jobs = dataManager.jobs.filter { !$0.isArchived }
        let interviews = dataManager.interviews
        let resumes = dataManager.resumes
        let memoryManager = AIMemoryManager.shared
        let userProfileMemory = memoryManager.userProfile
        let preferenceMemory = memoryManager.aiPreferences
        let latestSearchMemory = memoryManager.latestRecentSearch()
        let latestMentionedPosition = memoryManager.latestMentionedPosition()
        let latestMentionedCity = memoryManager.latestMentionedCity()
        let userJobIntention = UserProfileManager.shared.jobIntention

        print("📋 Building context - Jobs: \(jobs.count), Resumes: \(resumes.count), Interviews: \(interviews.count)")

        // Count jobs by status
        var statusCounts: [String: Int] = [:]
        for status in JobStatus.allCases {
            let count = jobs.filter { $0.status == status }.count
            if count > 0 {
                statusCounts[status.displayName] = count
            }
        }

        // Get recent jobs (last 5)
        let recentJobs = jobs.sorted { $0.createdAt > $1.createdAt }.prefix(5).map { job in
            JobContextSummary.RecentJobInfo(
                companyName: job.companyName,
                position: job.position,
                status: job.status.displayName,
                lastInterviewDate: job.interviews.last.map { formatDate($0.date) }
            )
        }

        // Get default resume with extracted text content
        // 优先使用默认简历，如果没有默认简历则使用第一个简历
        let targetResume = resumes.first { $0.isDefault } ?? resumes.first

        let defaultResume: JobContextSummary.ResumeInfo?
        if let resume = targetResume {
            print("📄 Found resume: \(resume.name), isDefault: \(resume.isDefault)")
            let resumeContent = ResumeTextExtractor.shared.extractText(from: resume)

            // 不再截断简历内容，发送完整简历给后端
            // 后端会根据需要进行智能处理（如摘要提取）
            if let content = resumeContent {
                print("✅ Extracted \(content.count) characters from PDF")
            } else {
                print("⚠️ Failed to extract resume content")
            }

            defaultResume = JobContextSummary.ResumeInfo(
                name: resume.name,
                lastUpdated: formatDate(resume.lastUpdated),
                content: resumeContent
            )
        } else {
            print("⚠️ No resume found in DataManager")
            defaultResume = nil
        }

        // Get upcoming interviews (next 7 days)
        let now = Date()
        let weekLater = Calendar.current.date(byAdding: .day, value: 7, to: now)!
        let upcomingInterviews = interviews
            .filter { $0.date >= now && $0.date <= weekLater && $0.status == .scheduled }
            .sorted { $0.date < $1.date }
            .prefix(3)
            .map { interview in
                JobContextSummary.UpcomingInterviewInfo(
                    companyName: interview.companyName,
                    position: interview.jobTitle,
                    date: formatDate(interview.date),
                    type: interview.typeDisplayName
                )
            }

        let profileSnapshot = JobContextSummary.ProfileSnapshot(
            userStage: userProfileMemory?.data.userStage ?? AIJobSearchStage.exploring.rawValue,
            responseStyle: preferenceMemory?.data.responseStyle,
            preferredPersona: preferenceMemory?.data.preferredPersona,
            jobIntent: JobContextSummary.JobIntentSnapshot(
                position: userProfileMemory?.data.jobIntent?.position ?? (userJobIntention?.position.isEmpty == false ? userJobIntention?.position : nil),
                cities: userJobIntention?.workCities.isEmpty == false
                    ? userJobIntention?.workCities ?? []
                    : [userProfileMemory?.data.jobIntent?.city].compactMap { $0 },
                salaryMin: userProfileMemory?.data.jobIntent?.salaryMin ?? ((userJobIntention?.salaryRange.min ?? 0) > 0 ? userJobIntention?.salaryRange.min : nil),
                salaryMax: userProfileMemory?.data.jobIntent?.salaryMax ?? ((userJobIntention?.salaryRange.max ?? 0) > 0 ? userJobIntention?.salaryRange.max : nil),
                workType: userProfileMemory?.data.jobIntent?.workType ?? userJobIntention?.jobType.displayName,
                remoteAcceptable: userProfileMemory?.data.jobIntent?.remoteAcceptable ?? (userJobIntention?.workCities.contains("远程") == true)
            )
        )

        let recentSearchSnapshot = latestSearchMemory.map {
            JobContextSummary.RecentSearchSnapshot(
                query: $0.query,
                keyword: $0.filters.keyword,
                city: $0.filters.city,
                remote: $0.filters.remote,
                resultCount: $0.resultCount,
                timestamp: formatDateTime($0.timestamp)
            )
        }

        let mentionedHints: JobContextSummary.MentionedHints? = {
            let hint = JobContextSummary.MentionedHints(position: latestMentionedPosition, city: latestMentionedCity)
            return hint.position == nil && hint.city == nil ? nil : hint
        }()

        let summary = JobContextSummary(
            totalJobs: jobs.count,
            jobsByStatus: statusCounts,
            recentJobs: Array(recentJobs),
            defaultResume: defaultResume,
            upcomingInterviews: Array(upcomingInterviews),
            profile: profileSnapshot,
            recentSearch: recentSearchSnapshot,
            mentionedHints: mentionedHints
        )

        guard let data = try? JSONEncoder().encode(summary),
              let jsonString = String(data: data, encoding: .utf8) else {
            print("❌ Failed to encode context summary")
            return nil
        }

        print("📋 Context summary built, length: \(jsonString.count) chars")
        print("📋 Has resume content: \(defaultResume?.content != nil)")
        print("📋 Has long-term profile: \(profileSnapshot.jobIntent?.position != nil || recentSearchSnapshot != nil || mentionedHints != nil)")

        return jsonString
    }
    
    private static func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    private static func formatDateTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: date)
    }
}
