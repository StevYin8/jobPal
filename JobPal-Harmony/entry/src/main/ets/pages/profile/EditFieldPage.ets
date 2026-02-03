import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { dataManager } from '../../services/DataManager';
import { http } from '@kit.NetworkKit';
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';

interface EditFieldParams {
  field: string;
  title: string;
  value: string;
}

interface SendCodeResponse {
  success: boolean;
  message: string;
  expires_in?: number;
}

interface UpdatePhoneResponse {
  success: boolean;
  message: string;
}

interface ErrorResponse {
  detail: string;
}

@Entry
@Component
struct EditFieldPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @State field: string = '';
  @State title: string = '';
  @State inputValue: string = '';
  @State isSaving: boolean = false;
  @State errorMessage: string = '';
  
  // 手机号验证相关状态
  @State verificationCode: string = '';
  @State countdown: number = 0;
  @State isSendingCode: boolean = false;
  
  private countdownTimer: number = -1;
  private readonly API_BASE = 'http://120.55.96.42:8000/api';
  private authPrefs: preferences.Preferences | null = null;
  private deviceId: string = '';  // 风控用设备ID

  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }

  async aboutToAppear(): Promise<void> {
    const params = router.getParams() as EditFieldParams;
    if (params) {
      this.field = params.field || '';
      this.title = params.title || '';
      this.inputValue = params.value || '';
    }
    
    // 加载认证信息和设备ID
    try {
      const context = getContext(this) as common.UIAbilityContext;
      this.authPrefs = await preferences.getPreferences(context, 'auth_settings');
      await this.loadDeviceId(context);
    } catch (error) {
      console.error('Load auth prefs error:', JSON.stringify(error));
    }
  }

  // 加载或生成设备ID（风控用）
  async loadDeviceId(context: common.UIAbilityContext): Promise<void> {
    try {
      const devicePrefs = await preferences.getPreferences(context, 'device_settings');
      let storedId = await devicePrefs.get('device_id', '') as string;
      if (!storedId) {
        storedId = util.generateRandomUUID();
        await devicePrefs.put('device_id', storedId);
        await devicePrefs.flush();
      }
      this.deviceId = storedId;
    } catch (error) {
      this.deviceId = util.generateRandomUUID();
    }
  }

  aboutToDisappear(): void {
    if (this.countdownTimer !== -1) {
      clearInterval(this.countdownTimer);
    }
  }

  getPlaceholder(): string {
    switch (this.field) {
      case 'userName': return '请输入用户名';
      case 'userTitle': return '如：产品经理、前端工程师、UI设计师';
      case 'phone': return '请输入新手机号';
      case 'email': return '请输入邮箱地址';
      default: return '请输入';
    }
  }

  getInputType(): InputType {
    switch (this.field) {
      case 'phone': return InputType.PhoneNumber;
      case 'email': return InputType.Email;
      default: return InputType.Normal;
    }
  }

  // 发送验证码
  async sendVerificationCode(): Promise<void> {
    // 验证手机号格式
    const phoneRegex = /^1[3-9]\d{9}$/;
    if (!this.inputValue || !phoneRegex.test(this.inputValue)) {
      this.errorMessage = '请输入正确的手机号';
      return;
    }

    if (this.countdown > 0) {
      return;
    }

    this.isSendingCode = true;
    this.errorMessage = '';

    // 确保 deviceId 已加载
    if (!this.deviceId) {
      const context = getContext(this) as common.UIAbilityContext;
      await this.loadDeviceId(context);
    }

    try {
      const httpRequest = http.createHttp();
      const response = await httpRequest.request(
        `${this.API_BASE}/auth/send-code`,
        {
          method: http.RequestMethod.POST,
          header: {
            'Content-Type': 'application/json',
            'X-Device-ID': this.deviceId  // 风控：携带设备指纹
          },
          extraData: JSON.stringify({ phone: this.inputValue }),
          connectTimeout: 10000,
          readTimeout: 10000
        }
      );

      if (response.responseCode === 200) {
        const result = JSON.parse(response.result as string) as SendCodeResponse;
        if (result.success) {
          this.startCountdown();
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
      this.isSendingCode = false;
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

  async saveAndGoBack(): Promise<void> {
    this.isSaving = true;
    this.errorMessage = '';
    const trimmedValue = this.inputValue.trim();
    
    try {
      // 手机号需要验证码验证
      if (this.field === 'phone') {
        await this.updatePhoneWithVerification();
        return;
      }
      
      // 其他字段直接保存
      switch (this.field) {
        case 'userName':
          if (trimmedValue.length > 0) {
            await dataManager.setUserName(trimmedValue);
          } else {
            this.errorMessage = '用户名不能为空';
            this.isSaving = false;
            return;
          }
          break;
        case 'userTitle':
          await dataManager.setUserTitle(trimmedValue);
          break;
        case 'email':
          // 验证邮箱格式
          if (trimmedValue.length > 0) {
            const emailRegex = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
            if (!emailRegex.test(trimmedValue)) {
              this.errorMessage = '请输入正确的邮箱格式';
              this.isSaving = false;
              return;
            }
          }
          await dataManager.setUserEmail(trimmedValue);
          break;
      }
      await dataManager.syncUserProfile();
      router.back();
    } catch (error) {
      console.error('Save field error:', JSON.stringify(error));
      this.errorMessage = '保存失败，请重试';
    } finally {
      this.isSaving = false;
    }
  }

  // 使用验证码更新手机号
  async updatePhoneWithVerification(): Promise<void> {
    const trimmedPhone = this.inputValue.trim();
    
    // 验证手机号格式
    const phoneRegex = /^1[3-9]\d{9}$/;
    if (!trimmedPhone || !phoneRegex.test(trimmedPhone)) {
      this.errorMessage = '请输入正确的手机号';
      this.isSaving = false;
      return;
    }

    // 验证验证码
    if (!this.verificationCode || this.verificationCode.length !== 6) {
      this.errorMessage = '请输入6位验证码';
      this.isSaving = false;
      return;
    }

    try {
      // 获取token
      let token = '';
      if (this.authPrefs) {
        token = await this.authPrefs.get('token', '') as string;
      }

      const httpRequest = http.createHttp();
      const response = await httpRequest.request(
        `${this.API_BASE}/auth/update-phone`,
        {
          method: http.RequestMethod.POST,
          header: {
            'Content-Type': 'application/json',
            'Authorization': `Bearer ${token}`
          },
          extraData: JSON.stringify({
            new_phone: trimmedPhone,
            code: this.verificationCode
          }),
          connectTimeout: 30000,
          readTimeout: 30000
        }
      );

      if (response.responseCode === 200) {
        const result = JSON.parse(response.result as string) as UpdatePhoneResponse;
        if (result.success) {
          // 更新本地数据
          await dataManager.setUserPhone(trimmedPhone);
          await dataManager.syncUserProfile();
          router.back();
        } else {
          this.errorMessage = result.message || '更新失败';
        }
      } else {
        const errorResult = JSON.parse(response.result as string) as ErrorResponse;
        this.errorMessage = errorResult.detail || '更新失败，请重试';
      }
      httpRequest.destroy();
    } catch (error) {
      this.errorMessage = '网络错误，请检查网络连接';
    } finally {
      this.isSaving = false;
    }
  }

  build() {
    Navigation() {
      Column() {
        // 错误提示
        if (this.errorMessage) {
          Text(this.errorMessage)
            .fontSize(13)
            .fontColor('#FF3B30')
            .padding({ left: 16, right: 16, top: 12 })
            .width('100%')
        }

        // 输入区域
        Column() {
          TextInput({ placeholder: this.getPlaceholder(), text: this.inputValue })
            .width('100%')
            .height(52)
            .fontSize(16)
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(0)
            .padding({ left: 16, right: 16 })
            .type(this.getInputType())
            .maxLength(this.field === 'phone' ? 11 : 50)
            .onChange((value: string) => {
              this.inputValue = value;
              this.errorMessage = '';
            })
        }
        .width('100%')
        .backgroundColor(AppColors.BACKGROUND_CARD)
        .margin({ top: 12 })

        // 手机号需要验证码
        if (this.field === 'phone') {
          Column() {
            Row() {
              TextInput({ placeholder: '请输入6位验证码', text: this.verificationCode })
                .layoutWeight(1)
                .height(52)
                .fontSize(16)
                .backgroundColor(AppColors.BACKGROUND_CARD)
                .borderRadius(0)
                .padding({ left: 16, right: 16 })
                .type(InputType.Number)
                .maxLength(6)
                .onChange((value: string) => {
                  this.verificationCode = value;
                  this.errorMessage = '';
                })

              Button(this.countdown > 0 ? `${this.countdown}秒` : '获取验证码')
                .height(36)
                .fontSize(14)
                .fontColor(this.countdown > 0 ? AppColors.TEXT_DISABLED : '#007AFF')
                .backgroundColor(this.countdown > 0 ? AppColors.BACKGROUND_TERTIARY : '#E1F0FF')
                .borderRadius(8)
                .margin({ right: 16 })
                .padding({ left: 12, right: 12 })
                .enabled(this.countdown === 0 && !this.isSendingCode)
                .onClick(() => {
                  this.sendVerificationCode();
                })
            }
            .width('100%')
          }
          .width('100%')
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .margin({ top: 1 })
        }

        // 提示信息
        if (this.field === 'userTitle') {
          Text('填写您期望的职位或职业方向，帮助我们为您推荐更合适的工作机会')
            .fontSize(13)
            .fontColor(AppColors.TEXT_TERTIARY)
            .padding({ left: 16, right: 16, top: 12 })
            .width('100%')
        } else if (this.field === 'userName') {
          Text('用户名将显示在您的个人主页')
            .fontSize(13)
            .fontColor(AppColors.TEXT_TERTIARY)
            .padding({ left: 16, right: 16, top: 12 })
            .width('100%')
        } else if (this.field === 'phone') {
          Text('修改手机号需要验证新手机号')
            .fontSize(13)
            .fontColor(AppColors.TEXT_TERTIARY)
            .padding({ left: 16, right: 16, top: 12 })
            .width('100%')
        } else if (this.field === 'email') {
          Text('邮箱用于接收求职相关通知')
            .fontSize(13)
            .fontColor(AppColors.TEXT_TERTIARY)
            .padding({ left: 16, right: 16, top: 12 })
            .width('100%')
        }

        Blank()

        // 保存按钮
        Button() {
          if (this.isSaving) {
            LoadingProgress()
              .width(20)
              .height(20)
              .color('#FFFFFF')
          } else {
            Text('保存')
              .fontSize(16)
              .fontColor('#FFFFFF')
          }
        }
        .width('100%')
        .height(50)
        .backgroundColor(this.isSaving ? '#99C4FF' : '#007AFF')
        .borderRadius(25)
        .enabled(!this.isSaving)
        .margin({ left: 16, right: 16, bottom: 34 })
        .onClick(() => {
          this.saveAndGoBack();
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.BACKGROUND_SECONDARY)
    }
    .title(this.title)
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }
}
