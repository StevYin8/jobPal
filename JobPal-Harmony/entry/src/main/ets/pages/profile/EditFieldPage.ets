import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { dataManager } from '../../services/DataManager';

interface EditFieldParams {
  field: string;
  title: string;
  value: string;
}

@Entry
@Component
struct EditFieldPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @State field: string = '';
  @State title: string = '';
  @State inputValue: string = '';
  @State isSaving: boolean = false;
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


  aboutToAppear(): void {
    const params = router.getParams() as EditFieldParams;
    if (params) {
      this.field = params.field || '';
      this.title = params.title || '';
      this.inputValue = params.value || '';
    }
  }

  getPlaceholder(): string {
    switch (this.field) {
      case 'userName': return '请输入用户名';
      case 'userTitle': return '如：产品经理、前端工程师、UI设计师';
      case 'phone': return '请输入手机号';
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

  async saveAndGoBack(): Promise<void> {
    this.isSaving = true;
    const trimmedValue = this.inputValue.trim();
    try {
      switch (this.field) {
        case 'userName':
          if (trimmedValue.length > 0) {
            await dataManager.setUserName(trimmedValue);
          }
          break;
        case 'userTitle':
          await dataManager.setUserTitle(trimmedValue);
          break;
        case 'phone':
          await dataManager.setUserPhone(trimmedValue);
          break;
        case 'email':
          await dataManager.setUserEmail(trimmedValue);
          break;
      }
      await dataManager.syncUserProfile();
      router.back();
    } catch (error) {
      console.error('Save field error:', JSON.stringify(error));
    } finally {
      this.isSaving = false;
    }
  }

  build() {
    Navigation() {
      Column() {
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
            .onChange((value: string) => {
              this.inputValue = value;
            })
        }
        .width('100%')
        .backgroundColor(AppColors.BACKGROUND_CARD)
        .margin({ top: 12 })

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
          Text('手机号用于账号安全验证和找回密码')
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
