import { router } from '@kit.ArkUI';
import { http } from '@kit.NetworkKit';
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct AccountSettingsPageEntry {
  @State isLoggedIn: boolean = false;
  @State phone: string = '';
  @State maskedPhone: string = '';
  @State nickname: string = '';
  @State showLoginSheet: boolean = false;
  @State showBindPhoneSheet: boolean = false;
  @State inputPhone: string = '';
  @State inputCode: string = '';
  @State countdown: number = 0;
  @State isSendingCode: boolean = false;
  @State isLoggingIn: boolean = false;
  @State errorMessage: string = '';

  private countdownTimer: number = -1;
  private authPrefs: preferences.Preferences | null = null;
  private readonly API_BASE = 'http://120.55.96.42:8000/api';

  async aboutToAppear(): Promise<void> {
    await this.loadAuthState();
  }

  aboutToDisappear(): void {
    if (this.countdownTimer !== -1) {
      clearInterval(this.countdownTimer);
    }
  }

  async loadAuthState(): Promise<void> {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      this.authPrefs = await preferences.getPreferences(context, 'auth_settings');

      this.isLoggedIn = await this.authPrefs.get('isLoggedIn', false) as boolean;
      this.phone = await this.authPrefs.get('phone', '') as string;
      this.nickname = await this.authPrefs.get('nickname', '') as string;

      if (this.phone) {
        this.maskedPhone = this.phone.substring(0, 3) + '****' + this.phone.substring(7);
      }
    } catch (error) {
      console.error('Load auth state error:', JSON.stringify(error));
    }
  }

  async saveAuthState(): Promise<void> {
    if (!this.authPrefs) return;
    try {
      await this.authPrefs.put('isLoggedIn', this.isLoggedIn);
      await this.authPrefs.put('phone', this.phone);
      await this.authPrefs.put('nickname', this.nickname);
      await this.authPrefs.flush();
    } catch (error) {
      console.error('Save auth state error:', JSON.stringify(error));
    }
  }

  startCountdown(): void {
    this.countdown = 60;
    this.countdownTimer = setInterval(() => {
      this.countdown--;
      if (this.countdown <= 0) {
        clearInterval(this.countdownTimer);
        this.countdownTimer = -1;
      }
    }, 1000);
  }

  // 校验手机号格式
  isValidPhone(phone: string): boolean {
    const phoneRegex = /^1[3-9]\d{9}$/;
    return phoneRegex.test(phone);
  }

  async sendVerificationCode(): Promise<void> {
    if (!this.inputPhone || !this.isValidPhone(this.inputPhone)) {
      this.errorMessage = '请输入正确的11位手机号';
      return;
    }

    this.isSendingCode = true;
    this.errorMessage = '';

    const url = `${this.API_BASE}/auth/send-code`;
    const body = JSON.stringify({ phone: this.inputPhone });
    console.info(`[SMS] 开始发送验证码请求 | url=${url} | phone=${this.inputPhone.substring(0, 3)}****`);

    try {
      const httpRequest = http.createHttp();
      console.info(`[SMS] HTTP请求创建成功，开始请求...`);
      
      const response = await httpRequest.request(
        url,
        {
          method: http.RequestMethod.POST,
          header: { 'Content-Type': 'application/json' },
          extraData: body,
          connectTimeout: 30000,
          readTimeout: 30000
        }
      );

      console.info(`[SMS] 收到响应 | code=${response.responseCode} | result=${JSON.stringify(response.result).substring(0, 200)}`);

      if (response.responseCode === 200) {
        console.info(`[SMS] 发送成功`);
        this.startCountdown();
      } else if (response.responseCode === 429) {
        console.warn(`[SMS] 频率限制`);
        this.errorMessage = '请求过于频繁，请稍后再试';
      } else if (response.responseCode === 404) {
        console.error(`[SMS] 404 接口不存在`);
        this.errorMessage = '服务暂不可用';
      } else {
        console.error(`[SMS] 发送失败 | code=${response.responseCode}`);
        this.errorMessage = '发送验证码失败，请稍后重试';
      }
      httpRequest.destroy();
    } catch (error) {
      const errorStr = JSON.stringify(error);
      console.error(`[SMS] 网络错误 | error=${errorStr}`);
      this.errorMessage = '网络错误，请检查网络连接';
    } finally {
      this.isSendingCode = false;
    }
  }

  async login(): Promise<void> {
    if (!this.inputPhone || !this.isValidPhone(this.inputPhone)) {
      this.errorMessage = '请输入正确的11位手机号';
      return;
    }
    if (!this.inputCode || this.inputCode.length !== 6) {
      this.errorMessage = '请输入6位验证码';
      return;
    }

    this.isLoggingIn = true;
    this.errorMessage = '';

    const url = `${this.API_BASE}/auth/login`;
    const body = JSON.stringify({
      phone: this.inputPhone,
      code: this.inputCode,
      anonymous_id: dataManager.anonymousId,
      platform: 'harmony',
      app_version: '1.0.0'
    });
    console.info(`[LOGIN] 开始登录请求 | url=${url} | phone=${this.inputPhone.substring(0, 3)}****`);

    try {
      const httpRequest = http.createHttp();
      console.info(`[LOGIN] HTTP请求创建成功，开始请求...`);
      
      const response = await httpRequest.request(
        url,
        {
          method: http.RequestMethod.POST,
          header: { 'Content-Type': 'application/json' },
          extraData: body,
          connectTimeout: 30000,
          readTimeout: 30000
        }
      );

      console.info(`[LOGIN] 收到响应 | code=${response.responseCode} | result=${JSON.stringify(response.result).substring(0, 200)}`);

      if (response.responseCode === 200) {
        console.info(`[LOGIN] 登录成功`);
        const result = JSON.parse(response.result as string) as LoginResult;
        this.isLoggedIn = true;
        this.phone = result.phone;
        this.nickname = result.nickname || '';
        this.maskedPhone = this.phone.substring(0, 3) + '****' + this.phone.substring(7);

        // Save token
        if (this.authPrefs) {
          await this.authPrefs.put('token', result.token);
        }
        await this.saveAuthState();

        this.showLoginSheet = false;
        this.inputPhone = '';
        this.inputCode = '';
      } else if (response.responseCode === 404) {
        console.error(`[LOGIN] 404 接口不存在`);
        this.errorMessage = '服务暂不可用';
      } else {
        console.error(`[LOGIN] 登录失败 | code=${response.responseCode}`);
        try {
          const errorResult = JSON.parse(response.result as string) as ErrorResult;
          this.errorMessage = errorResult.detail || '登录失败，请稍后重试';
        } catch (e) {
          this.errorMessage = '登录失败，请稍后重试';
        }
      }
      httpRequest.destroy();
    } catch (error) {
      const errorStr = JSON.stringify(error);
      console.error(`[LOGIN] 网络错误 | error=${errorStr}`);
      this.errorMessage = '网络错误，请检查网络连接';
    } finally {
      this.isLoggingIn = false;
    }
  }

  async logout(): Promise<void> {
    this.isLoggedIn = false;
    this.phone = '';
    this.maskedPhone = '';
    this.nickname = '';
    if (this.authPrefs) {
      await this.authPrefs.delete('token');
    }
    await this.saveAuthState();
  }

  build() {
    Navigation() {
      Scroll() {
        Column() {
          // 登录状态卡片
          if (this.isLoggedIn) {
            this.LoggedInCard()
          } else {
            this.LoginPromptCard()
          }

          // 账号安全
          if (this.isLoggedIn) {
            this.SectionHeader('账号安全')
            Column() {
              this.SettingItem('手机号', this.maskedPhone, () => {})

              Divider().color('#F0F0F0').margin({ left: 16 })

              this.SettingItem('修改密码', '', () => {
                // TODO: 实现修改密码
              })
            }
            .width('100%')
            .backgroundColor('#FFFFFF')
            .borderRadius(12)
            .margin({ bottom: 24 })

            // 退出登录
            Button('退出登录')
              .width('100%')
              .height(50)
              .fontSize(16)
              .fontColor('#FF3B30')
              .backgroundColor('#FFFFFF')
              .borderRadius(12)
              .onClick(() => {
                this.logout();
              })
          }

          // 说明
          Text(this.isLoggedIn ? '登录后可在多设备间同步数据' : '登录后可享受云同步、跨设备等功能')
            .fontSize(12)
            .fontColor('#999999')
            .margin({ top: 16 })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 40 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F7F7F7')
    }
    .title('账号设置')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
    .bindSheet($$this.showLoginSheet, this.LoginSheet(), {
      height: SheetSize.FIT_CONTENT,
      showClose: true,
      keyboardAvoidMode: SheetKeyboardAvoidMode.TRANSLATE_AND_SCROLL
    })
  }

  @Builder
  LoggedInCard() {
    Column() {
      Row() {
        // 头像
        Column() {
          Text(this.nickname ? this.nickname.charAt(0).toUpperCase() : '👤')
            .fontSize(28)
            .fontColor('#FFFFFF')
        }
        .width(60)
        .height(60)
        .backgroundColor('#0088FF')
        .borderRadius(30)
        .justifyContent(FlexAlign.Center)
        .margin({ right: 16 })

        Column() {
          Text(this.nickname || '用户')
            .fontSize(18)
            .fontWeight(FontWeight.Medium)
            .fontColor('#000000')

          Text(this.maskedPhone)
            .fontSize(14)
            .fontColor('#666666')
            .margin({ top: 4 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Text('✓ 已登录')
          .fontSize(13)
          .fontColor('#34C759')
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .backgroundColor('#34C75920')
          .borderRadius(4)
      }
      .width('100%')
    }
    .width('100%')
    .padding(20)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .margin({ bottom: 24 })
  }

  @Builder
  LoginPromptCard() {
    Column() {
      Text('🔐')
        .fontSize(48)
        .margin({ bottom: 16 })

      Text('登录 JobPal')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor('#000000')
        .margin({ bottom: 8 })

      Text('登录后可享受云同步、跨设备访问等功能')
        .fontSize(14)
        .fontColor('#666666')
        .margin({ bottom: 24 })

      Button('手机号登录')
        .width('100%')
        .height(50)
        .fontSize(16)
        .fontColor('#FFFFFF')
        .backgroundColor('#0088FF')
        .borderRadius(25)
        .onClick(() => {
          this.showLoginSheet = true;
        })
    }
    .width('100%')
    .padding(24)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .margin({ bottom: 24 })
  }

  @Builder
  SectionHeader(title: string) {
    Text(title)
      .fontSize(13)
      .fontColor('#999999')
      .margin({ bottom: 8, left: 4 })
  }

  @Builder
  SettingItem(title: string, value: string, onClick: () => void) {
    Row() {
      Text(title)
        .fontSize(16)
        .fontColor('#000000')
        .layoutWeight(1)

      if (value) {
        Text(value)
          .fontSize(14)
          .fontColor('#999999')
          .margin({ right: 8 })
      }

      Text('>')
        .fontSize(16)
        .fontColor('#CCCCCC')
    }
    .width('100%')
    .height(52)
    .padding({ left: 16, right: 16 })
    .onClick(onClick)
  }

  @Builder
  LoginSheet() {
    Scroll() {
      Column() {
        Text('手机号登录')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#000000')
          .margin({ top: 24, bottom: 32 })

        // 手机号输入
        Column() {
          Text('手机号')
            .fontSize(14)
            .fontColor('#666666')
            .margin({ bottom: 8 })

          TextInput({ placeholder: '请输入手机号', text: this.inputPhone })
            .width('100%')
            .height(50)
            .fontSize(16)
            .backgroundColor('#F5F5F5')
            .borderRadius(8)
            .padding({ left: 16, right: 16 })
            .type(InputType.PhoneNumber)
            .maxLength(11)
            .onChange((value: string) => {
              this.inputPhone = value;
              this.errorMessage = '';
            })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        // 验证码输入
        Column() {
          Text('验证码')
            .fontSize(14)
            .fontColor('#666666')
            .margin({ bottom: 8 })

          Row() {
            TextInput({ placeholder: '请输入验证码', text: this.inputCode })
              .layoutWeight(1)
              .height(50)
              .fontSize(16)
              .backgroundColor('#F5F5F5')
              .borderRadius(8)
              .padding({ left: 16, right: 16 })
              .type(InputType.Number)
              .maxLength(6)
              .onChange((value: string) => {
                this.inputCode = value;
                this.errorMessage = '';
              })

            Button(this.countdown > 0 ? `${this.countdown}s` : (this.isSendingCode ? '发送中...' : '获取验证码'))
              .height(50)
              .fontSize(14)
              .fontColor(this.countdown > 0 || this.isSendingCode ? '#999999' : '#0088FF')
              .backgroundColor('#F5F5F5')
              .borderRadius(8)
              .margin({ left: 12 })
              .enabled(this.countdown <= 0 && !this.isSendingCode && this.inputPhone.length === 11)
              .onClick(() => {
                this.sendVerificationCode();
              })
          }
          .width('100%')
        }
        .width('100%')
        .margin({ top: 20 })
        .alignItems(HorizontalAlign.Start)

        // 错误提示
        if (this.errorMessage) {
          Text(this.errorMessage)
            .fontSize(14)
            .fontColor('#FF3B30')
            .margin({ top: 12 })
        }

        // 登录按钮
        Button(this.isLoggingIn ? '登录中...' : '登录')
          .width('100%')
          .height(50)
          .fontSize(16)
          .fontColor('#FFFFFF')
          .backgroundColor('#0088FF')
          .borderRadius(25)
          .margin({ top: 32 })
          .enabled(!this.isLoggingIn && this.inputPhone.length === 11 && this.inputCode.length === 6)
          .onClick(() => {
            this.login();
          })

        // 协议说明
        Text('登录即表示同意《用户协议》和《隐私政策》')
          .fontSize(12)
          .fontColor('#999999')
          .margin({ top: 16, bottom: 40 })
      }
      .width('100%')
      .padding({ left: 24, right: 24 })
    }
    .width('100%')
    .scrollable(ScrollDirection.Vertical)
    .edgeEffect(EdgeEffect.Spring)
  }
}

interface LoginResult {
  success: boolean;
  message: string;
  user_id: number;
  anonymous_id: string;
  phone: string;
  nickname: string | null;
  is_pro: boolean;
  token: string;
}

interface ErrorResult {
  detail: string;
}
