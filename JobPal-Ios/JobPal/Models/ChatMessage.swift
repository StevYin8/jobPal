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
    
    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case isPro = "is_pro"
        case sceneType = "scene_type"
        case message
        case contextSummary = "context_summary"
        case history
        case persona
        case personaPrompt = "persona_prompt"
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
