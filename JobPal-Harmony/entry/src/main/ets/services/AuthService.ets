import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { dataManager } from './DataManager';

/**
 * 认证服务 - 管理登录状态和 Token
 * 用于在 API 请求中添加认证头
 */
export class AuthService {
  private static instance: AuthService;
  private authPrefs: preferences.Preferences | null = null;
  private _isInitialized: boolean = false;
  private _cachedToken: string = '';
  private _cachedIsLoggedIn: boolean = false;

  private constructor() {}

  static getInstance(): AuthService {
    if (!AuthService.instance) {
      AuthService.instance = new AuthService();
    }
    return AuthService.instance;
  }

  /**
   * 初始化认证服务
   * 需要在应用启动时调用
   */
  async initialize(context: common.UIAbilityContext): Promise<void> {
    if (this._isInitialized) {
      return;
    }
    try {
      this.authPrefs = await preferences.getPreferences(context, 'auth_settings');
      await this.refreshAuthState();
      this._isInitialized = true;
      console.info('[AuthService] 初始化完成');
    } catch (error) {
      console.error('[AuthService] 初始化失败:', JSON.stringify(error));
    }
  }

  /**
   * 刷新认证状态（从 preferences 重新加载）
   */
  async refreshAuthState(): Promise<void> {
    if (!this.authPrefs) {
      return;
    }
    try {
      this._cachedIsLoggedIn = await this.authPrefs.get('isLoggedIn', false) as boolean;
      this._cachedToken = await this.authPrefs.get('token', '') as string;
    } catch (error) {
      console.error('[AuthService] 刷新认证状态失败:', JSON.stringify(error));
    }
  }

  /**
   * 获取当前登录状态
   */
  get isLoggedIn(): boolean {
    return this._cachedIsLoggedIn;
  }

  /**
   * 获取当前 Token
   */
  get token(): string {
    return this._cachedToken;
  }

  /**
   * 设置登录状态和 Token（登录成功后调用）
   */
  async setLoggedIn(token: string): Promise<void> {
    if (!this.authPrefs) {
      return;
    }
    try {
      this._cachedIsLoggedIn = true;
      this._cachedToken = token;
      await this.authPrefs.put('isLoggedIn', true);
      await this.authPrefs.put('token', token);
      await this.authPrefs.flush();
      console.info('[AuthService] 登录状态已保存');
    } catch (error) {
      console.error('[AuthService] 保存登录状态失败:', JSON.stringify(error));
    }
  }

  /**
   * 清除登录状态（退出登录时调用）
   */
  async clearLogin(): Promise<void> {
    if (!this.authPrefs) {
      return;
    }
    try {
      this._cachedIsLoggedIn = false;
      this._cachedToken = '';
      await this.authPrefs.put('isLoggedIn', false);
      await this.authPrefs.delete('token');
      await this.authPrefs.flush();
      console.info('[AuthService] 登录状态已清除');
    } catch (error) {
      console.error('[AuthService] 清除登录状态失败:', JSON.stringify(error));
    }
  }

  /**
   * 获取 API 请求的认证头
   * 登录后优先使用 Bearer Token，未登录则使用设备 UUID
   * 
   * 返回格式:
   * {
   *   'Content-Type': 'application/json',
   *   'Authorization': 'Bearer <token>',  // 仅登录后
   *   'X-User-Id': '<anonymousId>',
   *   'X-App-Version': '1.0.0'
   * }
   */
  getAuthHeaders(): Record<string, string> {
    const headers: Record<string, string> = {
      'Content-Type': 'application/json',
      'X-User-Id': dataManager.anonymousId,
      'X-App-Version': '1.0.0'
    };

    // 登录后添加 Bearer Token
    if (this._cachedIsLoggedIn && this._cachedToken && this._cachedToken.length > 0) {
      headers['Authorization'] = `Bearer ${this._cachedToken}`;
    }

    return headers;
  }

  /**
   * 获取用于 SSE 流式请求的认证头（包含 Accept: text/event-stream）
   */
  getStreamAuthHeaders(): Record<string, string> {
    const headers = this.getAuthHeaders();
    headers['Accept'] = 'text/event-stream';
    return headers;
  }
}

// 导出单例
export const authService = AuthService.getInstance();
