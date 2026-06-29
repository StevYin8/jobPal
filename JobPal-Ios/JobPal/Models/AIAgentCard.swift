import Foundation

enum AIAgentActionType: String, Codable {
    case searchJobs = "search_jobs"
    case saveJob = "save_job"
    case unsaveJob = "unsave_job"
    case applyJob = "apply_job"
    case addJobToDashboard = "add_job_to_dashboard"
    case optimizeResume = "optimize_resume"
    case parseResumeProfile = "parse_resume_profile"
    case chooseDirection = "choose_direction"
    case collectPreference = "collect_preference"
    case viewJobDetail = "view_job_detail"
    case submitForm = "submit_form"
    case compareOffers = "compare_offers"
    case viewRecommendations = "view_recommendations"
    case approveMemory = "approve_memory"
    case archiveMemory = "archive_memory"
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
    case offerComparison = "offer_comparison_card"
    case memoryUpdate = "memory_update_card"
}

enum AIAgentFormFieldType: String, Codable {
    case radio = "radio"
    case multiSelect = "multi_select"
    case text = "text"
    case slider = "slider"
}

struct AIAgentFormOption: Codable, Equatable, Identifiable {
    var id: String { value }
    var label: String
    var value: String
}

struct AIAgentFormField: Codable, Equatable, Identifiable {
    var id: UUID = UUID()
    var fieldId: String
    var fieldType: AIAgentFormFieldType
    var label: String
    var placeholder: String?
    var required: Bool = false
    var options: [AIAgentFormOption] = []
    var textValue: String?
    var selectedValue: String?
    var selectedValues: [String] = []
    var sliderValue: Double?
    var minValue: Double?
    var maxValue: Double?
    var step: Double?

    enum CodingKeys: String, CodingKey {
        case id
        case fieldId = "field_id"
        case fieldType = "field_type"
        case label
        case placeholder
        case required
        case options
        case textValue = "text_value"
        case selectedValue = "selected_value"
        case selectedValues = "selected_values"
        case sliderValue = "slider_value"
        case minValue = "min_value"
        case maxValue = "max_value"
        case step
    }

    init(
        id: UUID = UUID(),
        fieldId: String,
        fieldType: AIAgentFormFieldType,
        label: String,
        placeholder: String? = nil,
        required: Bool = false,
        options: [AIAgentFormOption] = [],
        textValue: String? = nil,
        selectedValue: String? = nil,
        selectedValues: [String] = [],
        sliderValue: Double? = nil,
        minValue: Double? = nil,
        maxValue: Double? = nil,
        step: Double? = nil
    ) {
        self.id = id
        self.fieldId = fieldId
        self.fieldType = fieldType
        self.label = label
        self.placeholder = placeholder
        self.required = required
        self.options = options
        self.textValue = textValue
        self.selectedValue = selectedValue
        self.selectedValues = selectedValues
        self.sliderValue = sliderValue
        self.minValue = minValue
        self.maxValue = maxValue
        self.step = step
    }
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
    var formFields: [AIAgentFormField]?

    init(
        id: UUID = UUID(),
        cardType: AIAgentCardType,
        title: String,
        subtitle: String? = nil,
        body: String? = nil,
        status: String? = nil,
        isCollapsed: Bool = false,
        buttons: [AIAgentCardButton] = [],
        formFields: [AIAgentFormField]? = nil
    ) {
        self.id = id
        self.cardType = cardType
        self.title = title
        self.subtitle = subtitle
        self.body = body
        self.status = status
        self.isCollapsed = isCollapsed
        self.buttons = buttons
        self.formFields = formFields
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
