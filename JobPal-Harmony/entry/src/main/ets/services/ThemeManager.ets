import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';

// 主题模式枚举
export enum ThemeMode {
  LIGHT = 'light',
  DARK = 'dark',
  SYSTEM = 'system'
}

// 主题管理器
export class ThemeManager {
  private static instance: ThemeManager;
  private context: common.UIAbilityContext | null = null;
  private themePreferences: preferences.Preferences | null = null;

  private readonly THEME_MODE_KEY = 'themeMode';

  private _themeMode: ThemeMode = ThemeMode.SYSTEM;
  private _isDarkMode: boolean = false;

  private constructor() {}

  static getInstance(): ThemeManager {
    if (!ThemeManager.instance) {
      ThemeManager.instance = new ThemeManager();
    }
    return ThemeManager.instance;
  }

  // 初始化
  async initialize(context: common.UIAbilityContext): Promise<void> {
    this.context = context;
    try {
      this.themePreferences = await preferences.getPreferences(context, 'theme_settings');
      await this.loadThemeMode();
    } catch (error) {
      console.error('ThemeManager initialize error:', JSON.stringify(error));
    }
  }

  // 加载主题模式
  private async loadThemeMode(): Promise<void> {
    if (!this.themePreferences) return;
    try {
      const mode = await this.themePreferences.get(this.THEME_MODE_KEY, ThemeMode.SYSTEM) as string;
      this._themeMode = mode as ThemeMode;
      this.updateDarkMode();
    } catch (error) {
      console.error('Load theme mode error:', JSON.stringify(error));
    }
  }

  // 更新暗黑模式状态
  private updateDarkMode(): void {
    switch (this._themeMode) {
      case ThemeMode.LIGHT:
        this._isDarkMode = false;
        break;
      case ThemeMode.DARK:
        this._isDarkMode = true;
        break;
      case ThemeMode.SYSTEM:
        // TODO: 获取系统主题设置
        this._isDarkMode = false;
        break;
    }
  }

  // 获取当前主题模式
  get themeMode(): ThemeMode {
    return this._themeMode;
  }

  // 获取是否暗黑模式
  get isDarkMode(): boolean {
    return this._isDarkMode;
  }

  // 设置主题模式
  async setThemeMode(mode: ThemeMode): Promise<void> {
    this._themeMode = mode;
    this.updateDarkMode();

    if (this.themePreferences) {
      await this.themePreferences.put(this.THEME_MODE_KEY, mode);
      await this.themePreferences.flush();
    }
  }

  // 获取颜色
  getColor(lightColor: string, darkColor: string): string {
    return this._isDarkMode ? darkColor : lightColor;
  }

  // 预定义颜色
  get backgroundColor(): string {
    return this.getColor('#F7F7F7', '#000000');
  }

  get secondaryBackgroundColor(): string {
    return this.getColor('#FFFFFF', '#1C1C1E');
  }

  get tertiaryBackgroundColor(): string {
    return this.getColor('#F5F5F5', '#2C2C2E');
  }

  get primaryTextColor(): string {
    return this.getColor('#000000', '#FFFFFF');
  }

  get secondaryTextColor(): string {
    return this.getColor('#666666', '#98989D');
  }

  get tertiaryTextColor(): string {
    return this.getColor('#999999', '#636366');
  }

  get dividerColor(): string {
    return this.getColor('#E5E5E5', '#38383A');
  }

  get primaryColor(): string {
    return '#0088FF';
  }

  get successColor(): string {
    return '#4CAF50';
  }

  get errorColor(): string {
    return '#F44336';
  }

  get warningColor(): string {
    return '#FF9800';
  }
}

// 导出单例
export const themeManager = ThemeManager.getInstance();
