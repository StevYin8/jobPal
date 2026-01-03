// AI 人格主题配置
// 定义每种人格的视觉样式

import { AIPersonaType } from './ChatMessage';

// 气泡样式枚举
export enum AIBubbleStyle {
  STANDARD = 'standard',      // 标准圆角
  SOFT = 'soft',              // 柔和大圆角（甜心萌妹）
  SHARP = 'sharp',            // 硬朗边框（霸道总裁、古风）
  ELEGANT = 'elegant',        // 优雅简洁（咨询顾问）
  PLAYFUL = 'playful',        // 超圆角可爱（年下小奶狗）
  CLASSICAL = 'classical'     // 古典卷轴风（太监、侍从）
}

// 字体样式枚举
export enum AIFontStyle {
  REGULAR = 'regular',
  LIGHT = 'light',
  MEDIUM = 'medium',
  BOLD = 'bold',
  ROUNDED = 'rounded',
  ELEGANT = 'elegant'
}

// AI 主题配置接口
export interface AIThemeConfig {
  // 颜色
  primaryColor: string;
  accentColor: string;
  headerBackgroundColor: string;
  bubbleBackgroundColor: string;
  bubbleBorderColor: string;
  bubbleTextColor: string;

  // 样式
  bubbleStyle: AIBubbleStyle;
  fontStyle: AIFontStyle;
  bubbleCornerRadius: number;
  bubbleBorderWidth: number;

  // 图标
  badgeIcon: string;
  avatarGradientStart: string;
  avatarGradientEnd: string;
}

// 获取人格对应的主题配置
export function getThemeConfig(persona: AIPersonaType): AIThemeConfig {
  switch (persona) {
    case AIPersonaType.ICE_QUEEN:
      return {
        primaryColor: '#A9D6FF',
        accentColor: '#DDE4EA',
        headerBackgroundColor: '#F0F7FF',
        bubbleBackgroundColor: '#FFFFFF',
        bubbleBorderColor: 'rgba(169, 214, 255, 0.3)',
        bubbleTextColor: '#1C1C1E',
        bubbleStyle: AIBubbleStyle.STANDARD,
        fontStyle: AIFontStyle.LIGHT,
        bubbleCornerRadius: 16,
        bubbleBorderWidth: 0,
        badgeIcon: '❄️',
        avatarGradientStart: '#A9D6FF',
        avatarGradientEnd: '#7CB9E8'
      };

    case AIPersonaType.SWEET_GIRL:
      return {
        primaryColor: '#FFB7D5',
        accentColor: '#FFE7F0',
        headerBackgroundColor: '#FFF5F9',
        bubbleBackgroundColor: '#FFF0F6',
        bubbleBorderColor: 'transparent',
        bubbleTextColor: '#1C1C1E',
        bubbleStyle: AIBubbleStyle.SOFT,
        fontStyle: AIFontStyle.ROUNDED,
        bubbleCornerRadius: 22,
        bubbleBorderWidth: 0,
        badgeIcon: '💗',
        avatarGradientStart: '#FFB7D5',
        avatarGradientEnd: '#FF8AC4'
      };

    case AIPersonaType.EUNUCH_MODE:
      return {
        primaryColor: '#E7C45A',
        accentColor: '#2F3A56',
        headerBackgroundColor: '#FFFDF5',
        bubbleBackgroundColor: '#FFFDF5',
        bubbleBorderColor: 'rgba(231, 196, 90, 0.4)',
        bubbleTextColor: '#1C1C1E',
        bubbleStyle: AIBubbleStyle.CLASSICAL,
        fontStyle: AIFontStyle.LIGHT,
        bubbleCornerRadius: 12,
        bubbleBorderWidth: 1,
        badgeIcon: '👑',
        avatarGradientStart: '#E7C45A',
        avatarGradientEnd: '#C9A227'
      };

    case AIPersonaType.BESTIE_BIG_SIS:
      return {
        primaryColor: '#FFC48C',
        accentColor: '#FFF4E1',
        headerBackgroundColor: '#FFFAF3',
        bubbleBackgroundColor: '#FFF8F0',
        bubbleBorderColor: 'transparent',
        bubbleTextColor: '#1C1C1E',
        bubbleStyle: AIBubbleStyle.SOFT,
        fontStyle: AIFontStyle.MEDIUM,
        bubbleCornerRadius: 22,
        bubbleBorderWidth: 0,
        badgeIcon: '🌼',
        avatarGradientStart: '#FFC48C',
        avatarGradientEnd: '#FFAA5C'
      };

    case AIPersonaType.CEO_ALPHA:
      return {
        primaryColor: '#1C1C1E',
        accentColor: '#C8C8C8',
        headerBackgroundColor: '#F5F5F7',
        bubbleBackgroundColor: '#F5F5F7',
        bubbleBorderColor: 'rgba(200, 200, 200, 0.3)',
        bubbleTextColor: '#1C1C1E',
        bubbleStyle: AIBubbleStyle.SHARP,
        fontStyle: AIFontStyle.BOLD,
        bubbleCornerRadius: 10,
        bubbleBorderWidth: 1,
        badgeIcon: '💼',
        avatarGradientStart: '#3A3A3C',
        avatarGradientEnd: '#1C1C1E'
      };

    case AIPersonaType.YOUNGER_PUPPY:
      return {
        primaryColor: '#C9B6FF',
        accentColor: '#F7F3FF',
        headerBackgroundColor: '#FAF8FF',
        bubbleBackgroundColor: '#F5F0FF',
        bubbleBorderColor: 'transparent',
        bubbleTextColor: '#1C1C1E',
        bubbleStyle: AIBubbleStyle.PLAYFUL,
        fontStyle: AIFontStyle.ROUNDED,
        bubbleCornerRadius: 24,
        bubbleBorderWidth: 0,
        badgeIcon: '🐾',
        avatarGradientStart: '#C9B6FF',
        avatarGradientEnd: '#A78BFA'
      };

    case AIPersonaType.ROYAL_SERVANT:
      return {
        primaryColor: '#D1A954',
        accentColor: '#7CA8A1',
        headerBackgroundColor: '#F9F6F0',
        bubbleBackgroundColor: '#FDFBF7',
        bubbleBorderColor: 'rgba(209, 169, 84, 0.3)',
        bubbleTextColor: '#1C1C1E',
        bubbleStyle: AIBubbleStyle.CLASSICAL,
        fontStyle: AIFontStyle.LIGHT,
        bubbleCornerRadius: 12,
        bubbleBorderWidth: 1,
        badgeIcon: '🎖️',
        avatarGradientStart: '#D1A954',
        avatarGradientEnd: '#A8863F'
      };

    case AIPersonaType.CONSULTANT_PRO:
      return {
        primaryColor: '#4A90E2',
        accentColor: '#E7EEF4',
        headerBackgroundColor: '#F5F8FC',
        bubbleBackgroundColor: '#F8FAFC',
        bubbleBorderColor: 'transparent',
        bubbleTextColor: '#1C1C1E',
        bubbleStyle: AIBubbleStyle.ELEGANT,
        fontStyle: AIFontStyle.ELEGANT,
        bubbleCornerRadius: 14,
        bubbleBorderWidth: 0,
        badgeIcon: '📊',
        avatarGradientStart: '#4A90E2',
        avatarGradientEnd: '#357ABD'
      };

    default:
      return {
        primaryColor: '#E7C45A',
        accentColor: '#2F3A56',
        headerBackgroundColor: '#FFFDF5',
        bubbleBackgroundColor: '#FFFDF5',
        bubbleBorderColor: 'rgba(231, 196, 90, 0.4)',
        bubbleTextColor: '#1C1C1E',
        bubbleStyle: AIBubbleStyle.CLASSICAL,
        fontStyle: AIFontStyle.LIGHT,
        bubbleCornerRadius: 12,
        bubbleBorderWidth: 1,
        badgeIcon: '👑',
        avatarGradientStart: '#E7C45A',
        avatarGradientEnd: '#C9A227'
      };
  }
}
