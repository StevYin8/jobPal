import Foundation

enum AIAgentActionType: String, Codable {
    case searchJobs = "search_jobs"
    case saveJob = "save_job"
    case unsaveJob = "unsave_job"
    case addJobToDashboard = "add_job_to_dashboard"
    case optimizeResume = "optimize_resume"
    case parseResumeProfile = "parse_resume_profile"
    case collectPreference = "collect_preference"
    case viewJobDetail = "view_job_detail"
}

enum AIAgentCardType: String, Codable {
    case jobResult = "job_result_card"
    case form = "form_card"
    case resumeFile = "resume_file_card"
    case resumeResult = "resume_result_card"
    case suggestion = "suggestion_card"
    case progress = "progress_card"
    case interviewPrep = "interview_prep_card"
    case confirm = "confirm_card"
}

struct AIAgentAction: Codable, Equatable {
    var actionType: AIAgentActionType
    var cardType: AIAgentCardType
    var payload: [String: String]
    var confirmRequired: Bool
    var successCallback: String?
    var errorCallback: String?

    enum CodingKeys: String, CodingKey {
        case actionType = "action_type"
        case cardType = "card_type"
        case payload
        case confirmRequired = "confirm_required"
        case successCallback = "success_callback"
        case errorCallback = "error_callback"
    }

    private enum LegacyCodingKeys: String, CodingKey {
        case actionType
        case cardType
        case payload
        case confirmRequired
        case successCallback
        case errorCallback
    }

    init(
        actionType: AIAgentActionType,
        cardType: AIAgentCardType,
        payload: [String: String] = [:],
        confirmRequired: Bool = false,
        successCallback: String? = nil,
        errorCallback: String? = nil
    ) {
        self.actionType = actionType
        self.cardType = cardType
        self.payload = payload
        self.confirmRequired = confirmRequired
        self.successCallback = successCallback
        self.errorCallback = errorCallback
    }

    init(from decoder: Decoder) throws {
        if let container = try? decoder.container(keyedBy: CodingKeys.self),
           container.contains(.actionType) {
            actionType = try container.decode(AIAgentActionType.self, forKey: .actionType)
            cardType = try container.decode(AIAgentCardType.self, forKey: .cardType)
            payload = try container.decodeIfPresent([String: String].self, forKey: .payload) ?? [:]
            confirmRequired = try container.decodeIfPresent(Bool.self, forKey: .confirmRequired) ?? false
            successCallback = try container.decodeIfPresent(String.self, forKey: .successCallback)
            errorCallback = try container.decodeIfPresent(String.self, forKey: .errorCallback)
            return
        }

        let legacyContainer = try decoder.container(keyedBy: LegacyCodingKeys.self)
        actionType = try legacyContainer.decode(AIAgentActionType.self, forKey: .actionType)
        cardType = try legacyContainer.decode(AIAgentCardType.self, forKey: .cardType)
        payload = try legacyContainer.decodeIfPresent([String: String].self, forKey: .payload) ?? [:]
        confirmRequired = try legacyContainer.decodeIfPresent(Bool.self, forKey: .confirmRequired) ?? false
        successCallback = try legacyContainer.decodeIfPresent(String.self, forKey: .successCallback)
        errorCallback = try legacyContainer.decodeIfPresent(String.self, forKey: .errorCallback)
    }
}

struct AIAgentCardButton: Codable, Equatable, Identifiable {
    var id: UUID = UUID()
    var title: String
    var action: AIAgentAction
    var isDisabled: Bool = false

    init(id: UUID = UUID(), title: String, action: AIAgentAction, isDisabled: Bool = false) {
        self.id = id
        self.title = title
        self.action = action
        self.isDisabled = isDisabled
    }
}

struct AIAgentCard: Codable, Equatable, Identifiable {
    var id: UUID = UUID()
    var cardType: AIAgentCardType
    var title: String
    var subtitle: String?
    var body: String?
    var status: String?
    var isCollapsed: Bool = false
    var buttons: [AIAgentCardButton] = []

    init(
        id: UUID = UUID(),
        cardType: AIAgentCardType,
        title: String,
        subtitle: String? = nil,
        body: String? = nil,
        status: String? = nil,
        isCollapsed: Bool = false,
        buttons: [AIAgentCardButton] = []
    ) {
        self.id = id
        self.cardType = cardType
        self.title = title
        self.subtitle = subtitle
        self.body = body
        self.status = status
        self.isCollapsed = isCollapsed
        self.buttons = buttons
    }

    func consumed(status: String, collapsed: Bool = true) -> AIAgentCard {
        var copy = self
        copy.status = status
        copy.isCollapsed = collapsed
        copy.buttons = copy.buttons.map { button in
            var disabledButton = button
            disabledButton.isDisabled = true
            return disabledButton
        }
        return copy
    }

    func disablingActions(_ actionTypes: Set<AIAgentActionType>, status: String? = nil) -> AIAgentCard {
        var copy = self
        if let status {
            copy.status = status
        }
        copy.buttons = copy.buttons.map { button in
            guard actionTypes.contains(button.action.actionType) else { return button }
            var disabledButton = button
            disabledButton.isDisabled = true
            return disabledButton
        }
        return copy
    }
}
