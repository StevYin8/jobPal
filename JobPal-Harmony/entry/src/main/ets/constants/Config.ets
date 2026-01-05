/**
 * 应用配置常量
 */
export class AppConfig {
  // API基础地址
  static readonly API_BASE_URL = 'https://jobpal-backend-production.up.railway.app';
  
  // 超时设置（毫秒）
  static readonly CONNECT_TIMEOUT = 10000;
  static readonly READ_TIMEOUT = 10000;
  
  // 验证码相关
  static readonly CODE_LENGTH = 6;
  static readonly CODE_COUNTDOWN = 60; // 秒
  
  // 应用信息
  static readonly APP_VERSION = '1.0.0';
  static readonly PLATFORM = 'harmony';
}
