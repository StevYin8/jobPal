import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { authentication, loginComponentManager, LoginWithHuaweiIDButton } from '@kit.AccountKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { http } from '@kit.NetworkKit';
import { dataManager } from '../../services/DataManager';
import { authService } from '../../services/AuthService';
import { JobType, JobIntention, SalaryRange } from '../../models/JobIntention';

// 定义路由参数接口
interface EditFieldParams {
  field: string;
  title: string;
  value: string;
}

@Entry
@Component
struct AccountSettingsPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @State userName: string = '';
  @State userTitle: string = '';
  @State phone: string = '';
  @State email: string = '';
  @State isLoggedIn: boolean = false;
  @State isLoggingIn: boolean = false;
  @State errorMessage: string = '';
  @State isAgreementChecked: boolean = false;
  @State quickLoginAnonymousPhone: string = '';
  @State isPro: boolean = false;
  // 手机号登录相关状态
  @State showPhoneLogin: boolean = false;
  @State phoneInput: string = '';
  @State passwordInput: string = '';
  @State passwordConfirmInput: string = '';
  @State isRegisterMode: boolean = false;
  @State isCodeMode: boolean = true; // true=验证码登录, false=密码登录
  @State verificationCode: string = '';
  @State countdown: number = 0;
  // 注册额外字段
  @State registerUsername: string = '';
  @State registerNickname: string = '';
  @State registerEmail: string = '';
  // 手机号登录协议勾选状态
  @State isPhoneAgreementChecked: boolean = false;
  // AI 功能同意状态
  @State aiConsent: boolean = false;
  @State aiConsentDate: string = '';
  
  private countdownTimer: number = -1;
  private deviceId: string = '';  // 风控用设备ID

  private authPrefs: preferences.Preferences | null = null;
  private readonly API_BASE = 'http://120.55.96.42:8000/api';
  private readonly TEST_PHONE_LOGIN_ACCOUNT = '12312341234';
  private loginController: loginComponentManager.LoginWithHuaweiIDButtonController = new loginComponentManager.LoginWithHuaweiIDButtonController()
    .setAgreementStatus(loginComponentManager.AgreementStatus.NOT_ACCEPTED)
    .onClickEvent((error: BusinessError) => {
      if (error) {
        console.error(`[HW_LOGIN] onClickEvent 错误: code=${error.code}`);
      }
    })
    .onClickLoginWithHuaweiIDButton((error: BusinessError, response: loginComponentManager.HuaweiIDCredential) => {
      if (error) {
        if (error.code === 1001502001) {
          this.errorMessage = '登录已取消';
        } else if (error.code === 1001500003) {
          this.errorMessage = '账号未登录，请先登录华为账号';
        } else if (error.code === 1005300001) {
          this.errorMessage = '请阅读并同意协议';
        } else if (error.code === 1001502005) {
          this.errorMessage = '网络未连接，请检查网络设置';
        } else {
          this.errorMessage = `登录失败(${error.code})，请重试`;
        }
        return;
      }
      if (response) {
        this.handleHuaweiLoginSuccess(response);
      } else {
        this.errorMessage = '登录失败，未获取到凭证';
      }
    });

  async aboutToAppear(): Promise<void> {
    await this.loadAuthState();
    await this.loadDeviceId();  // 加载设备ID
    if (this.isLoggedIn) {
      await dataManager.loadUserProfileFromServer(true);
    }
    await this.loadUserData();
    await this.loadAIConsentState();  // 加载 AI 同意状态
    if (!this.isLoggedIn) {
      this.getQuickLoginAnonymousPhone();
    }
  }

  // 加载或生成设备ID（风控用）
  async loadDeviceId(): Promise<void> {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      const devicePrefs = await preferences.getPreferences(context, 'device_settings');
      let storedId = await devicePrefs.get('device_id', '') as string;
      if (!storedId) {
        // 生成新的设备ID并持久化
        storedId = util.generateRandomUUID();
        await devicePrefs.put('device_id', storedId);
        await devicePrefs.flush();
        console.info(`[DEVICE_ID] 生成新设备ID: ${storedId.substring(0, 8)}...`);
      }
      this.deviceId = storedId;
    } catch (error) {
      // 如果加载失败，生成一个临时ID
      this.deviceId = util.generateRandomUUID();
      console.error('[DEVICE_ID] 加载失败，使用临时ID:', JSON.stringify(error));
    }
  }

  aboutToDisappear(): void {
    if (this.countdownTimer !== -1) {
      clearInterval(this.countdownTimer);
    }
  }

  onBackPress(): boolean {
    // 拦截系统返回按钮
    if (this.showPhoneLogin) {
      this.handleBackButton();
      return true; // 阻止默认返回行为
    }
    return false; // 允许默认返回行为
  }

  async onPageShow(): Promise<void> {
    if (this.isLoggedIn) {
      await dataManager.loadUserProfileFromServer(true);
    }
    await this.loadUserData();
  }

  async loadAuthState(): Promise<void> {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      this.authPrefs = await preferences.getPreferences(context, 'auth_settings');
      this.isLoggedIn = await this.authPrefs.get('isLoggedIn', false) as boolean;
    } catch (error) {
      console.error('Load auth state error:', JSON.stringify(error));
    }
  }

  async loadUserData(): Promise<void> {
    try {
      // 直接从dataManager读取本地数据，确保显示最新保存的值
      this.userName = dataManager.userName || '';
      this.userTitle = dataManager.userTitle || '';
      this.email = dataManager.userEmail || '';
      this.phone = dataManager.userPhone || '';
    } catch (error) {
      console.error('Load user data error:', JSON.stringify(error));
    }
  }

  // 加载 AI 同意状态
  async loadAIConsentState(): Promise<void> {
    try {
      this.aiConsent = dataManager.aiConsent;
      this.aiConsentDate = dataManager.aiConsentDate;
    } catch (error) {
      console.error('Load AI consent state error:', JSON.stringify(error));
    }
  }

  // 切换 AI 同意状态
  async toggleAIConsent(enabled: boolean): Promise<void> {
    try {
      await dataManager.setAIConsent(enabled);
      await this.loadAIConsentState();
    } catch (error) {
      console.error('Toggle AI consent error:', JSON.stringify(error));
    }
  }

  getQuickLoginAnonymousPhone(): void {
    try {
      // 先尝试静默登录华为账号
      const loginRequest = new authentication.HuaweiIDProvider().createLoginWithHuaweiIDRequest();
      loginRequest.forceLogin = false; // 静默登录，不强制弹窗
      loginRequest.state = util.generateRandomUUID();

      const loginController = new authentication.AuthenticationController();
      loginController.executeRequest(loginRequest).then(() => {
        // 登录成功后，获取匿名手机号
        this.fetchAnonymousPhone();
      }).catch((error: BusinessError) => {
        console.error(`[HW_LOGIN] 静默登录失败: ${JSON.stringify(error)}`);
        // 即使静默登录失败，也尝试获取匿名手机号（可能已经登录过）
        this.fetchAnonymousPhone();
      });
    } catch (e) {
      console.error('[HW_LOGIN] getQuickLoginAnonymousPhone error:', JSON.stringify(e));
    }
  }

  fetchAnonymousPhone(): void {
    try {
      const authRequest = new authentication.HuaweiIDProvider().createAuthorizationWithHuaweiIDRequest();
      authRequest.scopes = ['quickLoginAnonymousPhone'];
      authRequest.state = util.generateRandomUUID();
      authRequest.forceAuthorization = false;

      const controller = new authentication.AuthenticationController();
      controller.executeRequest(authRequest).then((response: authentication.AuthorizationWithHuaweiIDResponse) => {
        const anonymousPhone = response.data?.extraInfo?.quickLoginAnonymousPhone as string;
        if (anonymousPhone) {
          this.quickLoginAnonymousPhone = anonymousPhone;
          console.info(`[HW_LOGIN] 获取匿名手机号成功: ${anonymousPhone}`);
        }
      }).catch((error: BusinessError) => {
        console.error(`[HW_LOGIN] 获取匿名手机号失败: ${JSON.stringify(error)}`);
      });
    } catch (e) {
      console.error('[HW_LOGIN] fetchAnonymousPhone error:', JSON.stringify(e));
    }
  }

  async handleHuaweiLoginSuccess(credential: loginComponentManager.HuaweiIDCredential): Promise<void> {
    this.isLoggingIn = true;
    this.errorMessage = '';

    const openID = credential.openID;
    const unionID = credential.unionID;
    const authCode = credential.authorizationCode;

    try {
      const httpRequest = http.createHttp();
      const response = await httpRequest.request(
        `${this.API_BASE}/auth/huawei-login`,
        {
          method: http.RequestMethod.POST,
          header: { 'Content-Type': 'application/json' },
          extraData: JSON.stringify({
            authorization_code: authCode,
            open_id: openID,
            union_id: unionID,
            anonymous_id: dataManager.anonymousId,
            platform: 'harmony',
            app_version: '1.0.0'
          }),
          connectTimeout: 30000,
          readTimeout: 30000
        }
      );

      if (response.responseCode === 200) {
        const result = JSON.parse(response.result as string) as LoginResult;
        this.isLoggedIn = true;
        
        // 保存华为openId到dataManager
        await dataManager.setHuaweiOpenId(openID);
        
        // 立即获取并保存用户信息到本地缓存
        if (result.nickname) {
          this.userName = result.nickname;
          await dataManager.setUserName(result.nickname);
        }
        if (result.phone) {
          this.phone = result.phone;
          await dataManager.setUserPhone(result.phone);
        }
        
        // 保存会员状态
        await dataManager.setIsPro(result.is_pro);
        this.isPro = result.is_pro;

        // 解析登录返回的求职意向详情并写入dataManager
        if (result.job_intention_detail) {
          const detail = result.job_intention_detail as Record<string, Object>;
          const intention = dataManager.jobIntention ?? new JobIntention();
          if (detail.job_type) {
            intention.jobType = detail.job_type as JobType;
          }
          if (detail.work_cities) {
            intention.workCities = (detail.work_cities as string[]).slice();
          }
          if (detail.position !== undefined && detail.position !== null) {
            intention.position = detail.position as string;
          }
          intention.salaryRange = new SalaryRange((detail.salary_min as number) ?? 0, (detail.salary_max as number) ?? 0);
          intention.customSalary = (detail.custom_salary as string) ?? '';
          intention.industry = (detail.industry as string) ?? '';
          intention.customIndustry = (detail.custom_industry as string) ?? '';
          if (detail.industries) {
            intention.industries = (detail.industries as string[]).slice();
          }
          intention.updatedAt = new Date();
          await dataManager.setJobIntention(intention);
        }

        await this.loadUserData();

        if (this.authPrefs) {
          await this.authPrefs.put('isLoggedIn', true);
          await this.authPrefs.put('token', result.token);
          await this.authPrefs.put('openId', openID);
          await this.authPrefs.flush();
        }
        
        // 刷新 AuthService 状态，确保后续 API 请求使用正确的 Token
        await authService.refreshAuthState();
        
        // 登录成功后，直接返回到AI界面（Index页面的AI Tab）
        router.back();
      } else {
        this.errorMessage = '登录失败，请稍后重试';
      }
      httpRequest.destroy();
    } catch (error) {
      this.errorMessage = '网络错误，请检查网络连接';
    } finally {
      this.isLoggingIn = false;
    }
  }

  async logout(): Promise<void> {
    this.isLoggedIn = false;
    if (this.authPrefs) {
      await this.authPrefs.put('isLoggedIn', false);
      await this.authPrefs.delete('token');
      await this.authPrefs.flush();
    }
    // 清除 AuthService 登录状态
    await authService.clearLogin();
    // 退出登录后清空华为openId，后续按匿名用户处理
    await dataManager.setHuaweiOpenId('');
    this.getQuickLoginAnonymousPhone();
  }

  async saveField(field: string, value: string): Promise<void> {
    const trimmedValue = value.trim();
    try {
      switch (field) {
        case 'userName':
          if (trimmedValue.length > 0) {
            await dataManager.setUserName(trimmedValue);
            this.userName = trimmedValue;
          }
          break;
        case 'userTitle':
          await dataManager.setUserTitle(trimmedValue);
          this.userTitle = trimmedValue;
          break;
        case 'phone':
          await dataManager.setUserPhone(trimmedValue);
          this.phone = trimmedValue;
          break;
        case 'email':
          await dataManager.setUserEmail(trimmedValue);
          this.email = trimmedValue;
          break;
      }
      await dataManager.syncUserProfile();
    } catch (error) {
      console.error('Save field error:', JSON.stringify(error));
    }
  }
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }

  openUrl(url: string): void {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      context.openLink(url, {
        appLinkingOnly: false
      });
    } catch (error) {
      console.error('Open URL error:', JSON.stringify(error));
      try {
        const ctx = getContext(this) as common.UIAbilityContext;
        ctx.startAbility({
          action: 'ohos.want.action.viewData',
          entities: ['entity.system.browsable'],
          uri: url
        });
      } catch (e) {
        console.error('Start browser error:', JSON.stringify(e));
      }
    }
  }

  build() {
    Navigation() {
      Scroll() {
        Column() {
          // 未登录时：简洁的登录页面
          if (!this.isLoggedIn) {
            Column() {
              // 手机号登录界面
              if (this.showPhoneLogin) {
                this.PhoneLoginView()
              } else {
                // 默认登录选择界面
                Text('登录后更精彩')
                  .fontSize(24)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(AppColors.TEXT_PRIMARY)
                  .margin({ top: 80, bottom: 60 })

                if (this.errorMessage) {
                  Text(this.errorMessage)
                    .fontSize(13)
                    .fontColor('#FF3B30')
                    .margin({ bottom: 16 })
                }

                // 华为账号一键登录按钮
                LoginWithHuaweiIDButton({
                  params: {
                    style: loginComponentManager.Style.BUTTON_RED,
                    borderRadius: 24,
                    supportDarkMode: true
                  },
                  controller: this.loginController
                })
                  .width('100%')
                  .height(48)

                // 分隔线
                Row() {
                  Divider().width(80).color(AppColors.SEPARATOR)
                  Text('或')
                    .fontSize(13)
                    .fontColor(AppColors.TEXT_TERTIARY)
                    .margin({ left: 16, right: 16 })
                  Divider().width(80).color(AppColors.SEPARATOR)
                }
                .width('100%')
                .justifyContent(FlexAlign.Center)
                .margin({ top: 24, bottom: 24 })

                // 手机号登录按钮
                Button('手机号登录')
                  .width('100%')
                  .height(48)
                  .fontSize(16)
                  .fontColor('#007AFF')
                  .backgroundColor('#E1F0FF')
                  .borderRadius(24)
                  .onClick(() => {
                    this.showPhoneLogin = true;
                    this.errorMessage = '';
                  })

                if (this.isLoggingIn) {
                  Row() {
                    LoadingProgress().width(20).height(20).color('#007AFF')
                    Text('登录中...').fontSize(14).fontColor(AppColors.TEXT_SECONDARY).margin({ left: 8 })
                  }
                  .margin({ top: 20 })
                }

                Blank()

                // 协议勾选放在底部
                Row() {
                  Checkbox()
                    .select(this.isAgreementChecked)
                    .selectedColor('#007AFF')
                    .onChange((value: boolean) => {
                      this.isAgreementChecked = value;
                      this.loginController.setAgreementStatus(
                        value ? loginComponentManager.AgreementStatus.ACCEPTED : loginComponentManager.AgreementStatus.NOT_ACCEPTED
                      );
                    })
                    .width(16)
                    .height(16)

                  Text('我已阅读并同意')
                    .fontSize(12)
                    .fontColor(AppColors.TEXT_TERTIARY)
                    .margin({ left: 8 })

                  Text('《用户协议》')
                    .fontSize(12)
                    .fontColor('#007AFF')
                    .onClick(() => {
                      this.openUrl('https://stevyin.com/jobpal/terms');
                    })

                  Text('和')
                    .fontSize(12)
                    .fontColor(AppColors.TEXT_TERTIARY)

                  Text('《隐私政策》')
                    .fontSize(12)
                    .fontColor('#007AFF')
                    .onClick(() => {
                      this.openUrl('https://stevyin.com/jobpal/privacy');
                    })
                }
                .width('100%')
                .justifyContent(FlexAlign.Center)
                .margin({ bottom: 40 })
              }
            }
            .width('100%')
            .height('100%')
            .padding({ left: 24, right: 24 })
            .backgroundColor(AppColors.BACKGROUND_CARD)
          } else {
            // 已登录时：显示用户信息和设置项
            Column() {
              // 头像和登录状态
              Column() {
                Column() {
                  Text(this.userName ? this.userName.charAt(0).toUpperCase() : '👤')
                    .fontSize(32)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#FFFFFF')
                }
                .width(70)
                .height(70)
                .backgroundColor('#007AFF')
                .borderRadius(35)
                .justifyContent(FlexAlign.Center)

                Text(this.userName || '用户')
                  .fontSize(18)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AppColors.TEXT_PRIMARY)
                  .margin({ top: 12 })

                Text('✓ 已登录')
                  .fontSize(13)
                  .fontColor('#34C759')
                  .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                  .backgroundColor('#34C75920')
                  .borderRadius(4)
                  .margin({ top: 8 })
              }
              .width('100%')
              .padding({ top: 20, bottom: 20 })
              .backgroundColor(AppColors.BACKGROUND_CARD)
              .borderRadius(12)
              .margin({ bottom: 16 })

              // 基本信息
              this.SectionHeader('基本信息')
              Column() {
                this.SettingItemNavigate('用户名', 'userName')
                // 只在有求职意向时显示
                if (this.getJobIntentionSummary() !== '未设置') {
                  Divider().color(AppColors.SEPARATOR).margin({ left: 16 })
                  this.JobIntentionRow()
                }
              }
              .width('100%')
              .backgroundColor(AppColors.BACKGROUND_CARD)
              .borderRadius(12)
              .margin({ bottom: 16 })

              // 联系方式
              this.SectionHeader('联系方式')
              Column() {
                this.SettingItemNavigate('手机号', 'phone')
                Divider().color(AppColors.SEPARATOR).margin({ left: 16 })
                this.SettingItemNavigate('邮箱', 'email')
              }
              .width('100%')
              .backgroundColor(AppColors.BACKGROUND_CARD)
              .borderRadius(12)
              .margin({ bottom: 16 })

              // AI 功能设置
              this.SectionHeader('AI 功能')
              Column() {
                this.AIConsentSettingItem()
              }
              .width('100%')
              .backgroundColor(AppColors.BACKGROUND_CARD)
              .borderRadius(12)
              .margin({ bottom: 16 })

              // 退出登录按钮
              Button('退出登录')
                .width('100%')
                .height(50)
                .fontSize(16)
                .fontColor('#FF3B30')
                .backgroundColor(AppColors.BACKGROUND_CARD)
                .borderRadius(12)
                .margin({ top: 8 })
                .onClick(() => {
                  this.logout();
                })

              Text('完善个人信息有助于获得更精准的求职推荐')
                .fontSize(12)
                .fontColor(AppColors.TEXT_TERTIARY)
                .margin({ top: 16 })
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 12, bottom: 40 })
          }
        }
        .width('100%')
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.BACKGROUND_SECONDARY)
    }
    .title(this.getNavigationTitle())
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
    .backButtonIcon($r('sys.symbol.chevron_left'))
    .navBarWidth('100%')
  }

  // 自定义返回按钮处理
  handleBackButton(): void {
    if (this.showPhoneLogin) {
      if (this.isRegisterMode) {
        // 注册页面返回到登录页面（保持之前的登录方式）
        this.isRegisterMode = false;
        this.errorMessage = '';
        this.registerUsername = '';
        this.registerNickname = '';
        this.registerEmail = '';
        this.passwordConfirmInput = '';
      } else {
        // 登录页面返回到账号设置首页
        this.showPhoneLogin = false;
        this.errorMessage = '';
        this.phoneInput = '';
        this.passwordInput = '';
        this.verificationCode = '';
        this.isCodeMode = true; // 重置为验证码模式
        this.isPhoneAgreementChecked = false; // 重置协议勾选状态
        if (this.countdownTimer !== -1) {
          clearInterval(this.countdownTimer);
          this.countdownTimer = -1;
          this.countdown = 0;
        }
      }
    }
  }

  getNavigationTitle(): string {
    if (this.showPhoneLogin) {
      if (this.isRegisterMode) {
        return '注册账号';
      }
      return this.isCodeMode ? '验证码登录' : '密码登录';
    }
    return '账号设置';
  }

  // 发送验证码
  async sendVerificationCode(): Promise<void> {
    // 验证手机号格式
    const phoneRegex = /^1[3-9]\d{9}$/;
    if (!this.phoneInput || !phoneRegex.test(this.phoneInput)) {
      this.errorMessage = '请输入正确的11位中国手机号';
      return;
    }

    if (this.countdown > 0) {
      return;
    }

    this.isLoggingIn = true;
    this.errorMessage = '';

    // 确保 deviceId 已加载
    if (!this.deviceId) {
      await this.loadDeviceId();
    }

    try {
      // 先检查手机号是否已注册
      const checkRequest = http.createHttp();
      const checkResponse = await checkRequest.request(
        `${this.API_BASE}/auth/check-phone?phone=${this.phoneInput}`,
        {
          method: http.RequestMethod.GET,
          connectTimeout: 10000,
          readTimeout: 10000
        }
      );

      if (checkResponse.responseCode === 200) {
        const checkResult = JSON.parse(checkResponse.result as string) as CheckPhoneResponse;
        
        // 如果是注册模式且手机号已存在，提示用户去登录
        if (this.isRegisterMode && checkResult.exists) {
          this.errorMessage = '该手机号已注册，请直接登录';
          checkRequest.destroy();
          this.isLoggingIn = false;
          // 自动切换到登录模式
          this.isRegisterMode = false;
          this.registerNickname = '';
          this.registerEmail = '';
          this.isCodeMode = true;
          return;
        }
      }
      checkRequest.destroy();

      // 发送验证码
      const httpRequest = http.createHttp();
      const response = await httpRequest.request(
        `${this.API_BASE}/auth/send-code`,
        {
          method: http.RequestMethod.POST,
          header: {
            'Content-Type': 'application/json',
            'X-Device-ID': this.deviceId  // 风控：携带设备指纹
          },
          extraData: JSON.stringify({ phone: this.phoneInput }),
          connectTimeout: 10000,
          readTimeout: 10000
        }
      );

      if (response.responseCode === 200) {
        const result = JSON.parse(response.result as string) as SendCodeResponse;
        if (result.success) {
          this.startCountdown();
          // 显示成功提示
          this.errorMessage = '';
        } else {
          this.errorMessage = result.message || '发送失败';
        }
      } else if (response.responseCode === 429) {
        const result = JSON.parse(response.result as string) as ErrorResponse;
        this.errorMessage = result.detail || '请求过于频繁';
      } else {
        this.errorMessage = '发送失败，请稍后重试';
      }
      httpRequest.destroy();
    } catch (error) {
      this.errorMessage = '网络错误，请检查网络连接';
    } finally {
      this.isLoggingIn = false;
    }
  }

  // 开始倒计时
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

  // 验证码登录/注册
  async loginWithCode(): Promise<void> {
    // 校验是否已勾选协议
    if (!this.isPhoneAgreementChecked) {
      this.errorMessage = '请先阅读并同意用户协议和隐私政策';
      return;
    }

    // 验证手机号格式
    const phoneRegex = /^1[3-9]\d{9}$/;
    if (!this.phoneInput || !phoneRegex.test(this.phoneInput)) {
      this.errorMessage = '请输入正确的11位中国手机号';
      return;
    }

    if (!this.verificationCode || this.verificationCode.length !== 6) {
      this.errorMessage = '请输入6位验证码';
      return;
    }

    // 如果是注册模式，先检查手机号是否已存在
    if (this.isRegisterMode) {
      try {
        const checkRequest = http.createHttp();
        const checkResponse = await checkRequest.request(
          `${this.API_BASE}/auth/check-phone?phone=${this.phoneInput}`,
          {
            method: http.RequestMethod.GET,
            connectTimeout: 10000,
            readTimeout: 10000
          }
        );

        if (checkResponse.responseCode === 200) {
          const checkResult = JSON.parse(checkResponse.result as string) as CheckPhoneResponse;
          if (checkResult.exists) {
            this.errorMessage = '该手机号已注册，请直接登录';
            checkRequest.destroy();
            // 自动切换到登录模式
            this.isRegisterMode = false;
            this.registerNickname = '';
            this.registerEmail = '';
            return;
          }
        }
        checkRequest.destroy();
      } catch (error) {
        this.errorMessage = '网络错误，请检查网络连接';
        return;
      }
    }

    this.isLoggingIn = true;
    this.errorMessage = '';

    try {
      const httpRequest = http.createHttp();
      const response = await httpRequest.request(
        `${this.API_BASE}/auth/login`,
        {
          method: http.RequestMethod.POST,
          header: { 'Content-Type': 'application/json' },
          extraData: JSON.stringify({
            phone: this.phoneInput,
            code: this.verificationCode,
            platform: 'harmony',
            app_version: '1.0.0'
          }),
          connectTimeout: 30000,
          readTimeout: 30000
        }
      );

      if (response.responseCode === 200) {
        const result = JSON.parse(response.result as string) as LoginResult;
        await this.handleLoginSuccess(result);
        
        // 如果是注册模式且填写了昵称或邮箱，更新用户信息
        if (this.isRegisterMode && (this.registerNickname || this.registerEmail)) {
          await this.updateUserInfoAfterRegister(result.token);
        }
      } else {
        const errorResult = JSON.parse(response.result as string) as ErrorResponse;
        this.errorMessage = errorResult.detail || '登录失败，请重试';
      }
      httpRequest.destroy();
    } catch (error) {
      this.errorMessage = '网络错误，请检查网络连接';
    } finally {
      this.isLoggingIn = false;
    }
  }

  // 注册后更新用户信息
  async updateUserInfoAfterRegister(token: string): Promise<void> {
    try {
      const updateData: Record<string, string> = {};
      if (this.registerNickname) {
        updateData.nickname = this.registerNickname;
      }
      if (this.registerEmail) {
        updateData.email = this.registerEmail;
      }

      const httpRequest = http.createHttp();
      await httpRequest.request(
        `${this.API_BASE}/auth/user/profile`,
        {
          method: http.RequestMethod.PUT,
          header: {
            'Content-Type': 'application/json',
            'Authorization': `Bearer ${token}`
          },
          extraData: JSON.stringify(updateData),
          connectTimeout: 30000,
          readTimeout: 30000
        }
      );
      httpRequest.destroy();
    } catch (error) {
      // 更新失败不影响登录流程
    }
  }

  // 处理登录成功
  async handleLoginSuccess(result: LoginResult): Promise<void> {
    this.isLoggedIn = true;

    // 保存登录状态
    if (this.authPrefs) {
      await this.authPrefs.put('isLoggedIn', true);
      await this.authPrefs.put('token', result.token);
      await this.authPrefs.put('phone', result.phone);
      await this.authPrefs.flush();
    }
    
    // 刷新 AuthService 状态，确保后续 API 请求使用正确的 Token
    await authService.refreshAuthState();

    // 更新 dataManager
    if (result.nickname) {
      await dataManager.setUserName(result.nickname);
      this.userName = result.nickname;
    }
    if (result.phone) {
      await dataManager.setUserPhone(result.phone);
      this.phone = result.phone;
    }

    // 保存会员状态
    await dataManager.setIsPro(result.is_pro);
    this.isPro = result.is_pro;

    // 解析求职意向详情
    if (result.job_intention_detail) {
      const detail = result.job_intention_detail as Record<string, Object>;
      const intention = dataManager.jobIntention ?? new JobIntention();
      if (detail.job_type) {
        intention.jobType = detail.job_type as JobType;
      }
      if (detail.work_cities) {
        intention.workCities = (detail.work_cities as string[]).slice();
      }
      if (detail.position !== undefined && detail.position !== null) {
        intention.position = detail.position as string;
      }
      intention.salaryRange = new SalaryRange((detail.salary_min as number) ?? 0, (detail.salary_max as number) ?? 0);
      intention.customSalary = (detail.custom_salary as string) ?? '';
      intention.industry = (detail.industry as string) ?? '';
      intention.customIndustry = (detail.custom_industry as string) ?? '';
      if (detail.industries) {
        intention.industries = (detail.industries as string[]).slice();
      }
      intention.updatedAt = new Date();
      await dataManager.setJobIntention(intention);
    }

    // 重置状态
    this.showPhoneLogin = false;
    this.phoneInput = '';
    this.passwordInput = '';
    this.passwordConfirmInput = '';
    this.verificationCode = '';
    this.registerUsername = '';
    this.registerNickname = '';
    this.registerEmail = '';
    this.isRegisterMode = false;
    this.isCodeMode = true;

    await this.loadUserData();

    // 触发全局刷新
    const trigger = AppStorage.get<number>('profileRefreshTrigger') || 0;
    AppStorage.setOrCreate('profileRefreshTrigger', trigger + 1);
  }

  @Builder
  PhoneLoginView() {
    Column() {
      // 表单内容区域
      Column() {
        if (this.errorMessage) {
          Text(this.errorMessage)
            .fontSize(13)
            .fontColor('#FF3B30')
            .margin({ bottom: 16 })
        }

        // 注册模式下显示额外字段（昵称、邮箱）
        if (this.isRegisterMode) {
          // 昵称输入（选填）
          Column() {
            Row() {
              Text('昵称')
                .fontSize(14)
                .fontColor(AppColors.TEXT_SECONDARY)
              Text('（选填，应用内显示名称）')
                .fontSize(12)
                .fontColor(AppColors.TEXT_TERTIARY)
            }
            .margin({ bottom: 8 })

            TextInput({ placeholder: '请输入昵称', text: this.registerNickname })
              .width('100%')
              .height(48)
              .fontSize(16)
              .backgroundColor(AppColors.BACKGROUND_TERTIARY)
              .borderRadius(12)
              .padding({ left: 16, right: 16 })
              .onChange((value: string) => {
                this.registerNickname = value;
              })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .margin({ top: 16 })

          // 邮箱输入（选填）
          Column() {
            Row() {
              Text('邮箱')
                .fontSize(14)
                .fontColor(AppColors.TEXT_SECONDARY)
              Text('（选填）')
                .fontSize(12)
                .fontColor(AppColors.TEXT_TERTIARY)
            }
            .margin({ bottom: 8 })

            TextInput({ placeholder: '请输入邮箱', text: this.registerEmail })
              .width('100%')
              .height(48)
              .fontSize(16)
              .backgroundColor(AppColors.BACKGROUND_TERTIARY)
              .borderRadius(12)
              .padding({ left: 16, right: 16 })
              .type(InputType.Email)
              .onChange((value: string) => {
                this.registerEmail = value;
              })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .margin({ top: 16 })
        }

        // 手机号输入
        Column() {
          Row() {
            Text('手机号')
              .fontSize(14)
              .fontColor(AppColors.TEXT_SECONDARY)
            if (this.isRegisterMode) {
              Text('（必填）')
                .fontSize(12)
                .fontColor('#FF3B30')
            }
          }
          .margin({ bottom: 8 })

          TextInput({ placeholder: '请输入手机号', text: this.phoneInput })
            .width('100%')
            .height(48)
            .fontSize(16)
            .backgroundColor(AppColors.BACKGROUND_TERTIARY)
            .borderRadius(12)
            .padding({ left: 16, right: 16 })
            .type(InputType.PhoneNumber)
            .maxLength(11)
            .onChange((value: string) => {
              this.phoneInput = value;
            })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .margin({ top: 16 })

        // 验证码或密码输入
        if (this.isRegisterMode || this.isCodeMode) {
          // 验证码输入（注册模式和验证码登录模式都显示）
          Column() {
            Row() {
              Text('验证码')
                .fontSize(14)
                .fontColor(AppColors.TEXT_SECONDARY)
              if (this.isRegisterMode) {
                Text('（必填）')
                  .fontSize(12)
                  .fontColor('#FF3B30')
              }
            }
            .margin({ bottom: 8 })

            Row() {
              TextInput({ placeholder: '请输入6位验证码', text: this.verificationCode })
                .layoutWeight(1)
                .height(48)
                .fontSize(16)
                .backgroundColor(AppColors.BACKGROUND_TERTIARY)
                .borderRadius(12)
                .padding({ left: 16, right: 16 })
                .type(InputType.Number)
                .maxLength(6)
                .onChange((value: string) => {
                  this.verificationCode = value;
                })

              Button(this.countdown > 0 ? `${this.countdown}秒` : '获取验证码')
                .height(48)
                .fontSize(14)
                .fontColor(this.countdown > 0 ? AppColors.TEXT_DISABLED : '#007AFF')
                .backgroundColor(this.countdown > 0 ? AppColors.BACKGROUND_TERTIARY : '#E1F0FF')
                .borderRadius(12)
                .margin({ left: 8 })
                .padding({ left: 16, right: 16 })
                .enabled(this.countdown === 0 && !this.isLoggingIn)
                .onClick(() => {
                  this.sendVerificationCode();
                })
            }
            .width('100%')

            // 提示信息
            if (!this.isRegisterMode) {
              Text('未注册的手机号验证后将自动创建账号')
                .fontSize(12)
                .fontColor(AppColors.TEXT_TERTIARY)
                .margin({ top: 8 })
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .margin({ top: 16 })
        } else {
          // 密码输入（仅密码登录模式）
          Column() {
            Row() {
              Text('密码')
                .fontSize(14)
                .fontColor(AppColors.TEXT_SECONDARY)
            }
            .margin({ bottom: 8 })

            TextInput({ placeholder: '请输入密码', text: this.passwordInput })
              .width('100%')
              .height(48)
              .fontSize(16)
              .backgroundColor(AppColors.BACKGROUND_TERTIARY)
              .borderRadius(12)
              .padding({ left: 16, right: 16 })
              .type(InputType.Password)
              .maxLength(32)
              .onChange((value: string) => {
                this.passwordInput = value;
              })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .margin({ top: 16 })
        }

        // 确认密码（仅注册模式）
        if (this.isRegisterMode) {
          Column() {
            Row() {
              Text('确认密码')
                .fontSize(14)
                .fontColor(AppColors.TEXT_SECONDARY)
              Text('（必填）')
                .fontSize(12)
                .fontColor('#FF3B30')
            }
            .margin({ bottom: 8 })

            TextInput({ placeholder: '请再次输入密码', text: this.passwordConfirmInput })
              .width('100%')
              .height(48)
              .fontSize(16)
              .backgroundColor(AppColors.BACKGROUND_TERTIARY)
              .borderRadius(12)
              .padding({ left: 16, right: 16 })
              .type(InputType.Password)
              .maxLength(32)
              .onChange((value: string) => {
                this.passwordConfirmInput = value;
              })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .margin({ top: 16 })
        }

        // 登录/注册按钮
        Button(this.isLoggingIn ? '处理中...' : (this.isRegisterMode ? '注册' : '登录'))
          .width('100%')
          .height(48)
          .fontSize(16)
          .fontColor('#FFFFFF')
          .backgroundColor(this.isLoggingIn ? '#CCCCCC' : '#007AFF')
          .borderRadius(24)
          .margin({ top: 32 })
          .enabled(!this.isLoggingIn)
          .onClick(() => {
            // 注册和验证码登录都使用 loginWithCode
            if (this.isRegisterMode || this.isCodeMode) {
              this.loginWithCode();
            } else {
              // 密码登录
              this.handlePhoneLogin();
            }
          })

        // 切换验证码/密码登录 和 切换登录/注册 - 优化布局
        Column() {
          // 切换验证码/密码登录（仅登录模式）
          if (!this.isRegisterMode) {
            Button(this.isCodeMode ? '使用密码登录' : '使用验证码登录')
              .width('100%')
              .height(44)
              .fontSize(15)
              .fontColor('#007AFF')
              .backgroundColor('transparent')
              .border({ width: 1, color: '#007AFF', radius: 12 })
              .onClick(() => {
                this.isCodeMode = !this.isCodeMode;
                this.errorMessage = '';
                this.verificationCode = '';
                this.passwordInput = '';
              })
          }

          // 切换登录/注册
          Row() {
            Text(this.isRegisterMode ? '已有账号？' : '没有账号？')
              .fontSize(14)
              .fontColor(AppColors.TEXT_SECONDARY)
            Text(this.isRegisterMode ? '去登录' : '去注册')
              .fontSize(14)
              .fontColor('#007AFF')
              .fontWeight(FontWeight.Medium)
              .onClick(() => {
                this.isRegisterMode = !this.isRegisterMode;
                this.errorMessage = '';
                // 清空字段
                if (!this.isRegisterMode) {
                  this.registerUsername = '';
                  this.registerNickname = '';
                  this.registerEmail = '';
                  this.passwordConfirmInput = '';
                  this.isCodeMode = true; // 切回登录时默认使用验证码
                }
                this.verificationCode = '';
                this.passwordInput = '';
              })
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
          .margin({ top: this.isRegisterMode ? 16 : 12 })
        }
        .width('100%')
        .margin({ top: 20 })

        // 用户协议和隐私政策勾选
        Blank()

        Row() {
          Checkbox()
            .select(this.isPhoneAgreementChecked)
            .selectedColor('#007AFF')
            .onChange((value: boolean) => {
              this.isPhoneAgreementChecked = value;
            })
            .width(16)
            .height(16)

          Text('我已阅读并同意')
            .fontSize(12)
            .fontColor(AppColors.TEXT_TERTIARY)
            .margin({ left: 8 })

          Text('《用户协议》')
            .fontSize(12)
            .fontColor('#007AFF')
            .onClick(() => {
              this.openUrl('https://stevyin.com/jobpal/terms');
            })

          Text('和')
            .fontSize(12)
            .fontColor(AppColors.TEXT_TERTIARY)

          Text('《隐私政策》')
            .fontSize(12)
            .fontColor('#007AFF')
            .onClick(() => {
              this.openUrl('https://stevyin.com/jobpal/privacy');
            })
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .margin({ bottom: 40 })
      }
      .width('100%')
      .height('100%')
      .padding({ left: 24, right: 24 })
    }
    .width('100%')
    .height('100%')
  }

  private isTestAccountPasswordLogin(phone: string, password: string): boolean {
    return phone === this.TEST_PHONE_LOGIN_ACCOUNT && password === this.TEST_PHONE_LOGIN_ACCOUNT;
  }

  async handlePhoneLogin(): Promise<void> {
    // 登录模式下校验是否已勾选协议（注册模式不需要）
    if (!this.isRegisterMode && !this.isPhoneAgreementChecked) {
      this.errorMessage = '请先阅读并同意用户协议和隐私政策';
      return;
    }

    // 验证手机号格式
    const phoneRegex = /^1[3-9]\d{9}$/;
    const isTestCredential = !this.isRegisterMode &&
      this.isTestAccountPasswordLogin(this.phoneInput, this.passwordInput);
    if (!isTestCredential && (!this.phoneInput || !phoneRegex.test(this.phoneInput))) {
      this.errorMessage = '请输入正确的手机号';
      return;
    }
    
    // 验证密码
    if (!this.passwordInput || this.passwordInput.length < 6) {
      this.errorMessage = '密码至少6位';
      return;
    }
    
    // 注册模式额外验证
    if (this.isRegisterMode) {
      // 验证确认密码
      if (this.passwordInput !== this.passwordConfirmInput) {
        this.errorMessage = '两次输入的密码不一致';
        return;
      }
      
      // 验证邮箱格式（如果填写了）
      if (this.registerEmail) {
        const emailRegex = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
        if (!emailRegex.test(this.registerEmail)) {
          this.errorMessage = '请输入正确的邮箱格式';
          return;
        }
      }
    }

    this.isLoggingIn = true;
    this.errorMessage = '';

    try {
      const httpRequest = http.createHttp();
      const endpoint = this.isRegisterMode ? '/auth/phone-register' : '/auth/phone-login';
      
      // 构建请求数据
      const requestData: Record<string, string> = {};
      requestData.phone = this.phoneInput;
      requestData.password = this.passwordInput;
      requestData.platform = 'harmony';
      requestData.app_version = '1.0.0';
      
      // 注册时添加额外字段
      if (this.isRegisterMode) {
        if (this.registerUsername) {
          requestData.username = this.registerUsername;
        }
        if (this.registerNickname) {
          requestData.nickname = this.registerNickname;
        }
        if (this.registerEmail) {
          requestData.email = this.registerEmail;
        }
      }
      
      const response = await httpRequest.request(
        `${this.API_BASE}${endpoint}`,
        {
          method: http.RequestMethod.POST,
          header: {
            'Content-Type': 'application/json'
          },
          extraData: JSON.stringify(requestData),
          connectTimeout: 30000,
          readTimeout: 30000
        }
      );

      if (response.responseCode === 200) {
        const result = JSON.parse(response.result as string) as LoginResult;
        this.isLoggedIn = true;

        // 保存登录状态
        if (this.authPrefs) {
          await this.authPrefs.put('isLoggedIn', true);
          await this.authPrefs.put('token', result.token);
          await this.authPrefs.put('phone', result.phone);
          await this.authPrefs.flush();
        }

        // 更新 dataManager
        if (result.nickname) {
          await dataManager.setUserName(result.nickname);
          this.userName = result.nickname;
        }
        if (result.phone) {
          await dataManager.setUserPhone(result.phone);
          this.phone = result.phone;
        }

        // 重置状态
        this.showPhoneLogin = false;
        this.phoneInput = '';
        this.passwordInput = '';
        this.passwordConfirmInput = '';
        this.registerUsername = '';
        this.registerNickname = '';
        this.registerEmail = '';
        this.isRegisterMode = false;

        // 触发全局刷新
        const trigger = AppStorage.get<number>('profileRefreshTrigger') || 0;
        AppStorage.setOrCreate('profileRefreshTrigger', trigger + 1);

      } else {
        // 处理非200响应
        if (response.responseCode === 404) {
          this.errorMessage = '服务暂不可用，请稍后重试';
        } else {
          try {
            const errorResult: Record<string, string> = JSON.parse(response.result as string);
            const errorDetail = errorResult.detail || '操作失败，请重试';
            // 检查是否是手机号已注册的错误
            if (errorDetail.includes('已注册') || errorDetail.includes('请直接登录')) {
              this.errorMessage = '该手机号已注册';
              // 自动切换到登录模式
              this.isRegisterMode = false;
              this.passwordConfirmInput = '';
              this.registerNickname = '';
              this.registerEmail = '';
            } else {
              this.errorMessage = errorDetail;
            }
          } catch (e) {
            this.errorMessage = '服务器响应异常，请稍后重试';
          }
        }
      }
    } catch (error) {
      this.errorMessage = '网络错误，请检查网络连接';
    } finally {
      this.isLoggingIn = false;
    }
  }

  @Builder
  SectionHeader(title: string) {
    Text(title)
      .fontSize(13)
      .fontColor(AppColors.TEXT_TERTIARY)
      .margin({ bottom: 8, left: 4 })
  }

  @Builder
  SettingItemNavigate(title: string, field: string) {
    Row() {
      Text(title)
        .fontSize(16)
        .fontColor(AppColors.TEXT_PRIMARY)
        .width(80)

      // 直接在这里计算显示值，而不是通过方法调用
      Text((() => {
        let value = '';
        switch (field) {
          case 'userName':
            value = this.userName || '未设置';
            break;
          case 'phone':
            value = this.phone || '未设置';
            break;
          case 'email':
            value = this.email || '未设置';
            break;
          default:
            value = '未设置';
        }
        return value;
      })())
        .fontSize(16)
        .fontColor((() => {
          let value = '';
          switch (field) {
            case 'userName':
              value = this.userName || '未设置';
              break;
            case 'phone':
              value = this.phone || '未设置';
              break;
            case 'email':
              value = this.email || '未设置';
              break;
            default:
              value = '未设置';
          }
          return value === '未设置' ? '#999999' : '#333333';
        })())
        .layoutWeight(1)
        .textAlign(TextAlign.End)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      Image($r('sys.symbol.chevron_right'))
        .width(14)
        .height(14)
        .fillColor('#C7C7CC')
        .margin({ left: 8 })
    }
    .width('100%')
    .height(52)
    .padding({ left: 16, right: 16 })
    .onClick(() => {
      let value = '';
      switch (field) {
        case 'userName':
          value = this.userName || '未设置';
          break;
        case 'phone':
          value = this.phone || '未设置';
          break;
        case 'email':
          value = this.email || '未设置';
          break;
        default:
          value = '未设置';
      }
      router.pushUrl({
        url: 'pages/profile/EditFieldPage',
        params: {
          field: field,
          title: title,
          value: value === '未设置' ? '' : value
        } as EditFieldParams
      });
    })
  }

  @Builder
  JobIntentionRow() {
    Row() {
      Text('求职意向')
        .fontSize(16)
        .fontColor(AppColors.TEXT_PRIMARY)
        .width(80)

      // 直接计算显示值，确保响应式更新
      Text(this.getJobIntentionSummary())
        .fontSize(16)
        .fontColor(this.getJobIntentionSummary() === '未设置' ? '#999999' : '#333333')
        .layoutWeight(1)
        .textAlign(TextAlign.End)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      Image($r('sys.symbol.chevron_right'))
        .width(14)
        .height(14)
        .fillColor('#C7C7CC')
        .margin({ left: 8 })
    }
    .width('100%')
    .height(52)
    .padding({ left: 16, right: 16 })
    .onClick(() => {
      router.pushUrl({ url: 'pages/profile/JobIntentionPage' });
    })
  }

  @Builder
  AIConsentSettingItem() {
    Column() {
      // AI 功能开关
      Row() {
        Column({ space: 4 }) {
          Text('AI 功能')
            .fontSize(16)
            .fontColor(AppColors.TEXT_PRIMARY)
          
          if (this.aiConsent && this.aiConsentDate) {
            Text(`已授权 · ${this.formatConsentDate(this.aiConsentDate)}`)
              .fontSize(12)
              .fontColor(AppColors.TEXT_TERTIARY)
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Toggle({ type: ToggleType.Switch, isOn: this.aiConsent })
          .selectedColor(AppColors.PRIMARY)
          .onChange((isOn: boolean) => {
            this.toggleAIConsent(isOn);
          })
      }
      .width('100%')
      .height(60)
      .padding({ left: 16, right: 16 })

      Divider().color(AppColors.SEPARATOR).margin({ left: 16 })

      // AI 服务提供商信息
      Row() {
        Text('AI 服务提供商')
          .fontSize(14)
          .fontColor(AppColors.TEXT_SECONDARY)
        
        Blank()
        
        Text('阿里云通义千问')
          .fontSize(14)
          .fontColor(AppColors.TEXT_TERTIARY)
      }
      .width('100%')
      .height(44)
      .padding({ left: 16, right: 16 })
    }
    .width('100%')
  }

  // 格式化同意日期
  formatConsentDate(dateStr: string): string {
    try {
      const date = new Date(dateStr);
      const year = date.getFullYear();
      const month = (date.getMonth() + 1).toString().padStart(2, '0');
      const day = date.getDate().toString().padStart(2, '0');
      return `${year}/${month}/${day}`;
    } catch (e) {
      return '';
    }
  }

  getJobIntentionSummary(): string {
    const intention = dataManager.jobIntention;
    const parts: string[] = [];

    if (intention) {
      // 求职类型（非全职时显示）
      if (intention.jobType && intention.jobType !== JobType.FULL_TIME) {
        parts.push(intention.getJobTypeText());
      }
      
      // 期望职位
      if (intention.position) {
        parts.push(intention.position);
      }
      
      // 工作城市
      if (intention.workCities.length > 0) {
        parts.push(intention.workCities.length <= 2 ? intention.workCities.join('、') : intention.workCities[0] + '等');
      }
      
      // 薪资要求
      if (intention.customSalary) {
        parts.push(intention.customSalary);
      } else if (intention.salaryRange.min > 0 || intention.salaryRange.max > 0) {
        parts.push(intention.getSalaryText());
      }

      // 期望行业（优先显示自定义行业，然后是industries数组，最后是单个industry）
      if (intention.customIndustry) {
        parts.push(intention.customIndustry);
      } else if (intention.industries && intention.industries.length > 0) {
        // 过滤掉"不限"
        const validIndustries = intention.industries.filter(ind => ind !== '不限');
        if (validIndustries.length > 0) {
          parts.push(validIndustries.length <= 2 ? validIndustries.join('、') : validIndustries[0] + '等');
        }
      } else if (intention.industry && intention.industry !== '不限') {
        parts.push(intention.industry);
      }
    }
    return parts.join(' · ') || '未设置';
  }
}

interface LoginResult {
  success: boolean;
  message: string;
  user_id: number;
  anonymous_id: string;
  phone: string;
  nickname: string | null;
  job_intention?: string | null;
  job_intention_detail?: JobIntentionDetailResponse | null;
  is_pro: boolean;
  token: string;
}

interface JobIntentionDetailResponse {
  job_type?: string;
  work_cities?: string[];
  position?: string;
  salary_min?: number;
  salary_max?: number;
  custom_salary?: string;
  industry?: string;
  custom_industry?: string;
}

interface SendCodeResponse {
  success: boolean;
  message: string;
  expires_in?: number;
}

interface ErrorResponse {
  detail: string;
}

interface CheckPhoneResponse {
  exists: boolean;
  phone: string;
}
