//
//  AIThemeConfig.swift
//  JobPal
//
//  AI Persona Theme Configuration
//  Defines visual styles for each AI personality
//

import SwiftUI

// MARK: - Bubble Style

enum AIBubbleStyle {
    case standard      // 标准圆角
    case soft          // 柔和大圆角（甜心萌妹）
    case sharp         // 硬朗边框（霸道总裁、古风）
    case elegant       // 优雅简洁（咨询顾问）
    case playful       // 超圆角可爱（年下小奶狗）
    case classical     // 古典卷轴风（太监、侍从）
    
    var cornerRadius: CGFloat {
        switch self {
        case .standard: return 16
        case .soft: return 22
        case .sharp: return 10
        case .elegant: return 14
        case .playful: return 24
        case .classical: return 12
        }
    }
    
    var borderWidth: CGFloat {
        switch self {
        case .sharp, .classical: return 1
        default: return 0
        }
    }
    
    var shadowRadius: CGFloat {
        switch self {
        case .soft, .playful: return 6
        case .standard: return 4
        default: return 2
        }
    }
    
    var shadowOpacity: Double {
        switch self {
        case .soft, .playful: return 0.12
        case .standard: return 0.08
        default: return 0.05
        }
    }
}

// MARK: - Font Style

enum AIFontStyle {
    case regular       // 标准
    case light         // 纤细（高冷御姐、古风）
    case medium        // 中等（闺蜜姐姐）
    case bold          // 加粗（霸道总裁）
    case rounded       // 圆润（甜心萌妹、小奶狗）
    case elegant       // 优雅（咨询顾问）
    
    var weight: Font.Weight {
        switch self {
        case .regular: return .regular
        case .light: return .light
        case .medium: return .medium
        case .bold: return .semibold
        case .rounded: return .medium
        case .elegant: return .regular
        }
    }
    
    var design: Font.Design {
        switch self {
        case .rounded: return .rounded
        default: return .default
        }
    }
}

// MARK: - Button Style

enum AIButtonStyle {
    case standard      // 标准
    case soft          // 柔和
    case sharp         // 硬朗
    case gradient      // 渐变
    case outlined      // 描边
    
    var cornerRadius: CGFloat {
        switch self {
        case .standard: return 14
        case .soft: return 20
        case .sharp: return 8
        case .gradient: return 16
        case .outlined: return 12
        }
    }
}

// MARK: - Header Style

enum AIHeaderStyle {
    case solid         // 纯色
    case gradient      // 渐变
    case subtle        // 微妙纹理
    case elegant       // 优雅简洁
    case classical     // 古典风格
}

// MARK: - AI Theme Configuration

struct AIThemeConfig: Equatable {
    // MARK: - Colors
    let primaryColor: Color
    let accentColor: Color
    let headerBackgroundColor: Color
    let bubbleBackgroundColor: Color
    let bubbleBorderColor: Color
    
    // MARK: - Styles
    let bubbleStyle: AIBubbleStyle
    let fontStyle: AIFontStyle
    let buttonStyle: AIButtonStyle
    let headerStyle: AIHeaderStyle
    
    // MARK: - Icons & Badges
    let badgeIcon: String       // Emoji or SF Symbol
    let avatarGradientColors: [Color]
    
    // MARK: - Animation
    let transitionDuration: Double
    
    // MARK: - Computed Properties
    
    var headerGradient: LinearGradient {
        LinearGradient(
            colors: [primaryColor.opacity(0.15), primaryColor.opacity(0.05)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
    
    var avatarGradient: LinearGradient {
        LinearGradient(
            colors: avatarGradientColors,
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
    
    var bubbleShadow: Color {
        primaryColor.opacity(bubbleStyle.shadowOpacity)
    }
    
    /// 气泡内文字颜色 - 固定深色，确保在浅色气泡背景上始终可读（解决深色模式下看不清的问题）
    var bubbleTextColor: Color {
        Color(hex: "1C1C1E")
    }
    
    /// 气泡内次要文字颜色
    var bubbleSecondaryTextColor: Color {
        Color(hex: "666666")
    }
    
    var messageFont: Font {
        Font.system(size: 15, weight: fontStyle.weight, design: fontStyle.design)
    }
    
    var headerTitleFont: Font {
        Font.system(size: 15, weight: .semibold, design: fontStyle.design)
    }
    
    // MARK: - Equatable
    
    static func == (lhs: AIThemeConfig, rhs: AIThemeConfig) -> Bool {
        // Compare by primary color hex string for simplicity
        return lhs.badgeIcon == rhs.badgeIcon
    }
}

// MARK: - Theme Presets for Each Persona

extension AIThemeConfig {
    
    // MARK: 1️⃣ 高冷御姐 Ice Queen
    static let iceQueen = AIThemeConfig(
        primaryColor: Color(hex: "A9D6FF"),
        accentColor: Color(hex: "DDE4EA"),
        headerBackgroundColor: Color(hex: "F0F7FF"),
        bubbleBackgroundColor: Color.white.opacity(0.95),
        bubbleBorderColor: Color(hex: "A9D6FF").opacity(0.3),
        bubbleStyle: .standard,
        fontStyle: .light,
        buttonStyle: .standard,
        headerStyle: .subtle,
        badgeIcon: "❄️",
        avatarGradientColors: [Color(hex: "A9D6FF"), Color(hex: "7CB9E8")],
        transitionDuration: 0.4
    )
    
    // MARK: 2️⃣ 甜心萌妹 Sweet Girl
    static let sweetGirl = AIThemeConfig(
        primaryColor: Color(hex: "FFB7D5"),
        accentColor: Color(hex: "FFE7F0"),
        headerBackgroundColor: Color(hex: "FFF5F9"),
        bubbleBackgroundColor: Color(hex: "FFF0F6").opacity(0.9),
        bubbleBorderColor: Color.clear,
        bubbleStyle: .soft,
        fontStyle: .rounded,
        buttonStyle: .soft,
        headerStyle: .gradient,
        badgeIcon: "💗",
        avatarGradientColors: [Color(hex: "FFB7D5"), Color(hex: "FF8AC4")],
        transitionDuration: 0.35
    )
    
    // MARK: 3️⃣ 太监模式 Eunuch Mode
    static let eunuchMode = AIThemeConfig(
        primaryColor: Color(hex: "E7C45A"),
        accentColor: Color(hex: "2F3A56"),
        headerBackgroundColor: Color(hex: "2F3A56").opacity(0.08),
        bubbleBackgroundColor: Color(hex: "FFFDF5"),
        bubbleBorderColor: Color(hex: "E7C45A").opacity(0.4),
        bubbleStyle: .classical,
        fontStyle: .light,
        buttonStyle: .outlined,
        headerStyle: .classical,
        badgeIcon: "👑",
        avatarGradientColors: [Color(hex: "E7C45A"), Color(hex: "C9A227")],
        transitionDuration: 0.45
    )
    
    // MARK: 4️⃣ 闺蜜姐姐 Bestie Big Sis
    static let bestieBigSis = AIThemeConfig(
        primaryColor: Color(hex: "FFC48C"),
        accentColor: Color(hex: "FFF4E1"),
        headerBackgroundColor: Color(hex: "FFFAF3"),
        bubbleBackgroundColor: Color(hex: "FFF8F0"),
        bubbleBorderColor: Color.clear,
        bubbleStyle: .soft,
        fontStyle: .medium,
        buttonStyle: .soft,
        headerStyle: .gradient,
        badgeIcon: "🌼",
        avatarGradientColors: [Color(hex: "FFC48C"), Color(hex: "FFAA5C")],
        transitionDuration: 0.35
    )
    
    // MARK: 5️⃣ 霸道总裁 CEO Alpha
    static let ceoAlpha = AIThemeConfig(
        primaryColor: Color(hex: "1C1C1E"),
        accentColor: Color(hex: "C8C8C8"),
        headerBackgroundColor: Color(hex: "1C1C1E").opacity(0.05),
        bubbleBackgroundColor: Color(hex: "F5F5F7"),
        bubbleBorderColor: Color(hex: "C8C8C8").opacity(0.3),
        bubbleStyle: .sharp,
        fontStyle: .bold,
        buttonStyle: .sharp,
        headerStyle: .elegant,
        badgeIcon: "💼",
        avatarGradientColors: [Color(hex: "3A3A3C"), Color(hex: "1C1C1E")],
        transitionDuration: 0.3
    )
    
    // MARK: 6️⃣ 年下小奶狗 Younger Puppy
    static let youngerPuppy = AIThemeConfig(
        primaryColor: Color(hex: "C9B6FF"),
        accentColor: Color(hex: "F7F3FF"),
        headerBackgroundColor: Color(hex: "FAF8FF"),
        bubbleBackgroundColor: Color(hex: "F5F0FF"),
        bubbleBorderColor: Color.clear,
        bubbleStyle: .playful,
        fontStyle: .rounded,
        buttonStyle: .soft,
        headerStyle: .gradient,
        badgeIcon: "🐾",
        avatarGradientColors: [Color(hex: "C9B6FF"), Color(hex: "A78BFA")],
        transitionDuration: 0.35
    )
    
    // MARK: 7️⃣ 陛下侍从 Royal Servant
    static let royalServant = AIThemeConfig(
        primaryColor: Color(hex: "D1A954"),
        accentColor: Color(hex: "7CA8A1"),
        headerBackgroundColor: Color(hex: "F9F6F0"),
        bubbleBackgroundColor: Color(hex: "FDFBF7"),
        bubbleBorderColor: Color(hex: "D1A954").opacity(0.3),
        bubbleStyle: .classical,
        fontStyle: .light,
        buttonStyle: .outlined,
        headerStyle: .classical,
        badgeIcon: "🎖️",
        avatarGradientColors: [Color(hex: "D1A954"), Color(hex: "A8863F")],
        transitionDuration: 0.45
    )
    
    // MARK: 8️⃣ 咨询顾问 Consultant Pro
    static let consultantPro = AIThemeConfig(
        primaryColor: Color(hex: "4A90E2"),
        accentColor: Color(hex: "E7EEF4"),
        headerBackgroundColor: Color(hex: "F5F8FC"),
        bubbleBackgroundColor: Color(hex: "F8FAFC"),
        bubbleBorderColor: Color.clear,
        bubbleStyle: .elegant,
        fontStyle: .elegant,
        buttonStyle: .standard,
        headerStyle: .elegant,
        badgeIcon: "📊",
        avatarGradientColors: [Color(hex: "4A90E2"), Color(hex: "357ABD")],
        transitionDuration: 0.35
    )
}

// MARK: - Theme Environment Key

struct AIThemeKey: EnvironmentKey {
    static let defaultValue: AIThemeConfig = .consultantPro
}

extension EnvironmentValues {
    var aiTheme: AIThemeConfig {
        get { self[AIThemeKey.self] }
        set { self[AIThemeKey.self] = newValue }
    }
}

extension View {
    func aiTheme(_ theme: AIThemeConfig) -> some View {
        environment(\.aiTheme, theme)
    }
}
