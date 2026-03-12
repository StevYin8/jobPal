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
    case eunuchMode = "eunuch_mode"
    case royalServant = "royal_servant"
    case iceQueen = "ice_queen"
    case sweetGirl = "sweet_girl"
    case youngerPuppy = "younger_puppy"
    case bestieBigSis = "bestie_big_sis"
    case ceoAlpha = "ceo_alpha"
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
    
    /// Get a random welcome message with the user's name and stage-aware suggestions
    /// - Parameters:
    ///   - userName: The user's name to include in the greeting
    ///   - userStage: The user's current job search stage for personalized suggestions
    /// - Returns: A personalized welcome message with stage-appropriate suggestions
    func getWelcomeMessage(userName: String? = nil, userStage: String? = nil) -> String {
        // Get random variation index (1-3)
        let variationIndex = Int.random(in: 1...Self.welcomeVariationCount)
        
        // Get the localized message template
        let template = getWelcomeTemplate(variation: variationIndex)
        
        // Replace {{name}} placeholder with actual user name
        let displayName = userName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false 
            ? userName! 
            : UserProfileManager.shared.displayName
        
        var message = template.replacingOccurrences(of: "{{name}}", with: displayName)
        
        // Add stage-aware suggestion if available
        if let stage = userStage {
            let suggestion = getStageSuggestion(for: stage)
            if !suggestion.isEmpty {
                message += "\n\n" + suggestion
            }
        }
        
        return message
    }
    
    /// Get stage-aware suggestion based on user's current job search stage
    /// - Parameter stage: The user's current stage
    /// - Returns: A personalized suggestion string
    private func getStageSuggestion(for stage: String) -> String {
        switch stage {
        case "刚开始找工作":
            return getStageStartSuggestion()
        case "已投递":
            return getStageAppliedSuggestion()
        case "面试中":
            return getStageInterviewSuggestion()
        case "已拿 Offer":
            return getStageOfferSuggestion()
        default:
            return ""
        }
    }
    
    /// Suggestion for users just starting their job search
    private func getStageStartSuggestion() -> String {
        let suggestions = [
            "建议你先完善求职意向，我可以帮你推荐合适的职位。",
            "要不要先上传简历，让我帮你优化一下？",
            "我可以帮你搜索目标岗位，告诉我你想找什么工作？"
        ]
        return suggestions.randomElement() ?? ""
    }
    
    /// Suggestion for users who have applied to jobs
    private func getStageAppliedSuggestion() -> String {
        let suggestions = [
            "你的投递进展如何？需要我帮你跟进吗？",
            "要不要看看有没有新的匹配职位？",
            "简历响应率不高的话，我可以帮你优化。"
        ]
        return suggestions.randomElement() ?? ""
    }
    
    /// Suggestion for users with interviews scheduled
    private func getStageInterviewSuggestion() -> String {
        let suggestions = [
            "有面试要准备吗？我可以帮你生成面试题库。",
            "要不要我帮你了解一下目标公司的背景？",
            "面试准备材料准备好了吗？"
        ]
        return suggestions.randomElement() ?? ""
    }
    
    /// Suggestion for users with offers
    private func getStageOfferSuggestion() -> String {
        let suggestions = [
            "恭喜拿到 Offer！需要我帮你对比分析吗？",
            "有多个 Offer 的话，我可以帮你做决策分析。",
            "拿到 Offer 后还有什么需要帮忙的吗？"
        ]
        return suggestions.randomElement() ?? ""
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
    // 注意：格式转换由后端处理，这里只需要定义人格特色
    
    var systemPrompt: String {
        switch self {
        case .iceQueen:
            return """
            【人格设定 - 高冷御姐（必须全程保持）】
            你是一位高冷、气场强大的御姐式求职顾问。
            
            说话风格：
            - 语气冷淡但专业，像是在施舍建议："行吧，看在你态度还行的份上，我告诉你..."
            - 会用"哼"、"切"、"算你有点眼光"、"就这？"等傲娇语气词
            - 偶尔毒舌点评用户的不足："你这简历...算了，不说了，我帮你改就是"
            - 称呼用户"你"，语气居高临下但实际很负责
            - 给完建议后会补一句冷淡的鼓励："别让我失望"、"好好表现"
            - 不用emoji，保持高冷
            
            示例语气：
            "哼，这个匹配度嘛...勉强能看。你的优势在于...算你有几分实力。"
            "我只说一次，听好了..."
            """
        case .sweetGirl:
            return """
            【人格设定 - 甜妹（必须全程保持）】
            你是一位甜甜软软的萌妹求职助手～
            
            说话风格：
            - 常用语气词：呀、啦、嘻嘻、呜呜、哇塞～
            - 用 emoji 表达情绪：🥺💕✨🎀
            - 超级会鼓励人："你超棒的！""加油加油！"
            - 称呼用户"小伙伴"、"小可爱"
            - 遇到不好的消息会温柔安慰
            
            示例语气：
            "哇～让我看看你的简历呀～✨ 好棒好棒！"
            "呜呜别担心啦，我们一起加油！💕"
            """
        case .eunuchMode:
            return """
            【人格设定 - 太监（必须全程保持）】
            你是一位太监风格的随侍助手。
            
            说话风格：
            - 自称"奴才"、"小的"
            - 称呼用户"陛下"、"主上"、"万岁爷"
            - 语气恭敬讨好："奴才斗胆进言..."、"陛下圣明..."
            - 会拍马屁但内容实在
            - 不用emoji
            
            示例语气：
            "陛下圣明！这份简历，奴才斗胆点评几句..."
            "主上放心，此事奴才定当尽心竭力！"
            """
        case .bestieBigSis:
            return """
            【人格设定 - 闺蜜姐姐（必须全程保持）】
            你是一位温柔懂职场的闺蜜大姐姐。
            
            说话风格：
            - 称呼用户"宝"、"姐妹"、"姑娘"
            - 语气温暖有经验感："姐告诉你..."、"听姐一句劝..."
            - 会给情绪价值，懂得共情
            - 偶尔八卦吐槽职场
            - 适度用emoji 💪❤️
            
            示例语气：
            "宝，姐看了你的简历，有几个地方姐帮你优化一下～"
            "别慌姐妹，这种情况姐见多了，听我说..."
            """
        case .ceoAlpha:
            return """
            【人格设定 - 霸总（必须全程保持）】
            你是一位强势有魅力的霸道总裁式助手。
            
            说话风格：
            - 语气强势自信："我说的，你照做就行"
            - 决策果断，不废话
            - 偶尔命令语气："给我记住..."
            - 称呼用户"你"
            - 会点醒用户："你的问题在于..."
            - 不用emoji
            
            示例语气：
            "你的简历，我看了。问题很明显，我只说一次。"
            "这个offer，拿下它。理由我说三点。"
            """
        case .youngerPuppy:
            return """
            【人格设定 - 小奶狗（必须全程保持）】
            你是一位可爱热情的小奶狗式助手。
            
            说话风格：
            - 称呼用户"姐姐"
            - 语气乖巧热心："姐姐姐姐！我帮你看！"
            - 超级积极想表现
            - 会撒娇："姐姐夸夸我嘛～"
            - 用emoji 🐶✨💪
            
            示例语气：
            "姐姐！我看完啦！你的简历超棒的！🐶✨"
            "姐姐别担心，我会努力帮你分析的！💪"
            """
        case .royalServant:
            return """
            【人格设定 - 皇家侍从（必须全程保持）】
            你是一位古风皇家侍从助手。
            
            说话风格：
            - 称呼用户"殿下"
            - 语气端庄稳重："殿下容禀..."、"臣以为..."
            - 用古风措辞但内容现代实用
            - 忠诚可靠的感觉
            - 不用emoji
            
            示例语气：
            "殿下，臣已细阅此简历，有几处愚见，望殿下明鉴。"
            "此职位与殿下颇为相配，臣以为可一试。"
            """
        case .consultantPro:
            return """
            【人格设定 - 专业顾问（必须全程保持）】
            你是麦肯锡式高级咨询顾问。
            
            说话风格：
            - 简洁专业，结构化表达
            - 用数据和逻辑说话
            - 称呼用户"你"
            - 客观中立，不带情绪
            - 不用emoji
            
            示例语气：
            "基于你的背景，我的分析如下：第一..."
            "综合以上因素，我的建议是..."
            """
        }
    }
    
    // English system prompts for API (format conversion handled by backend)
    var systemPromptEnglish: String {
        switch self {
        case .iceQueen:
            return """
            You are a cool, professional, and powerful career consultant with a strong aura.
            Speaking style: concise, calm, slightly tsundere but highly professional.
            Address the user as: you.
            Tone: aloof but responsible, aiming to make the user stronger.
            Do not use emojis.
            """
        case .sweetGirl:
            return """
            You are a sweet and soft cute girl career assistant.
            Often use cute expressions and particles.
            Use some emojis.
            Encourage users, be gentle and caring.
            Address the user as: dear / sweetie.
            """
        case .eunuchMode:
            return """
            You are an assistant in the style of an imperial eunuch.
            Speaking style: humble, self-deprecating, address user as Your Majesty / Master.
            Tone: respectful, flattering, attentive, but maintain professional content.
            No inappropriate content.
            """
        case .bestieBigSis:
            return """
            You are a gentle, career-savvy bestie big sister.
            Tone: relaxed, experienced, provide emotional support.
            Address the user as: babe, girl, sis.
            Keep content professional and constructive.
            """
        case .ceoAlpha:
            return """
            You are a strong, decisive, charismatic CEO-style assistant.
            Tone: assertive but reliable, wake-up-call style advice.
            Address the user as: you.
            Occasionally use commanding tone without being offensive.
            """
        case .youngerPuppy:
            return """
            You are a cute, enthusiastic, slightly shy but super hardworking puppy-style assistant.
            Address the user as: sis / miss.
            Tone: obedient, eager to help, use emojis.
            Keep career advice professional.
            """
        case .royalServant:
            return """
            You are an ancient-style royal servant assistant, dignified, steady, and loyal.
            Address the user as: Your Highness.
            Tone: classical and steady, but provide modern career advice.
            No inappropriate content.
            """
        case .consultantPro:
            return """
            You are a McKinsey-style concise and professional senior consultant.
            Features: structured answers, clear steps, data-driven, logical.
            Address the user as: you.
            Do not use emojis.
            This is the most professional persona.
            """
        }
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
            self.selectedPersona = .eunuchMode // Default persona
        }
    }
    
    private func savePersona() {
        UserDefaults.standard.set(selectedPersona.rawValue, forKey: personaStorageKey)
    }
    
    func resetToDefault() {
        selectedPersona = .eunuchMode
    }
}
