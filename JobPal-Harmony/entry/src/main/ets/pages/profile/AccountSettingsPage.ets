import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct AccountSettingsPageEntry {
  @State userName: string = '';
  @State userTitle: string = '';
  @State phone: string = '';
  @State email: string = '';
  @State showEditSheet: boolean = false;
  @State editingField: string = '';
  @State editingValue: string = '';
  @State editingPlaceholder: string = '';
  @State isSaving: boolean = false;

  async aboutToAppear(): Promise<void> {
    await this.loadUserData();
  }

  onPageShow(): void {
    this.loadUserData();
  }

  async loadUserData(): Promise<void> {
    try {
      // 先从本地加载
      this.userName = dataManager.userName || '';
      this.userTitle = dataManager.userTitle || '';
      this.email = dataManager.userEmail || '';
      this.phone = dataManager.userPhone || '';

      // 尝试从服务器同步
      await dataManager.loadUserProfileFromServer();

      // 更新UI
      this.userName = dataManager.userName || '';
      this.userTitle = dataManager.userTitle || '';
      this.email = dataManager.userEmail || '';
      this.phone = dataManager.userPhone || '';
    } catch (error) {
      console.error('Load user data error:', JSON.stringify(error));
    }
  }

  openEditSheet(field: string, currentValue: string, placeholder: string): void {
    this.editingField = field;
    this.editingValue = currentValue;
    this.editingPlaceholder = placeholder;
    this.showEditSheet = true;
  }

  async saveEditingField(): Promise<void> {
    this.isSaving = true;
    const trimmedValue = this.editingValue.trim();
    try {
      switch (this.editingField) {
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
      // 同步到后端
      await dataManager.syncUserProfile();
    } catch (error) {
      console.error('Save field error:', JSON.stringify(error));
    } finally {
      this.isSaving = false;
      this.showEditSheet = false;
    }
  }

  getFieldDisplayName(field: string): string {
    switch (field) {
      case 'userName': return '用户名';
      case 'userTitle': return '求职意向';
      case 'phone': return '手机号';
      case 'email': return '邮箱';
      default: return '';
    }
  }

  build() {
    Navigation() {
      Scroll() {
        Column() {
          // 头像区域
          Column() {
            Column() {
              Text(this.userName ? this.userName.charAt(0).toUpperCase() : '👤')
                .fontSize(36)
                .fontWeight(FontWeight.Medium)
                .fontColor('#007AFF')
            }
            .width(80)
            .height(80)
            .backgroundColor('#E1F0FF')
            .borderRadius(40)
            .justifyContent(FlexAlign.Center)
            .border({ width: 2, color: '#C7E2FF' })

            Text(this.userName || '未设置')
              .fontSize(20)
              .fontWeight(FontWeight.Medium)
              .fontColor('#000000')
              .margin({ top: 12 })

            if (this.userTitle) {
              Text(this.userTitle)
                .fontSize(14)
                .fontColor('#666666')
                .margin({ top: 4 })
            }
          }
          .width('100%')
          .padding({ top: 24, bottom: 24 })
          .backgroundColor('#FFFFFF')
          .borderRadius(16)
          .margin({ bottom: 16 })

          // 基本信息
          this.SectionHeader('基本信息')
          Column() {
            this.SettingItemEditable('用户名', this.userName || '未设置', () => {
              this.openEditSheet('userName', this.userName, '请输入用户名');
            })

            Divider().color('#F0F0F0').margin({ left: 16 })

            this.SettingItemEditable('求职意向', this.userTitle || '未设置', () => {
              this.openEditSheet('userTitle', this.userTitle, '如：产品经理、前端工程师');
            })
          }
          .width('100%')
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .margin({ bottom: 16 })

          // 联系方式
          this.SectionHeader('联系方式')
          Column() {
            this.SettingItemEditable('手机号', this.phone || '未设置', () => {
              this.openEditSheet('phone', this.phone, '请输入手机号');
            })

            Divider().color('#F0F0F0').margin({ left: 16 })

            this.SettingItemEditable('邮箱', this.email || '未设置', () => {
              this.openEditSheet('email', this.email, '请输入邮箱地址');
            })
          }
          .width('100%')
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .margin({ bottom: 16 })

          // 提示信息
          Text('完善个人信息有助于获得更精准的求职推荐')
            .fontSize(12)
            .fontColor('#999999')
            .margin({ top: 8 })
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
    .bindSheet($$this.showEditSheet, this.EditSheet(), {
      height: SheetSize.FIT_CONTENT,
      showClose: true
    })
  }

  @Builder
  SectionHeader(title: string) {
    Text(title)
      .fontSize(13)
      .fontColor('#999999')
      .margin({ bottom: 8, left: 4 })
  }

  @Builder
  SettingItemEditable(title: string, value: string, onClick: () => void) {
    Row() {
      Text(title)
        .fontSize(16)
        .fontColor('#000000')
        .width(80)

      Text(value)
        .fontSize(16)
        .fontColor(value === '未设置' ? '#999999' : '#333333')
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
    .onClick(onClick)
  }

  @Builder
  EditSheet() {
    Column() {
      Text(`编辑${this.getFieldDisplayName(this.editingField)}`)
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor('#000000')
        .margin({ top: 20, bottom: 20 })

      TextInput({ placeholder: this.editingPlaceholder, text: this.editingValue })
        .width('100%')
        .height(48)
        .fontSize(16)
        .backgroundColor('#F5F5F5')
        .borderRadius(12)
        .padding({ left: 16, right: 16 })
        .onChange((value: string) => {
          this.editingValue = value;
        })

      Row({ space: 12 }) {
        Button('取消')
          .layoutWeight(1)
          .height(48)
          .fontSize(16)
          .fontColor('#666666')
          .backgroundColor('#F0F0F0')
          .borderRadius(24)
          .onClick(() => {
            this.showEditSheet = false;
          })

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
        .layoutWeight(1)
        .height(48)
        .backgroundColor(this.isSaving ? '#99C4FF' : '#007AFF')
        .borderRadius(24)
        .enabled(!this.isSaving)
        .onClick(() => {
          this.saveEditingField();
        })
      }
      .width('100%')
      .margin({ top: 24 })
    }
    .width('100%')
    .padding({ left: 20, right: 20, bottom: 34 })
  }
}
