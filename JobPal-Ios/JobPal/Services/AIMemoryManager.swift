import Foundation

// MARK: - Memory Keys

enum AIMemoryKey: String, CaseIterable {
    // Long-term
    case userProfile = "jobpal_memory_user_profile"
    case aiPreferences = "jobpal_memory_ai_preferences"
    case behaviorPatterns = "jobpal_memory_behavior_patterns"

    // Medium-term
    case recentSearches = "jobpal_memory_recent_searches"
    case conversationSummaries = "jobpal_memory_conversation_summaries"
    case recentResumes = "jobpal_memory_recent_resumes"
    case mentionedInfo = "jobpal_memory_mentioned_info"

    // Short-term
    case sessionMessages = "jobpal_memory_session_messages"
    case currentSearchResults = "jobpal_memory_current_search_results"
    case inquiryState = "jobpal_memory_inquiry_state"
}

enum AIMemoryAuthority: String, Codable {
    case backendAuthoritative = "backend_authoritative"
    case localSessionCache = "local_session_cache"
    case localMirror = "local_mirror"
}

struct AIMemoryBoundaryPolicy {
    static let backendAuthoritativeKeys: Set<AIMemoryKey> = [
        .userProfile,
        .aiPreferences,
        .behaviorPatterns,
        .conversationSummaries,
        .recentResumes,
        .mentionedInfo
    ]

    static let localSessionCacheKeys: Set<AIMemoryKey> = [
        .recentSearches,
        .sessionMessages,
        .currentSearchResults,
        .inquiryState
    ]

    static func authority(for key: AIMemoryKey) -> AIMemoryAuthority {
        if localSessionCacheKeys.contains(key) {
            return .localSessionCache
        }
        if backendAuthoritativeKeys.contains(key) {
            return .backendAuthoritative
        }
        return .localMirror
    }
}

// MARK: - Long-term Memory

struct AIUserProfileMemory: Codable {
    let memoryType: String
    let version: String
    var updatedAt: Date
    var data: AIUserProfileMemoryData
}

struct AIUserProfileMemoryData: Codable {
    var userStage: String
    var jobIntent: AIJobIntentMemoryData?
    var profileSummary: AIProfileSummaryMemoryData?
    var stats: AIUserStatsMemoryData
}

struct AIJobIntentMemoryData: Codable {
    var position: String?
    var city: String?
    var salaryMin: Int?
    var salaryMax: Int?
    var workType: String?
    var remoteAcceptable: Bool
    var updatedAt: Date
}

struct AIProfileSummaryMemoryData: Codable {
    var completeness: Int
    var experienceYears: Int?
    var educationLevel: String?
    var topSkills: [String]
    var updatedAt: Date
}

struct AIUserStatsMemoryData: Codable {
    var totalApplications: Int
    var totalInterviews: Int
    var totalOffers: Int
    var lastUpdated: Date
}

struct AIPreferencesMemory: Codable {
    let memoryType: String
    let version: String
    var updatedAt: Date
    var data: AIPreferencesMemoryData
}

struct AIPreferencesMemoryData: Codable {
    var responseStyle: String?
    var preferredPersona: String?
    var notificationFrequency: String?
    var autoSuggestionsEnabled: Bool
    var languagePreference: String
}

struct AIBehaviorPatternsMemory: Codable {
    let memoryType: String
    let version: String
    var updatedAt: Date
    var data: AIBehaviorPatternsMemoryData
}

struct AIBehaviorPatternsMemoryData: Codable {
    var commonSearchTimes: [String]
    var commonSearchDays: [String]
    var mostUsedFeatures: [AIFeatureUsageMemoryData]
    var typicalSessionDurationMinutes: Int?
    var preferredJobTypes: [String]
    var preferredCompanySizes: [String]
}

struct AIFeatureUsageMemoryData: Codable {
    var feature: String
    var count: Int
}

// MARK: - Medium-term Memory

struct AIRecentSearchesMemory: Codable {
    let memoryType: String
    let version: String
    var updatedAt: Date
    var data: AIRecentSearchesMemoryData
}

struct AIRecentSearchesMemoryData: Codable {
    var searches: [AIRecentSearchItem]
    var maxCount: Int
    var retentionDays: Int
}

struct AIRecentSearchItem: Codable, Identifiable {
    var id: String
    var query: String
    var filters: AIRecentSearchFilterData
    var resultCount: Int
    var timestamp: Date
}

struct AIRecentSearchFilterData: Codable {
    var city: String?
    var salaryMin: Int?
    var salaryMax: Int?
    var workType: String?
    var remote: Bool?
    var keyword: String?
}

struct AIConversationSummariesMemory: Codable {
    let memoryType: String
    let version: String
    var updatedAt: Date
    var data: AIConversationSummariesData
}

struct AIConversationSummariesData: Codable {
    var summaries: [AIConversationSummaryItem]
    var maxCount: Int
    var retentionDays: Int
}

struct AIConversationSummaryItem: Codable, Identifiable {
    var id: String { sessionId }
    var sessionId: String
    var summary: String
    var keyTopics: [String]
    var actionsTaken: [AIActionCountItem]
    var userSentiment: String?
    var timestamp: Date
}

struct AIActionCountItem: Codable {
    var type: String
    var count: Int
}

struct AIRecentResumesMemory: Codable {
    let memoryType: String
    let version: String
    var updatedAt: Date
    var data: AIRecentResumesMemoryData
}

struct AIRecentResumesMemoryData: Codable {
    var resumes: [AIRecentResumeItem]
    var maxCount: Int
    var retentionDays: Int
}

struct AIRecentResumeItem: Codable, Identifiable {
    var id: UUID { resumeId }
    var resumeId: UUID
    var fileName: String
    var uploadTime: Date
    var lastUsedFor: String?
    var optimizationCount: Int
    var isDefault: Bool
}

struct AIMentionedInfoMemory: Codable {
    let memoryType: String
    let version: String
    var updatedAt: Date
    var data: AIMentionedInfoMemoryData
}

struct AIMentionedInfoMemoryData: Codable {
    var mentionedPositions: [AIMentionedCounter]
    var mentionedCities: [AIMentionedCounter]
    var mentionedCompanies: [AIMentionedCounter]
    var mentionedSkills: [AIMentionedCounter]
    var maxCountPerCategory: Int
    var retentionDays: Int
}

struct AIMentionedCounter: Codable, Identifiable {
    var id: String { value }
    var value: String
    var count: Int
    var lastMentioned: Date
}

// MARK: - Short-term Memory

struct AISessionMessagesMemory: Codable {
    let memoryType: String
    var sessionId: String
    var createdAt: Date
    var data: AISessionMessagesData
}

struct AISessionMessagesData: Codable {
    var messages: [AISessionMessageItem]
    var maxCount: Int
    var context: AISessionContextData
}

struct AISessionMessageItem: Codable, Identifiable {
    var id: String
    var role: String
    var content: String
    var intent: String?
    var missingParams: [String]?
    var extractedInfo: [String: String]?
    var timestamp: Date
}

struct AISessionContextData: Codable {
    var currentIntent: String?
    var collectedParams: [String: String]
    var missingParams: [String]
}

struct AICurrentSearchResultsMemory: Codable {
    let memoryType: String
    var sessionId: String
    var updatedAt: Date
    var data: AICurrentSearchResultsData
}

struct AICurrentSearchResultsData: Codable {
    var query: String
    var results: [JobListingItem]
    var totalCount: Int
    var displayedCount: Int
}

struct AIInquiryStateMemory: Codable {
    let memoryType: String
    var sessionId: String
    var updatedAt: Date
    var data: AIInquiryStateData
}

struct AIInquiryStateData: Codable {
    var currentIntent: String
    var requiredParams: [String]
    var collectedParams: [String: String]
    var missingParams: [String]
    var inquiryCount: Int
    var maxInquiryCount: Int
    var lastInquiry: String?
    var inquiryHistory: [AIInquiryHistoryItem]
}

struct AIInquiryHistoryItem: Codable {
    var asked: String
    var answered: String
}

// MARK: - Manager

final class AIMemoryManager {
    static let shared = AIMemoryManager()

    private let defaults: UserDefaults
    private let encoder = AIMemoryCodec.makeEncoder()
    private let decoder = AIMemoryCodec.makeDecoder()
    private let volatileMemoryLock = NSLock()
    private var volatileBackendMemory: [AIMemoryKey: Data] = [:]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var userProfile: AIUserProfileMemory? {
        get { getMemory(key: .userProfile) }
        set { setMemory(key: .userProfile, value: newValue) }
    }

    var aiPreferences: AIPreferencesMemory? {
        get { getMemory(key: .aiPreferences) }
        set { setMemory(key: .aiPreferences, value: newValue) }
    }

    var behaviorPatterns: AIBehaviorPatternsMemory? {
        get { getMemory(key: .behaviorPatterns) }
        set { setMemory(key: .behaviorPatterns, value: newValue) }
    }

    var recentSearches: AIRecentSearchesMemory? {
        get { getMemory(key: .recentSearches) }
        set { setMemory(key: .recentSearches, value: newValue) }
    }

    var conversationSummaries: AIConversationSummariesMemory? {
        get { getMemory(key: .conversationSummaries) }
        set { setMemory(key: .conversationSummaries, value: newValue) }
    }

    var recentResumes: AIRecentResumesMemory? {
        get { getMemory(key: .recentResumes) }
        set { setMemory(key: .recentResumes, value: newValue) }
    }

    var mentionedInfo: AIMentionedInfoMemory? {
        get { getMemory(key: .mentionedInfo) }
        set { setMemory(key: .mentionedInfo, value: newValue) }
    }

    var sessionMessages: AISessionMessagesMemory? {
        get { getMemory(key: .sessionMessages) }
        set { setMemory(key: .sessionMessages, value: newValue) }
    }

    var currentSearchResults: AICurrentSearchResultsMemory? {
        get { getMemory(key: .currentSearchResults) }
        set { setMemory(key: .currentSearchResults, value: newValue) }
    }

    var inquiryState: AIInquiryStateMemory? {
        get { getMemory(key: .inquiryState) }
        set { setMemory(key: .inquiryState, value: newValue) }
    }

    func authority(for key: AIMemoryKey) -> AIMemoryAuthority {
        AIMemoryBoundaryPolicy.authority(for: key)
    }

    func isBackendAuthoritative(_ key: AIMemoryKey) -> Bool {
        authority(for: key) == .backendAuthoritative
    }

    func isLocalSessionCache(_ key: AIMemoryKey) -> Bool {
        authority(for: key) == .localSessionCache
    }

    var backendAuthoritativeMemoryKeys: [String] {
        AIMemoryBoundaryPolicy.backendAuthoritativeKeys.map(\.rawValue).sorted()
    }

    var localSessionCacheMemoryKeys: [String] {
        AIMemoryBoundaryPolicy.localSessionCacheKeys.map(\.rawValue).sorted()
    }

    func clearAllMemories() {
        volatileMemoryLock.lock()
        volatileBackendMemory.removeAll()
        volatileMemoryLock.unlock()
        AIMemoryKey.allCases.forEach { defaults.removeObject(forKey: $0.rawValue) }
    }

    func clearBackendAuthoritativeLocalMirrors() {
        volatileMemoryLock.lock()
        AIMemoryBoundaryPolicy.backendAuthoritativeKeys.forEach { volatileBackendMemory.removeValue(forKey: $0) }
        volatileMemoryLock.unlock()
        AIMemoryBoundaryPolicy.backendAuthoritativeKeys.forEach { defaults.removeObject(forKey: $0.rawValue) }
    }

    func clearShortTermMemories() {
        defaults.removeObject(forKey: AIMemoryKey.sessionMessages.rawValue)
        defaults.removeObject(forKey: AIMemoryKey.currentSearchResults.rawValue)
        defaults.removeObject(forKey: AIMemoryKey.inquiryState.rawValue)
    }

    func cleanupExpiredMemories(now: Date = Date()) {
        if var searches = recentSearches {
            searches.data.searches.removeAll { now.timeIntervalSince($0.timestamp) > TimeInterval(searches.data.retentionDays * 24 * 60 * 60) }
            recentSearches = searches
        }

        if var summaries = conversationSummaries {
            summaries.data.summaries.removeAll { now.timeIntervalSince($0.timestamp) > TimeInterval(summaries.data.retentionDays * 24 * 60 * 60) }
            conversationSummaries = summaries
        }

        if var resumes = recentResumes {
            resumes.data.resumes.removeAll { now.timeIntervalSince($0.uploadTime) > TimeInterval(resumes.data.retentionDays * 24 * 60 * 60) }
            recentResumes = resumes
        }

        if var mentions = mentionedInfo {
            let ttl = TimeInterval(mentions.data.retentionDays * 24 * 60 * 60)
            mentions.data.mentionedPositions.removeAll { now.timeIntervalSince($0.lastMentioned) > ttl }
            mentions.data.mentionedCities.removeAll { now.timeIntervalSince($0.lastMentioned) > ttl }
            mentions.data.mentionedCompanies.removeAll { now.timeIntervalSince($0.lastMentioned) > ttl }
            mentions.data.mentionedSkills.removeAll { now.timeIntervalSince($0.lastMentioned) > ttl }
            mentionedInfo = mentions
        }
    }

    func updateUserProfile(jobIntention: JobIntention?, jobs: [Job], interviews: [Interview], resumes: [Resume]) {
        let stage = AIJobSearchStage.infer(
            jobIntention: jobIntention,
            jobs: jobs,
            interviews: interviews,
            resumes: resumes
        )
        let applications = jobs.filter { $0.status != .wishlist }.count
        let offers = jobs.filter { $0.status == .offer }.count

        let remoteAcceptable = jobIntention?.workCities.contains("远程") == true
        let city = jobIntention?.workCities.first(where: { !$0.isEmpty && $0 != "远程" })
        let completeness = [
            jobIntention?.position.isEmpty == false,
            city != nil,
            jobIntention?.salaryRange.min ?? 0 > 0 || jobIntention?.salaryRange.max ?? 0 > 0,
            !(jobIntention?.industries.isEmpty ?? true)
        ].filter { $0 }.count * 25

        let payload = AIUserProfileMemory(
            memoryType: "user_profile",
            version: "1.0",
            updatedAt: Date(),
            data: AIUserProfileMemoryData(
                userStage: stage.rawValue,
                jobIntent: jobIntention.map {
                    AIJobIntentMemoryData(
                        position: $0.position.isEmpty ? nil : $0.position,
                        city: city,
                        salaryMin: $0.salaryRange.min > 0 ? $0.salaryRange.min : nil,
                        salaryMax: $0.salaryRange.max > 0 ? $0.salaryRange.max : nil,
                        workType: $0.jobType.displayName,
                        remoteAcceptable: remoteAcceptable,
                        updatedAt: $0.updatedAt
                    )
                },
                profileSummary: AIProfileSummaryMemoryData(
                    completeness: completeness,
                    experienceYears: nil,
                    educationLevel: jobIntention?.education.displayName,
                    topSkills: [],
                    updatedAt: Date()
                ),
                stats: AIUserStatsMemoryData(
                    totalApplications: applications,
                    totalInterviews: interviews.count,
                    totalOffers: offers,
                    lastUpdated: Date()
                )
            )
        )

        userProfile = payload
        if let workType = payload.data.jobIntent?.workType {
            addPreferredJobType(workType)
        }
    }

    func updatePreferredPersona(_ persona: AIPersonaType) {
        var memory = aiPreferences ?? AIPreferencesMemory(
            memoryType: "ai_preferences",
            version: "1.0",
            updatedAt: Date(),
            data: AIPreferencesMemoryData(
                responseStyle: nil,
                preferredPersona: persona.rawValue,
                notificationFrequency: nil,
                autoSuggestionsEnabled: true,
                languagePreference: "中文"
            )
        )
        memory.updatedAt = Date()
        memory.data.preferredPersona = persona.rawValue
        aiPreferences = memory
    }

    func recordFeatureUsage(_ feature: String) {
        var memory = behaviorPatterns ?? AIBehaviorPatternsMemory(
            memoryType: "behavior_patterns",
            version: "1.0",
            updatedAt: Date(),
            data: AIBehaviorPatternsMemoryData(
                commonSearchTimes: [],
                commonSearchDays: [],
                mostUsedFeatures: [],
                typicalSessionDurationMinutes: nil,
                preferredJobTypes: [],
                preferredCompanySizes: []
            )
        )
        memory.updatedAt = Date()

        if let index = memory.data.mostUsedFeatures.firstIndex(where: { $0.feature == feature }) {
            memory.data.mostUsedFeatures[index].count += 1
        } else {
            memory.data.mostUsedFeatures.append(AIFeatureUsageMemoryData(feature: feature, count: 1))
        }
        memory.data.mostUsedFeatures.sort { $0.count > $1.count }
        memory.data.mostUsedFeatures = Array(memory.data.mostUsedFeatures.prefix(10))

        if feature == "search_jobs" {
            let formatter = DateFormatter()
            formatter.dateFormat = "HH:mm"
            let timeString = formatter.string(from: Date())
            let weekdayFormatter = DateFormatter()
            weekdayFormatter.locale = Locale(identifier: "zh_CN")
            weekdayFormatter.dateFormat = "EEEE"
            let dayString = weekdayFormatter.string(from: Date())
            appendUnique(value: timeString, into: &memory.data.commonSearchTimes, maxCount: 10)
            appendUnique(value: dayString, into: &memory.data.commonSearchDays, maxCount: 7)
        }

        behaviorPatterns = memory
    }

    func recordSearch(query: String, filter: JobSearchFilter, results: [JobListingItem], displayedCount: Int, sessionId: UUID?) {
        var memory = recentSearches ?? AIRecentSearchesMemory(
            memoryType: "recent_searches",
            version: "1.0",
            updatedAt: Date(),
            data: AIRecentSearchesMemoryData(searches: [], maxCount: 20, retentionDays: 7)
        )
        let item = AIRecentSearchItem(
            id: "search_\(UUID().uuidString)",
            query: query,
            filters: AIRecentSearchFilterData(
                city: filter.city,
                salaryMin: filter.salaryMin,
                salaryMax: filter.salaryMax,
                workType: nil,
                remote: filter.isRemote,
                keyword: filter.keyword.isEmpty ? nil : filter.keyword
            ),
            resultCount: results.count,
            timestamp: Date()
        )
        memory.updatedAt = Date()
        memory.data.searches.insert(item, at: 0)
        memory.data.searches = Array(memory.data.searches.prefix(memory.data.maxCount))
        recentSearches = memory

        if let sessionId {
            currentSearchResults = AICurrentSearchResultsMemory(
                memoryType: "current_search_results",
                sessionId: sessionId.uuidString,
                updatedAt: Date(),
                data: AICurrentSearchResultsData(
                    query: query,
                    results: results,
                    totalCount: results.count,
                    displayedCount: displayedCount
                )
            )
        }

        recordFeatureUsage("search_jobs")
    }

    func restoreCurrentSearchResults(for sessionId: UUID?) -> [JobListingItem] {
        guard let sessionId,
              let currentSearchResults,
              currentSearchResults.sessionId == sessionId.uuidString else {
            return []
        }
        return currentSearchResults.data.results
    }

    func setInquiryState(sessionId: UUID?, intent: String, requiredParams: [String], collectedParams: [String: String], missingParams: [String], lastInquiry: String?, appendHistory historyItem: AIInquiryHistoryItem? = nil) {
        guard let sessionId else { return }
        var history = inquiryState?.sessionId == sessionId.uuidString ? (inquiryState?.data.inquiryHistory ?? []) : []
        if let historyItem {
            history.append(historyItem)
            history = Array(history.suffix(10))
        }
        let count = (inquiryState?.sessionId == sessionId.uuidString ? inquiryState?.data.inquiryCount : 0) ?? 0
        inquiryState = AIInquiryStateMemory(
            memoryType: "inquiry_state",
            sessionId: sessionId.uuidString,
            updatedAt: Date(),
            data: AIInquiryStateData(
                currentIntent: intent,
                requiredParams: requiredParams,
                collectedParams: collectedParams,
                missingParams: missingParams,
                inquiryCount: historyItem == nil ? count : count + 1,
                maxInquiryCount: 3,
                lastInquiry: lastInquiry,
                inquiryHistory: history
            )
        )
    }

    func clearInquiryState() {
        inquiryState = nil
    }

    func storeSessionMessages(sessionId: UUID?, messages: [ChatMessage], currentIntent: String? = nil, collectedParams: [String: String] = [:], missingParams: [String] = []) {
        guard let sessionId else { return }
        let mapped = messages.suffix(50).map {
            AISessionMessageItem(
                id: $0.id.uuidString,
                role: $0.role.rawValue,
                content: $0.content,
                intent: $0.sceneType?.rawValue,
                missingParams: nil,
                extractedInfo: nil,
                timestamp: $0.timestamp
            )
        }
        sessionMessages = AISessionMessagesMemory(
            memoryType: "session_messages",
            sessionId: sessionId.uuidString,
            createdAt: messages.first?.timestamp ?? Date(),
            data: AISessionMessagesData(
                messages: mapped,
                maxCount: 50,
                context: AISessionContextData(
                    currentIntent: currentIntent,
                    collectedParams: collectedParams,
                    missingParams: missingParams
                )
            )
        )
    }

    func clearSessionMemories() {
        clearShortTermMemories()
    }

    func recordResumeUsage(_ resume: Resume, usageType: String) {
        var memory = recentResumes ?? AIRecentResumesMemory(
            memoryType: "recent_resumes",
            version: "1.0",
            updatedAt: Date(),
            data: AIRecentResumesMemoryData(resumes: [], maxCount: 10, retentionDays: 30)
        )
        memory.updatedAt = Date()

        if let index = memory.data.resumes.firstIndex(where: { $0.resumeId == resume.id }) {
            memory.data.resumes[index].fileName = resume.name
            memory.data.resumes[index].lastUsedFor = usageType
            memory.data.resumes[index].isDefault = resume.isDefault
            if usageType == "优化" {
                memory.data.resumes[index].optimizationCount += 1
            }
            memory.data.resumes[index].uploadTime = resume.lastUpdated
            let item = memory.data.resumes.remove(at: index)
            memory.data.resumes.insert(item, at: 0)
        } else {
            memory.data.resumes.insert(
                AIRecentResumeItem(
                    resumeId: resume.id,
                    fileName: resume.name,
                    uploadTime: resume.lastUpdated,
                    lastUsedFor: usageType,
                    optimizationCount: usageType == "优化" ? 1 : 0,
                    isDefault: resume.isDefault
                ),
                at: 0
            )
        }

        memory.data.resumes = Array(memory.data.resumes.prefix(memory.data.maxCount))
        recentResumes = memory
    }

    func recordMentionedPosition(_ position: String) {
        guard !position.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        updateMentionedInfo(category: \AIMentionedInfoMemoryData.mentionedPositions, value: position)
    }

    func recordMentionedCity(_ city: String) {
        guard !city.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        updateMentionedInfo(category: \AIMentionedInfoMemoryData.mentionedCities, value: city)
    }

    func latestMentionedPosition() -> String? {
        mentionedInfo?.data.mentionedPositions.sorted { $0.lastMentioned > $1.lastMentioned }.first?.value
    }

    func latestMentionedCity() -> String? {
        mentionedInfo?.data.mentionedCities.sorted { $0.lastMentioned > $1.lastMentioned }.first?.value
    }

    func latestRecentSearch() -> AIRecentSearchItem? {
        recentSearches?.data.searches.sorted { $0.timestamp > $1.timestamp }.first
    }

    private func updateMentionedInfo(category: WritableKeyPath<AIMentionedInfoMemoryData, [AIMentionedCounter]>, value: String) {
        var memory = mentionedInfo ?? AIMentionedInfoMemory(
            memoryType: "mentioned_info",
            version: "1.0",
            updatedAt: Date(),
            data: AIMentionedInfoMemoryData(
                mentionedPositions: [],
                mentionedCities: [],
                mentionedCompanies: [],
                mentionedSkills: [],
                maxCountPerCategory: 20,
                retentionDays: 14
            )
        )
        memory.updatedAt = Date()
        var list = memory.data[keyPath: category]
        if let index = list.firstIndex(where: { $0.value == value }) {
            list[index].count += 1
            list[index].lastMentioned = Date()
        } else {
            list.append(AIMentionedCounter(value: value, count: 1, lastMentioned: Date()))
        }
        list.sort { $0.lastMentioned > $1.lastMentioned }
        list = Array(list.prefix(memory.data.maxCountPerCategory))
        memory.data[keyPath: category] = list
        mentionedInfo = memory
    }

    private func addPreferredJobType(_ jobType: String) {
        var memory = behaviorPatterns ?? AIBehaviorPatternsMemory(
            memoryType: "behavior_patterns",
            version: "1.0",
            updatedAt: Date(),
            data: AIBehaviorPatternsMemoryData(
                commonSearchTimes: [],
                commonSearchDays: [],
                mostUsedFeatures: [],
                typicalSessionDurationMinutes: nil,
                preferredJobTypes: [],
                preferredCompanySizes: []
            )
        )
        appendUnique(value: jobType, into: &memory.data.preferredJobTypes, maxCount: 10)
        behaviorPatterns = memory
    }

    private func appendUnique(value: String, into list: inout [String], maxCount: Int) {
        list.removeAll { $0 == value }
        list.insert(value, at: 0)
        list = Array(list.prefix(maxCount))
    }

    private func getMemory<T: Codable>(key: AIMemoryKey) -> T? {
        if AIMemoryBoundaryPolicy.authority(for: key) == .backendAuthoritative {
            volatileMemoryLock.lock()
            let volatileData = volatileBackendMemory[key]
            volatileMemoryLock.unlock()
            if let volatileData {
                return try? decoder.decode(T.self, from: volatileData)
            }
        }
        guard let data = defaults.data(forKey: key.rawValue) else { return nil }
        return try? decoder.decode(T.self, from: data)
    }

    private func setMemory<T: Codable>(key: AIMemoryKey, value: T?) {
        if AIMemoryBoundaryPolicy.authority(for: key) == .backendAuthoritative {
            volatileMemoryLock.lock()
            if let value, let data = try? encoder.encode(value) {
                volatileBackendMemory[key] = data
            } else {
                volatileBackendMemory.removeValue(forKey: key)
            }
            volatileMemoryLock.unlock()
            defaults.removeObject(forKey: key.rawValue)
            return
        }
        if let value, let data = try? encoder.encode(value) {
            defaults.set(data, forKey: key.rawValue)
        } else {
            defaults.removeObject(forKey: key.rawValue)
        }
    }
}

private enum AIMemoryCodec {
    static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
