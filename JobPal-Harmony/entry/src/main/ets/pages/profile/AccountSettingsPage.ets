import { router } from '@kit.ArkUI';
import { http } from '@kit.NetworkKit';
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { authentication, loginComponentManager, LoginWithHuaweiIDButton } from '@kit.AccountKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct AccountSettingsPageEntry {
  @State isLoggedIn: boolean = false;
  @State phone: string = '';
  @State maskedPhone: string = '';
  @State nickname: string = '';
  @State quickLoginAnonymousPhone: string = '';
  @State isLoggingIn: boolean = false;
  @State errorMessage: string = '';
  @State isAgreementChecked: boolean = false;

  private authPrefs: preferences.Preferences | null = null;
  private readonly API_BASE = 'http://120.55.96.42:8000/api';
  private loginController: loginComponentManager.LoginWithHuaweiIDButtonController = new loginComponentManager.LoginWithHuaweiIDButtonController()
    .setAgreementStatus(loginComponentManager.AgreementStatus.NOT_ACCEPTED)
    .onClickEvent((error: BusinessError) => {
      console.info(`[HW_LOGIN] onClickEvent 触发`);
      if (error) {
        console.error(`[HW_LOGIN] onClickEvent 错误: code=${error.code}, msg=${error.message}`);
      }
    })
    .onClickLoginWithHuaweiIDButton((error: BusinessError, response: loginComponentManager.HuaweiIDCredential) => {
      console.info(`[HW_LOGIN] onClickLoginWithHuaweiIDButton 回调触发`);
      if (error) {
        console.error(`[HW_LOGIN] 登录错误: code=${error.code}, msg=${error.message}, data=${JSON.stringify(error)}`);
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
      console.info(`[HW_LOGIN] 华为登录响应: ${JSON.stringify(response)}`);
      if (response) {
        this.handleHuaweiLoginSuccess(response);
      } else {
        console.error(`[HW_LOGIN] response 为空`);
        this.errorMessage = '登录失败，未获取到凭证';
      }
    });

  async aboutToAppear(): Promise<void> {
    await this.loadAuthState();
    if (!this.isLoggedIn) {
      this.getQuickLoginAnonymousPhone();
    }
  }

  aboutToDisappear(): void {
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

  getQuickLoginAnonymousPhone(): void {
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
      console.error('[HW_LOGIN] getQuickLoginAnonymousPhone error:', JSON.stringify(e));
    }
  }

  async handleHuaweiLoginSuccess(credential: loginComponentManager.HuaweiIDCredential): Promise<void> {
    this.isLoggingIn = true;
    this.errorMessage = '';

    const authCode = credential.authorizationCode;
    const openID = credential.openID;
    const unionID = credential.unionID;

    console.info(`[HW_LOGIN] 华为登录成功，开始调用后端 | openID=${openID}`);

    const url = `${this.API_BASE}/auth/huawei-login`;
    const body = JSON.stringify({
      authorization_code: authCode,
      open_id: openID,
      union_id: unionID,
      anonymous_id: dataManager.anonymousId,
      platform: 'harmony',
      app_version: '1.0.0'
    });

    try {
      const httpRequest = http.createHttp();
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

      console.info(`[HW_LOGIN] 后端响应 | code=${response.responseCode}`);

      if (response.responseCode === 200) {
        const result = JSON.parse(response.result as string) as LoginResult;
        this.isLoggedIn = true;
        this.phone = result.phone || '';
        this.nickname = result.nickname || '华为用户';
        if (this.phone) {
          this.maskedPhone = this.phone.substring(0, 3) + '****' + this.phone.substring(7);
        }

        if (this.authPrefs) {
          await this.authPrefs.put('token', result.token);
          await this.authPrefs.put('openId', openID);
          await this.authPrefs.put('unionId', unionID);
        }
        await this.saveAuthState();
        console.info('[HW_LOGIN] 登录完成');
      } else {
        try {
          const errorResult = JSON.parse(response.result as string) as ErrorResult;
          this.errorMessage = errorResult.detail || '登录失败，请稍后重试';
        } catch (e) {
          this.errorMessage = '登录失败，请稍后重试';
        }
      }
      httpRequest.destroy();
    } catch (error) {
      console.error(`[HW_LOGIN] 网络错误: ${JSON.stringify(error)}`);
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
      await this.authPrefs.delete('openId');
      await this.authPrefs.delete('unionId');
    }
    await this.saveAuthState();
    this.getQuickLoginAnonymousPhone();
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
        .margin({ bottom: 8 })

      if (this.quickLoginAnonymousPhone) {
        Text(this.quickLoginAnonymousPhone)
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor('#000000')
          .margin({ bottom: 16 })
      }

      if (this.errorMessage) {
        Text(this.errorMessage)
          .fontSize(14)
          .fontColor('#FF3B30')
          .margin({ bottom: 12 })
      }

      LoginWithHuaweiIDButton({
        params: {
          style: loginComponentManager.Style.BUTTON_RED,
          extraStyle: {
            buttonStyle: new loginComponentManager.ButtonStyle().loadingStyle({ show: true })
          },
          borderRadius: 24,
          supportDarkMode: true
        },
        controller: this.loginController
      })
        .width('100%')
        .height(48)

      Row() {
        Checkbox()
          .select(this.isAgreementChecked)
          .selectedColor('#0088FF')
          .onChange((value: boolean) => {
            this.isAgreementChecked = value;
            this.loginController.setAgreementStatus(
              value ? loginComponentManager.AgreementStatus.ACCEPTED : loginComponentManager.AgreementStatus.NOT_ACCEPTED
            );
          })
          .width(16)
          .height(16)

        Text() {
          Span('我已阅读并同意')
            .fontSize(12)
            .fontColor('#999999')
          Span('《用户协议》')
            .fontSize(12)
            .fontColor('#0088FF')
            .onClick(() => {
              router.pushUrl({ url: 'pages/profile/AgreementPage', params: { type: 'user' } });
            })
          Span('和')
            .fontSize(12)
            .fontColor('#999999')
          Span('《隐私政策》')
            .fontSize(12)
            .fontColor('#0088FF')
            .onClick(() => {
              router.pushUrl({ url: 'pages/profile/AgreementPage', params: { type: 'privacy' } });
            })
        }
        .margin({ left: 8 })
      }
      .width('100%')
      .margin({ top: 16 })
      .justifyContent(FlexAlign.Center)

      if (this.isLoggingIn) {
        Row() {
          LoadingProgress()
            .width(20)
            .height(20)
            .color('#0088FF')
          Text('登录中...')
            .fontSize(14)
            .fontColor('#666666')
            .margin({ left: 8 })
        }
        .margin({ top: 16 })
      }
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
