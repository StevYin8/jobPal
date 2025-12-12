import { router } from '@kit.ArkUI';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct ProfilePageEntry {
  @State userName: string = '';
  @State userTitle: string = '';
  @State isPro: boolean = false;
  @State jobCount: number = 0;
  @State resumeCount: number = 0;
  @State interviewCount: number = 0;
  @State archivedCount: number = 0;
  @State offerCount: number = 0;
  @State rejectedCount: number = 0;
  @State showNameEditor: boolean = false;
  @State showProfileEditor: boolean = false;
  @State editingName: string = '';
  @State editingTitle: string = '';

  aboutToAppear(): void {
    this.loadData();
  }

  onPageShow(): void {
    this.loadData();
  }

  loadData(): void {
    this.userName = dataManager.userName || '求职者';
    this.userTitle = dataManager.userTitle || '';
    this.isPro = dataManager.isPro;
    const jobs = dataManager.getJobs();
    this.jobCount = jobs.length;
    this.resumeCount = dataManager.getResumes().length;
    this.interviewCount = dataManager.getAllInterviews().length;
    // 统计归档职位
    const archivedJobs = jobs.filter(j => j.isArchived || j.status === 'offer' || j.status === 'rejected');
    this.archivedCount = archivedJobs.length;
    this.offerCount = jobs.filter(j => j.status === 'offer').length;
    this.rejectedCount = jobs.filter(j => j.status === 'rejected').length;
  }

  build() {
    Navigation() {
      Scroll() {
        Column() {
          // 用户信息卡片
          this.UserInfoCard()

          // 求职记录统计
          this.JobArchiveSection()

          // 统计信息
          this.StatsRow()

          // 求职工具
          this.MenuSectionText('求职工具', [
            { title: 'MBTI 性格测评', iconText: '🧩', page: 'pages/mbti/MBTITestEntryPage', highlight: true },
            { title: '收藏职位', iconText: '⭐', page: 'pages/profile/SavedJobsPage' }
          ])

          // 功能菜单
          this.MenuSectionText('求职管理', [
            { title: '简历管理', iconText: '📄', page: 'pages/profile/ResumeManagementPage' },
            { title: '归档职位', iconText: '📦', page: 'pages/profile/JobArchivePage' },
            { title: '数据导入/导出', iconText: '🔄', page: 'pages/profile/DataExportPage' }
          ])

          this.MenuSectionText('会员服务', [
            { title: '订阅会员', iconText: '👑', page: 'pages/profile/SubscriptionPage', highlight: true },
            { title: 'AI 使用情况', iconText: '🤖', page: 'pages/profile/AIUsagePage' }
          ])

          this.MenuSectionText('设置', [
            { title: '账号设置', iconText: '👤', page: 'pages/profile/AccountSettingsPage' },
            { title: '外观设置', iconText: '🎨', page: 'pages/profile/SettingsPage' },
            { title: '通知设置', iconText: '🔔', page: 'pages/profile/NotificationSettingsPage' },
            { title: '语言设置', iconText: '🌐', page: 'pages/profile/LanguageSettingsPage' },
            { title: '隐私设置', iconText: '🔐', page: 'pages/profile/PrivacySettingsPage' }
          ])

          this.MenuSectionText('帮助与支持', [
            { title: '帮助与反馈', iconText: '💬', page: 'pages/profile/HelpFeedbackPage' },
            { title: '隐私政策', iconText: '🔒', page: '' },
            { title: '用户协议', iconText: '📃', page: '' },
            { title: '关于我们', iconText: 'ℹ️', page: 'pages/profile/AboutPage' }
          ])

          // 版本信息
          Text('版本 1.0.0')
            .fontSize(12)
            .fontColor('#CCCCCC')
            .margin({ top: 24, bottom: 40 })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F7F7F7')
    }
    .title('我的')
    .titleMode(NavigationTitleMode.Full)
    .bindSheet($$this.showNameEditor, this.NameEditorSheet(), {
      height: 200,
      showClose: true
    })
  }

  @Builder
  UserInfoCard() {
    Column() {
      Row() {
        // 头像
        Column() {
          Text(this.userName.charAt(0).toUpperCase())
            .fontSize(32)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
        }
        .width(70)
        .height(70)
        .backgroundColor('#0088FF')
        .borderRadius(35)
        .justifyContent(FlexAlign.Center)
        .margin({ right: 16 })

        // 用户信息
        Column() {
          Row({ space: 8 }) {
            Text(this.userName)
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor('#000000')

            Text('✏️')
              .fontSize(14)
              .onClick(() => {
                this.editingName = this.userName;
                this.editingTitle = this.userTitle;
                this.showNameEditor = true;
              })
          }

          // 职位头衔
          if (this.userTitle) {
            Text(this.userTitle)
              .fontSize(14)
              .fontColor('#666666')
              .margin({ top: 4 })
          }

          // 会员标签
          if (this.isPro) {
            Row({ space: 4 }) {
              Text('⭐')
                .fontSize(12)
              Text('Pro 会员')
                .fontSize(13)
                .fontColor('#FFD700')
            }
            .padding({ left: 10, right: 10, top: 4, bottom: 4 })
            .backgroundColor('#FFF8DC')
            .borderRadius(12)
            .margin({ top: 8 })
          } else {
            // 登录/注册按钮
            Text('点击登录/注册')
              .fontSize(13)
              .fontColor('#007AFF')
              .margin({ top: 8 })
              .onClick(() => {
                router.pushUrl({ url: 'pages/profile/AccountSettingsPage' });
              })
          }

          // 免费用户标签
          if (!this.isPro) {
            Text('免费用户')
              .fontSize(12)
              .fontColor('#999999')
              .margin({ top: 8 })
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')

      // 升级按钮（非Pro用户显示）
      if (!this.isPro) {
        Button('升级 Pro 解锁全部功能')
          .width('100%')
          .height(44)
          .fontSize(15)
          .fontColor('#FFFFFF')
          .backgroundColor('#FFD700')
          .borderRadius(22)
          .margin({ top: 16 })
          .onClick(() => {
            router.pushUrl({ url: 'pages/profile/SubscriptionPage' });
          })
      }
    }
    .width('100%')
    .padding(20)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .margin({ bottom: 16 })
  }

  // 求职记录统计区域
  @Builder
  JobArchiveSection() {
    Column() {
      Row() {
        Text('求职记录')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor('#000000')

        Blank()

        Text('查看全部')
          .fontSize(14)
          .fontColor('#007AFF')
          .onClick(() => {
            router.pushUrl({ url: 'pages/profile/JobArchivePage' });
          })
      }
      .width('100%')
      .margin({ bottom: 12 })

      Row() {
        this.ArchiveStatItem(this.archivedCount.toString(), '归档总数')

        Divider()
          .vertical(true)
          .height(30)
          .color('#E5E5E5')

        this.ArchiveStatItem(this.offerCount.toString(), '已录用')

        Divider()
          .vertical(true)
          .height(30)
          .color('#E5E5E5')

        this.ArchiveStatItem(this.rejectedCount.toString(), '已中止')
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceAround)
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .margin({ bottom: 16 })
  }

  @Builder
  ArchiveStatItem(value: string, label: string) {
    Column() {
      Text(value)
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor('#000000')

      Text(label)
        .fontSize(12)
        .fontColor('#666666')
        .margin({ top: 4 })
    }
  }

  @Builder
  StatsRow() {
    Row() {
      this.StatItem('职位', this.jobCount.toString())

      Divider()
        .vertical(true)
        .height(30)
        .color('#E5E5E5')

      this.StatItem('简历', this.resumeCount.toString())

      Divider()
        .vertical(true)
        .height(30)
        .color('#E5E5E5')

      this.StatItem('面试', dataManager.getAllInterviews().length.toString())
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .margin({ bottom: 16 })
    .justifyContent(FlexAlign.SpaceAround)
  }

  @Builder
  StatItem(label: string, value: string) {
    Column() {
      Text(value)
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor('#0088FF')

      Text(label)
        .fontSize(12)
        .fontColor('#666666')
        .margin({ top: 4 })
    }
  }

  @Builder
  MenuSectionText(title: string, items: MenuItemText[]) {
    Column() {
      Text(title)
        .fontSize(13)
        .fontColor('#999999')
        .margin({ bottom: 8, left: 4 })

      Column() {
        ForEach(items, (item: MenuItemText, index: number) => {
          Row() {
            Text(item.iconText)
              .fontSize(18)
              .margin({ right: 12 })

            Text(item.title)
              .fontSize(16)
              .fontColor('#000000')
              .layoutWeight(1)

            Text('>')
              .fontSize(16)
              .fontColor('#CCCCCC')
          }
          .width('100%')
          .height(52)
          .padding({ left: 16, right: 16 })
          .backgroundColor('#FFFFFF')
          .hitTestBehavior(HitTestMode.Block)
          .onClick(() => {
            if (item.page && item.page.length > 0) {
              router.pushUrl({ url: item.page });
            }
          })

          if (index < items.length - 1) {
            Divider()
              .color('#F0F0F0')
              .margin({ left: 50 })
          }
        })
      }
      .width('100%')
      .backgroundColor('#FFFFFF')
      .borderRadius(12)
    }
    .width('100%')
    .margin({ bottom: 16 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  NameEditorSheet() {
    Column() {
      Text('编辑个人信息')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor('#000000')
        .margin({ top: 20, bottom: 20 })

      // 名称输入
      Column() {
        Text('名称')
          .fontSize(14)
          .fontColor('#666666')
          .margin({ bottom: 8 })

        TextInput({ placeholder: '请输入名称', text: this.editingName })
          .width('100%')
          .height(44)
          .fontSize(16)
          .backgroundColor('#F5F5F5')
          .borderRadius(8)
          .padding({ left: 12, right: 12 })
          .onChange((value: string) => {
            this.editingName = value;
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20 })
      .alignItems(HorizontalAlign.Start)

      // 职位头衔输入
      Column() {
        Text('职位头衔')
          .fontSize(14)
          .fontColor('#666666')
          .margin({ bottom: 8 })

        TextInput({ placeholder: '如：产品经理、前端工程师', text: this.editingTitle })
          .width('100%')
          .height(44)
          .fontSize(16)
          .backgroundColor('#F5F5F5')
          .borderRadius(8)
          .padding({ left: 12, right: 12 })
          .onChange((value: string) => {
            this.editingTitle = value;
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20 })
      .margin({ top: 16 })
      .alignItems(HorizontalAlign.Start)

      Row({ space: 12 }) {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .fontSize(16)
          .fontColor('#666666')
          .backgroundColor('#F0F0F0')
          .borderRadius(22)
          .onClick(() => {
            this.showNameEditor = false;
          })

        Button('保存')
          .layoutWeight(1)
          .height(44)
          .fontSize(16)
          .fontColor('#FFFFFF')
          .backgroundColor('#0088FF')
          .borderRadius(22)
          .onClick(() => {
            this.saveProfile();
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20 })
      .margin({ top: 24 })
    }
    .width('100%')
  }

  async saveProfile(): Promise<void> {
    if (this.editingName.trim().length > 0) {
      await dataManager.setUserName(this.editingName.trim());
      this.userName = this.editingName.trim();
    }
    await dataManager.setUserTitle(this.editingTitle.trim());
    this.userTitle = this.editingTitle.trim();
    this.showNameEditor = false;
  }
}

interface MenuItemText {
  title: string;
  iconText: string;
  page: string;
  highlight?: boolean;
}
