import { preferences } from '@kit.ArkData';
import { common, ConfigurationConstant } from '@kit.AbilityKit';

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
  private _listeners: Array<(isDark: boolean) => void> = [];
  
  // 全局主题状态，用于触发UI更新
  private _themeVersion: number = 0;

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
    const previousDarkMode = this._isDarkMode;
    switch (this._themeMode) {
      case ThemeMode.LIGHT:
        this._isDarkMode = false;
        break;
      case ThemeMode.DARK:
        this._isDarkMode = true;
        break;
      case ThemeMode.SYSTEM:
        // 获取系统主题设置
        this._isDarkMode = this.getSystemDarkMode();
        break;
    }
    // 通知监听器
    if (previousDarkMode !== this._isDarkMode) {
      this._themeVersion++;
      // 先更新全局状态
      AppStorage.setOrCreate('themeVersion', this._themeVersion);
      // 然后通知监听器
      this.notifyListeners();
    }
  }

  // 获取系统深色模式状态
  private getSystemDarkMode(): boolean {
    if (this.context) {
      try {
        const config = this.context.config;
        return config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
      } catch (error) {
        console.error('Get system dark mode error:', JSON.stringify(error));
      }
    }
    return false;
  }

  // 应用主题到窗口
  async applyThemeToWindow(): Promise<void> {
    if (!this.context) return;
    try {
      this._themeVersion++;
      // 先更新全局状态，触发所有页面刷新
      AppStorage.setOrCreate('themeVersion', this._themeVersion);
      // 然后通知监听器
      this.notifyListeners();
      // 强制刷新所有页面
      AppStorage.setOrCreate('dashboardRefreshTrigger', Date.now());
      AppStorage.setOrCreate('profileRefreshTrigger', Date.now());
    } catch (error) {
      console.error('Apply theme to window error:', JSON.stringify(error));
    }
  }

  // 添加主题变化监听器
  addListener(callback: (isDark: boolean) => void): void {
    this._listeners.push(callback);
  }

  // 移除监听器
  removeListener(callback: (isDark: boolean) => void): void {
    const index = this._listeners.indexOf(callback);
    if (index > -1) {
      this._listeners.splice(index, 1);
    }
  }

  // 通知所有监听器
  private notifyListeners(): void {
    this._listeners.forEach(listener => {
      listener(this._isDarkMode);
    });
  }

  // 获取当前主题模式
  get themeMode(): ThemeMode {
    return this._themeMode;
  }

  // 获取是否暗黑模式
  get isDarkMode(): boolean {
    return this._isDarkMode;
  }
  
  // 获取主题版本（用于触发UI更新）
  get themeVersion(): number {
    return this._themeVersion;
  }

  // 设置主题模式
  async setThemeMode(mode: ThemeMode): Promise<void> {
    this._themeMode = mode;
    this.updateDarkMode();
    await this.applyThemeToWindow();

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
    return this.getColor('#F2F2F7', '#000000');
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
    return this.getColor('#666666', '#EBEBF5');
  }

  get tertiaryTextColor(): string {
    return this.getColor('#999999', '#EBEBF599');
  }

  get dividerColor(): string {
    return this.getColor('#E5E5E5', '#38383A');
  }

  get primaryColor(): string {
    return '#007AFF';
  }

  get successColor(): string {
    return '#34C759';
  }

  get errorColor(): string {
    return '#FF3B30';
  }

  get warningColor(): string {
    return '#FF9500';
  }
}

// 导出单例
export const themeManager = ThemeManager.getInstance();
