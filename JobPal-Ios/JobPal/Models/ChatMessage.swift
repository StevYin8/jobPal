//
//  ChatMessage.swift
//  JobPal
//
//  AI Chat message models
//

import Foundation

// MARK: - Scene Types

enum ChatSceneType: String, CaseIterable, Identifiable {
    case general = "general"
    case addJob = "add_job"
    case addInterview = "add_interview"
    case jobAnalysis = "job_analysis"
    case interviewPrep = "interview_prep"
    case interviewSummary = "interview_summary"
    
    var id: String { rawValue }
    
    var displayName: String {
        switch self {
        case .general:
            return "ai.scene.general".localized
        case .addJob:
            return "ai.scene.add.job".localized
        case .addInterview:
            return "ai.scene.add.interview".localized
        case .jobAnalysis:
            return "ai.scene.job".localized
        case .interviewPrep:
            return "ai.scene.interview.prep".localized
        case .interviewSummary:
            return "ai.scene.interview.summary".localized
        }
    }
    
    var icon: String {
        switch self {
        case .general:
            return "bubble.left.and.bubble.right"
        case .addJob:
            return "plus.rectangle.on.folder"
        case .addInterview:
            return "calendar.badge.plus"
        case .jobAnalysis:
            return "magnifyingglass.circle"
        case .interviewPrep:
            return "person.wave.2"
        case .interviewSummary:
            return "list.bullet.clipboard"
        }
    }
    
    var promptTemplate: String {
        switch self {
        case .general:
            return ""
        case .addJob:
            return "ai.prompt.add.job".localized
        case .addInterview:
            return "ai.prompt.add.interview".localized
        case .jobAnalysis:
            return "ai.prompt.job".localized
        case .interviewPrep:
            return "ai.prompt.interview.prep".localized
        case .interviewSummary:
            return "ai.prompt.interview.summary".localized
        }
    }
}

// MARK: - Message Role

enum ChatMessageRole: String, Codable {
    case user
    case assistant
    case system
}

// MARK: - Message Status

enum ChatMessageStatus: Equatable {
    case sending
    case streaming
    case sent
    case failed(String)
    
    var isFailed: Bool {
        if case .failed = self {
            return true
        }
        return false
    }
}

// MARK: - Chat Message

struct ChatMessage: Identifiable, Equatable {
    let id: UUID
    let role: ChatMessageRole
    var content: String
    let timestamp: Date
    var status: ChatMessageStatus
    var sceneType: ChatSceneType?
    var actionCards: [AIAgentCard]?
    var followUpSuggestions: [String]?
    
    init(
        id: UUID = UUID(),
        role: ChatMessageRole,
        content: String,
        timestamp: Date = Date(),
        status: ChatMessageStatus = .sent,
        sceneType: ChatSceneType? = nil,
        actionCards: [AIAgentCard]? = nil,
        followUpSuggestions: [String]? = nil
    ) {
        self.id = id
        self.role = role
        self.content = content
        self.timestamp = timestamp
        self.status = status
        self.sceneType = sceneType
        self.actionCards = actionCards
        self.followUpSuggestions = followUpSuggestions
    }
    
    static func == (lhs: ChatMessage, rhs: ChatMessage) -> Bool {
        lhs.id == rhs.id &&
        lhs.role == rhs.role &&
        lhs.content == rhs.content &&
        lhs.timestamp == rhs.timestamp &&
        lhs.status == rhs.status &&
        lhs.actionCards == rhs.actionCards &&
        lhs.followUpSuggestions == rhs.followUpSuggestions
    }
    
    // Create a welcome message based on persona with personalized greeting and stage-aware suggestions
    static func welcomeMessage(for persona: AIPersonaType? = nil, userName: String? = nil, userStage: String? = nil) -> ChatMessage {
        let content: String
        if let persona = persona {
            content = persona.getWelcomeMessage(userName: userName, userStage: userStage)
        } else {
            content = "ai.welcome.message".localized
        }
        return ChatMessage(
            role: .assistant,
            content: content,
            status: .sent
        )
    }
    
    // Create a welcome message that will be streamed (typing animation)
    static func streamingWelcomeMessage(for persona: AIPersonaType? = nil) -> ChatMessage {
        return ChatMessage(
            role: .assistant,
            content: "",
            status: .streaming
        )
    }
    
    // Create a loading message
    static func loadingMessage(content: String = "") -> ChatMessage {
        ChatMessage(
            role: .assistant,
            content: content,
            status: .streaming
        )
    }
}

// MARK: - API Models

struct ChatHistoryItem: Codable {
    let role: String
    let content: String
    
    init(from message: ChatMessage) {
        self.role = message.role.rawValue
        self.content = message.content
    }
}

struct ChatRequest: Encodable {
    let userId: String
    let isPro: Bool
    let sceneType: String
    let message: String
    let contextSummary: String?
    let history: [ChatHistoryItem]?
    let persona: String?
    let personaPrompt: String?
    let agentMode: Bool
    
    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case isPro = "is_pro"
        case sceneType = "scene_type"
        case message
        case contextSummary = "context_summary"
        case history
        case persona
        case personaPrompt = "persona_prompt"
        case agentMode = "agent_mode"
    }
}

// MARK: - Agent Trace

struct AIChatAgentTrace: Codable, Equatable {
    let memorySuggestions: [AIMemoryTraceItem]
    let writtenMemories: [AIMemoryTraceItem]
    let memoryCandidates: [AIMemoryTraceItem]
    let blockedMemories: [AIMemoryTraceItem]

    enum CodingKeys: String, CodingKey {
        case memorySuggestions = "memory_suggestions"
        case writtenMemories = "written_memories"
        case memoryCandidates = "memory_candidates"
        case blockedMemories = "blocked_memories"
    }

    init(
        memorySuggestions: [AIMemoryTraceItem] = [],
        writtenMemories: [AIMemoryTraceItem] = [],
        memoryCandidates: [AIMemoryTraceItem] = [],
        blockedMemories: [AIMemoryTraceItem] = []
    ) {
        self.memorySuggestions = memorySuggestions
        self.writtenMemories = writtenMemories
        self.memoryCandidates = memoryCandidates
        self.blockedMemories = blockedMemories
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        memorySuggestions = try container.decodeIfPresent([AIMemoryTraceItem].self, forKey: .memorySuggestions) ?? []
        writtenMemories = try container.decodeIfPresent([AIMemoryTraceItem].self, forKey: .writtenMemories) ?? []
        memoryCandidates = try container.decodeIfPresent([AIMemoryTraceItem].self, forKey: .memoryCandidates) ?? []
        blockedMemories = try container.decodeIfPresent([AIMemoryTraceItem].self, forKey: .blockedMemories) ?? []
    }
}

struct AIMemoryTraceItem: Codable, Equatable, Identifiable {
    let memoryId: String?
    let memoryType: String?
    let type: String?
    let key: String?
    let value: String?
    let source: String?
    let confidence: Double?
    let priority: String?
    let status: String?
    let autoSave: Bool?
    let policy: String?
    let decisionReason: String?
    let appliesToRecommendations: Bool?
    let scope: String?
    let sourceRefs: [String]?
    let validUntil: String?
    let lastUsedAt: String?
    let useCount: Int?
    let embedding: [Double]?
    let canonicalField: String?
    let supersedesMemoryId: String?

    var id: String {
        memoryId ?? "\(resolvedType)-\(key ?? "memory")-\(value ?? "")"
    }

    var resolvedType: String {
        memoryType ?? type ?? "memory"
    }

    enum CodingKeys: String, CodingKey {
        case memoryId = "memory_id"
        case memoryType = "memory_type"
        case type
        case key
        case value
        case source
        case confidence
        case priority
        case status
        case autoSave = "auto_save"
        case policy
        case decisionReason = "decision_reason"
        case appliesToRecommendations = "applies_to_recommendations"
        case scope
        case sourceRefs = "source_refs"
        case validUntil = "valid_until"
        case lastUsedAt = "last_used_at"
        case useCount = "use_count"
        case embedding
        case canonicalField = "canonical_field"
        case supersedesMemoryId = "supersedes_memory_id"
    }

    init(
        memoryId: String? = nil,
        memoryType: String? = nil,
        type: String? = nil,
        key: String? = nil,
        value: String? = nil,
        source: String? = nil,
        confidence: Double? = nil,
        priority: String? = nil,
        status: String? = nil,
        autoSave: Bool? = nil,
        policy: String? = nil,
        decisionReason: String? = nil,
        appliesToRecommendations: Bool? = nil,
        scope: String? = nil,
        sourceRefs: [String]? = nil,
        validUntil: String? = nil,
        lastUsedAt: String? = nil,
        useCount: Int? = nil,
        embedding: [Double]? = nil,
        canonicalField: String? = nil,
        supersedesMemoryId: String? = nil
    ) {
        self.memoryId = memoryId
        self.memoryType = memoryType
        self.type = type
        self.key = key
        self.value = value
        self.source = source
        self.confidence = confidence
        self.priority = priority
        self.status = status
        self.autoSave = autoSave
        self.policy = policy
        self.decisionReason = decisionReason
        self.appliesToRecommendations = appliesToRecommendations
        self.scope = scope
        self.sourceRefs = sourceRefs
        self.validUntil = validUntil
        self.lastUsedAt = lastUsedAt
        self.useCount = useCount
        self.embedding = embedding
        self.canonicalField = canonicalField
        self.supersedesMemoryId = supersedesMemoryId
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        memoryId = try container.decodeIfPresent(String.self, forKey: .memoryId)
        memoryType = try container.decodeIfPresent(String.self, forKey: .memoryType)
        type = try container.decodeIfPresent(String.self, forKey: .type)
        key = try container.decodeIfPresent(String.self, forKey: .key)
        source = try container.decodeIfPresent(String.self, forKey: .source)
        confidence = try container.decodeFlexibleDoubleIfPresent(forKey: .confidence)
        priority = try container.decodeIfPresent(String.self, forKey: .priority)
        status = try container.decodeIfPresent(String.self, forKey: .status)
        autoSave = try container.decodeIfPresent(Bool.self, forKey: .autoSave)
        policy = try container.decodeIfPresent(String.self, forKey: .policy)
        decisionReason = try container.decodeIfPresent(String.self, forKey: .decisionReason)
        appliesToRecommendations = try container.decodeIfPresent(Bool.self, forKey: .appliesToRecommendations)
        value = try container.decodeFlexibleStringIfPresent(forKey: .value)
        scope = try container.decodeIfPresent(String.self, forKey: .scope)
        sourceRefs = (try? container.decodeIfPresent([String].self, forKey: .sourceRefs)) ?? nil
        validUntil = try container.decodeIfPresent(String.self, forKey: .validUntil)
        lastUsedAt = try container.decodeIfPresent(String.self, forKey: .lastUsedAt)
        useCount = try container.decodeFlexibleIntIfPresent(forKey: .useCount)
        embedding = (try? container.decodeIfPresent([Double].self, forKey: .embedding)) ?? nil
        canonicalField = try container.decodeIfPresent(String.self, forKey: .canonicalField)
        supersedesMemoryId = try container.decodeIfPresent(String.self, forKey: .supersedesMemoryId)
    }
}

private extension KeyedDecodingContainer {
    func decodeFlexibleStringIfPresent(forKey key: Key) throws -> String? {
        if let value = try? decodeIfPresent(String.self, forKey: key) {
            return value
        }
        if let value = try? decodeIfPresent(Int.self, forKey: key) {
            return String(value)
        }
        if let value = try? decodeIfPresent(Double.self, forKey: key) {
            return String(value)
        }
        if let value = try? decodeIfPresent(Bool.self, forKey: key) {
            return value ? "true" : "false"
        }
        return nil
    }

    func decodeFlexibleDoubleIfPresent(forKey key: Key) throws -> Double? {
        if let value = try? decodeIfPresent(Double.self, forKey: key) {
            return value
        }
        if let value = try? decodeIfPresent(Int.self, forKey: key) {
            return Double(value)
        }
        if let value = try? decodeIfPresent(String.self, forKey: key) {
            return Double(value)
        }
        return nil
    }

    func decodeFlexibleIntIfPresent(forKey key: Key) throws -> Int? {
        if let value = try? decodeIfPresent(Int.self, forKey: key) {
            return value
        }
        if let value = try? decodeIfPresent(Double.self, forKey: key) {
            return Int(value)
        }
        if let value = try? decodeIfPresent(String.self, forKey: key) {
            return Int(value)
        }
        return nil
    }
}

// MARK: - Context Summary

struct JobContextSummary: Encodable {
    let totalJobs: Int
    let jobsByStatus: [String: Int]
    let recentJobs: [RecentJobInfo]
    let defaultResume: ResumeInfo?
    let upcomingInterviews: [UpcomingInterviewInfo]
    let profile: ProfileSnapshot?
    let recentSearch: RecentSearchSnapshot?
    let mentionedHints: MentionedHints?

    struct RecentJobInfo: Encodable {
        let companyName: String
        let position: String
        let status: String
        let lastInterviewDate: String?
    }

    struct ResumeInfo: Encodable {
        let name: String
        let lastUpdated: String
        let content: String? // Extracted text content from resume
    }

    struct UpcomingInterviewInfo: Encodable {
        let companyName: String
        let position: String
        let date: String
        let type: String
    }

    struct ProfileSnapshot: Encodable {
        let userStage: String
        let responseStyle: String?
        let preferredPersona: String?
        let jobIntent: JobIntentSnapshot?
    }

    struct JobIntentSnapshot: Encodable {
        let position: String?
        let cities: [String]
        let salaryMin: Int?
        let salaryMax: Int?
        let workType: String?
        let remoteAcceptable: Bool
    }

    struct RecentSearchSnapshot: Encodable {
        let query: String
        let keyword: String?
        let city: String?
        let remote: Bool?
        let resultCount: Int
        let timestamp: String
    }

    struct MentionedHints: Encodable {
        let position: String?
        let city: String?
    }
}

// MARK: - AI Usage

struct AIUsageInfo: Codable {
    let callsUsed: Int
    let callsLimit: Int
    let callsRemaining: Int
    let isPro: Bool
    
    enum CodingKeys: String, CodingKey {
        case callsUsed = "calls_used"
        case callsLimit = "calls_limit"
        case callsRemaining = "calls_remaining"
        case isPro = "is_pro"
    }
}
