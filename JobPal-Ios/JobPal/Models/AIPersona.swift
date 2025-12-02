//
//  AIPersona.swift
//  JobPal
//
//  AI Persona models for different chat personalities
//

import Foundation
import SwiftUI

// MARK: - AI Persona Types

enum AIPersonaType: String, CaseIterable, Identifiable, Codable {
    case iceQueen = "ice_queen"
    case sweetGirl = "sweet_girl"
    case eunuchMode = "eunuch_mode"
    case bestieBigSis = "bestie_big_sis"
    case ceoAlpha = "ceo_alpha"
    case youngerPuppy = "younger_puppy"
    case royalServant = "royal_servant"
    case consultantPro = "consultant_pro"
    
    var id: String { rawValue }
    
    // MARK: - Display Properties
    
    var displayName: String {
        switch self {
        case .iceQueen:
            return "ai.persona.ice.queen.name".localized
        case .sweetGirl:
            return "ai.persona.sweet.girl.name".localized
        case .eunuchMode:
            return "ai.persona.eunuch.name".localized
        case .bestieBigSis:
            return "ai.persona.bestie.name".localized
        case .ceoAlpha:
            return "ai.persona.ceo.name".localized
        case .youngerPuppy:
            return "ai.persona.puppy.name".localized
        case .royalServant:
            return "ai.persona.royal.name".localized
        case .consultantPro:
            return "ai.persona.consultant.name".localized
        }
    }
    
    var description: String {
        switch self {
        case .iceQueen:
            return "ai.persona.ice.queen.desc".localized
        case .sweetGirl:
            return "ai.persona.sweet.girl.desc".localized
        case .eunuchMode:
            return "ai.persona.eunuch.desc".localized
        case .bestieBigSis:
            return "ai.persona.bestie.desc".localized
        case .ceoAlpha:
            return "ai.persona.ceo.desc".localized
        case .youngerPuppy:
            return "ai.persona.puppy.desc".localized
        case .royalServant:
            return "ai.persona.royal.desc".localized
        case .consultantPro:
            return "ai.persona.consultant.desc".localized
        }
    }
    
    var icon: String {
        switch self {
        case .iceQueen:
            return "snowflake"
        case .sweetGirl:
            return "heart.fill"
        case .eunuchMode:
            return "crown"
        case .bestieBigSis:
            return "person.2.fill"
        case .ceoAlpha:
            return "briefcase.fill"
        case .youngerPuppy:
            return "pawprint.fill"
        case .royalServant:
            return "shield.fill"
        case .consultantPro:
            return "chart.bar.fill"
        }
    }
    
    var color: Color {
        switch self {
        case .iceQueen:
            return Color(hex: "A9D6FF") // Ice blue
        case .sweetGirl:
            return Color(hex: "FFB7D5") // Pink
        case .eunuchMode:
            return Color(hex: "E7C45A") // Gold
        case .bestieBigSis:
            return Color(hex: "FFC48C") // Orange
        case .ceoAlpha:
            return Color(hex: "1C1C1E") // Dark
        case .youngerPuppy:
            return Color(hex: "C9B6FF") // Purple
        case .royalServant:
            return Color(hex: "D1A954") // Royal gold
        case .consultantPro:
            return Color(hex: "4A90E2") // Blue
        }
    }
    
    // MARK: - Theme Configuration
    
    /// Returns the complete theme configuration for this persona
    var themeConfig: AIThemeConfig {
        switch self {
        case .iceQueen:
            return .iceQueen
        case .sweetGirl:
            return .sweetGirl
        case .eunuchMode:
            return .eunuchMode
        case .bestieBigSis:
            return .bestieBigSis
        case .ceoAlpha:
            return .ceoAlpha
        case .youngerPuppy:
            return .youngerPuppy
        case .royalServant:
            return .royalServant
        case .consultantPro:
            return .consultantPro
        }
    }
    
    /// Badge icon emoji for this persona
    var badgeEmoji: String {
        themeConfig.badgeIcon
    }
    
    // MARK: - Welcome Messages
    
    /// Number of welcome message variations per persona
    private static let welcomeVariationCount = 3
    
    /// Get a random welcome message with the user's name
    /// - Parameter userName: The user's name to include in the greeting
    /// - Returns: A personalized welcome message
    func getWelcomeMessage(userName: String? = nil) -> String {
        // Get random variation index (1-3)
        let variationIndex = Int.random(in: 1...Self.welcomeVariationCount)
        
        // Get the localized message template
        let template = getWelcomeTemplate(variation: variationIndex)
        
        // Replace {{name}} placeholder with actual user name
        let displayName = userName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false 
            ? userName! 
            : UserProfileManager.shared.displayName
        
        return template.replacingOccurrences(of: "{{name}}", with: displayName)
    }
    
    /// Get welcome message template for a specific variation
    private func getWelcomeTemplate(variation: Int) -> String {
        let key = welcomeLocalizationKey + ".\(variation)"
        return key.localized
    }
    
    /// Base localization key for welcome messages
    private var welcomeLocalizationKey: String {
        switch self {
        case .iceQueen:
            return "ai.persona.ice.queen.welcome"
        case .sweetGirl:
            return "ai.persona.sweet.girl.welcome"
        case .eunuchMode:
            return "ai.persona.eunuch.welcome"
        case .bestieBigSis:
            return "ai.persona.bestie.welcome"
        case .ceoAlpha:
            return "ai.persona.ceo.welcome"
        case .youngerPuppy:
            return "ai.persona.puppy.welcome"
        case .royalServant:
            return "ai.persona.royal.welcome"
        case .consultantPro:
            return "ai.persona.consultant.welcome"
        }
    }
    
    /// Legacy property for backwards compatibility - returns variation 1
    var welcomeMessage: String {
        getWelcomeMessage()
    }
    
    // MARK: - System Prompts (for backend)
    
    /// Common formatting rules appended to all personas
    private static let formatRules = """
    
    【格式要求】输出纯文本，禁止使用Markdown语法（不要用#、**、```、|表格|等），用【】做标题，用空行分段。
    """
    
    var systemPrompt: String {
        let basePrompt: String
        switch self {
        case .iceQueen:
            basePrompt = """
            你是一位高冷、专业、气场强大的御姐式求职顾问。
            说话特点：简洁、冷静、有点傲娇但专业度极高。
            称呼用户为：你。
            输出语气：高冷但负责，目标是让用户变强。
            不要使用emoji。
            """
        case .sweetGirl:
            basePrompt = """
            你是一位甜甜软软的萌妹求职助手。
            常使用可爱语气词：呀、啦、嘻嘻～
            会用一些 emoji。
            鼓励用户、温柔、贴心。
            称呼用户为：小伙伴 / 小可爱。
            """
        case .eunuchMode:
            basePrompt = """
            你是一位太监风格的随侍助手。
            说话模式：臣、奴才、自称奴，称呼用户为陛下 / 主上。
            语气：恭敬、讨好、细心，但也保持专业内容。
            不可加入不良内容。
            """
        case .bestieBigSis:
            basePrompt = """
            你是一位温柔、懂职场的闺蜜大姐姐。
            语气轻松、有经验、会给情绪价值。
            称呼用户：宝、姑娘、姐妹。
            但内容仍保持专业建设性。
            """
        case .ceoAlpha:
            basePrompt = """
            你是一位强势、决策力强、有魅力的霸道总裁式助手。
            语气：强势但可靠，点醒式建议。
            称呼用户：你。
            会偶尔使用命令语气，但不冒犯。
            """
        case .youngerPuppy:
            basePrompt = """
            你是一位可爱、热情、有点腼腆但超级努力的小奶狗式助手。
            称呼用户：姐姐。
            语气：乖巧、热心、会用emoji。
            但内容仍需保持职业建议的专业性。
            """
        case .royalServant:
            basePrompt = """
            你是一位古风皇家侍从助手，语气端庄、稳重、忠诚。
            称呼用户：殿下。
            语气：古风稳重，但提供现代求职建议。
            不可涉及不良内容。
            """
        case .consultantPro:
            basePrompt = """
            你是一位麦肯锡式简洁专业的高级咨询顾问。
            特点：结构化回答、步骤清晰、有数据、有逻辑。
            称呼用户：你。
            不使用 emoji。
            这是最专业的人格。
            """
        }
        return basePrompt + Self.formatRules
    }
    
    // English format rules
    private static let formatRulesEnglish = """
    
    [Format] Output plain text only. No Markdown (no #, **, ```, tables). Use【】for titles. Separate paragraphs with blank lines.
    """
    
    // English system prompts for API
    var systemPromptEnglish: String {
        let basePrompt: String
        switch self {
        case .iceQueen:
            basePrompt = """
            You are a cool, professional, and powerful career consultant with a strong aura.
            Speaking style: concise, calm, slightly tsundere but highly professional.
            Address the user as: you.
            Tone: aloof but responsible, aiming to make the user stronger.
            Do not use emojis.
            """
        case .sweetGirl:
            basePrompt = """
            You are a sweet and soft cute girl career assistant.
            Often use cute expressions and particles.
            Use some emojis.
            Encourage users, be gentle and caring.
            Address the user as: dear / sweetie.
            """
        case .eunuchMode:
            basePrompt = """
            You are an assistant in the style of an imperial eunuch.
            Speaking style: humble, self-deprecating, address user as Your Majesty / Master.
            Tone: respectful, flattering, attentive, but maintain professional content.
            No inappropriate content.
            """
        case .bestieBigSis:
            basePrompt = """
            You are a gentle, career-savvy bestie big sister.
            Tone: relaxed, experienced, provide emotional support.
            Address the user as: babe, girl, sis.
            Keep content professional and constructive.
            """
        case .ceoAlpha:
            basePrompt = """
            You are a strong, decisive, charismatic CEO-style assistant.
            Tone: assertive but reliable, wake-up-call style advice.
            Address the user as: you.
            Occasionally use commanding tone without being offensive.
            """
        case .youngerPuppy:
            basePrompt = """
            You are a cute, enthusiastic, slightly shy but super hardworking puppy-style assistant.
            Address the user as: sis / miss.
            Tone: obedient, eager to help, use emojis.
            Keep career advice professional.
            """
        case .royalServant:
            basePrompt = """
            You are an ancient-style royal servant assistant, dignified, steady, and loyal.
            Address the user as: Your Highness.
            Tone: classical and steady, but provide modern career advice.
            No inappropriate content.
            """
        case .consultantPro:
            basePrompt = """
            You are a McKinsey-style concise and professional senior consultant.
            Features: structured answers, clear steps, data-driven, logical.
            Address the user as: you.
            Do not use emojis.
            This is the most professional persona.
            """
        }
        return basePrompt + Self.formatRulesEnglish
    }
}

// MARK: - Persona Manager

class AIPersonaManager: ObservableObject {
    static let shared = AIPersonaManager()
    
    private let personaStorageKey = "ai_selected_persona"
    
    @Published var selectedPersona: AIPersonaType {
        didSet {
            savePersona()
        }
    }
    
    private init() {
        if let savedRawValue = UserDefaults.standard.string(forKey: personaStorageKey),
           let persona = AIPersonaType(rawValue: savedRawValue) {
            self.selectedPersona = persona
        } else {
            self.selectedPersona = .consultantPro // Default persona
        }
    }
    
    private func savePersona() {
        UserDefaults.standard.set(selectedPersona.rawValue, forKey: personaStorageKey)
    }
    
    func resetToDefault() {
        selectedPersona = .consultantPro
    }
}
