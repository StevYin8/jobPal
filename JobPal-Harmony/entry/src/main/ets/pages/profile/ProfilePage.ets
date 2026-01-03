import { router } from '@kit.ArkUI';
import { dataManager } from '../../services/DataManager';
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { AppColors } from '../../constants/Colors';
import { Job, JobStatus } from '../../models/Job';

@Entry
@Component
struct ProfilePageEntry {
  @State @Watch('onRefreshTriggerChange') refreshTrigger: number = 0;
  @StorageLink('profileRefreshTrigger') @Watch('onProfileRefreshTriggerChange') profileRefreshTrigger: number = 0;
  @State userName: string = '';
  @State userTitle: string = '';
  @State isPro: boolean = false;
  @State jobCount: number = 0;
  @State resumeCount: number = 0;
  @State interviewCount: number = 0;
  @State archivedJobs: Job[] = []; // 改为存储归档职位数组
  @State archiveRefreshKey: number = 0; // 添加刷新 key
  @State showNameEditor: boolean = false;
  @State showProfileEditor: boolean = false;
  @State editingName: string = '';
  @State editingTitle: string = '';
  @State aiUsageCount: number = 0;
  @State aiUsageLimit: number = 10;
  @State jobIntentionSummary: string = '';
  @State isLoggedIn: boolean = false;
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  async aboutToAppear(): Promise<void> {
    await this.checkLoginStatus();
    this.loadData();
    await this.loadUserProfile();
  }

  async onPageShow(): Promise<void> {
    // 每次页面显示时都刷新数据
    await this.checkLoginStatus();
    await this.loadUserProfile();
    this.loadData();
  }

  async checkLoginStatus(): Promise<void> {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      const authPrefs = await preferences.getPreferences(context, 'auth_settings');
      this.isLoggedIn = await authPrefs.get('isLoggedIn', false) as boolean;
    } catch (error) {
      console.error('Check login status error:', JSON.stringify(error));
      this.isLoggedIn = false;
    }
  }

  onProfileRefreshTriggerChange(): void {
    // 监听全局刷新触发器，当其他页面修改数据时自动刷新
    console.info('ProfilePage: profileRefreshTrigger changed, reloading data...');
    // 使用 animateTo 强制触发 UI 更新
    animateTo({ duration: 0 }, () => {
      this.loadData();
    });
  }

  onRefreshTriggerChange(): void {
    console.info('ProfilePage: refreshTrigger changed, reloading data...');
    this.loadData();
  }
  
  onThemeChange(): void {
    // 主题变化时强制刷新UI - 通过更新状态触发重新渲染
    this.loadData();
  }

  loadData(): void {
    console.info('ProfilePage: loadData called');
    this.userName = dataManager.userName || '求职者';
    this.userTitle = dataManager.userTitle || '';
    this.isPro = dataManager.isPro;
    const jobs = dataManager.getJobs();
    this.jobCount = jobs.length;
    this.resumeCount = dataManager.getResumes().length;
    this.interviewCount = dataManager.getAllInterviews().length;
    
    // 获取归档职位数组
    const allJobs = dataManager.getAllJobs();
    this.archivedJobs = allJobs.filter(j => j.isArchived);
    this.archiveRefreshKey = Date.now(); // 更新刷新 key
    
    console.info(`ProfilePage: archivedJobs count=${this.archivedJobs.length}`);
    
    // AI使用情况
    this.aiUsageCount = dataManager.getAIUsageCount();
    this.aiUsageLimit = dataManager.getAIUsageLimit();
    // 求职意向
    this.jobIntentionSummary = this.getJobIntentionSummary();
  }

  getJobIntentionSummary(): string {
    const intention = dataManager.jobIntention;
    if (!intention || (!intention.position && intention.workCities.length === 0)) {
      return '';
    }
    const parts: string[] = [];
    if (intention.position) parts.push(intention.position);
    if (intention.workCities.length > 0) {
      parts.push(intention.workCities.length <= 2 ? intention.workCities.join('、') : intention.workCities[0] + '等');
    }
    if (intention.customSalary) {
      parts.push(intention.customSalary);
    } else if (intention.salaryRange.min > 0 || intention.salaryRange.max > 0) {
      parts.push(intention.getSalaryText());
    }
    return parts.join(' · ');
  }

  async loadUserProfile(): Promise<void> {
    // 页面展示时强制从后端刷新，避免“账号设置/其他页面已修改但我的页仍显示旧数据”
    await dataManager.loadUserProfileFromServer(true);
    // 重新加载所有数据以确保UI同步
    this.userName = dataManager.userName || '求职者';
    this.userTitle = dataManager.userTitle || '';
    this.isPro = dataManager.isPro;
    this.jobIntentionSummary = this.getJobIntentionSummary();
  }

  build() {
    Navigation() {
      Scroll() {
        Column() {
          // 用户信息卡片
          this.UserInfoCard()

          // 统计信息
          this.StatsRow()

          // 求职意向区域
          this.JobIntentionCard()

          // 求职工具
          ForEach([this.archivedJobs], (jobs: Job[]) => {
            this.MenuSectionText('求职工具', [
              { title: 'MBTI 性格测评', iconText: '🧩', page: 'pages/mbti/MBTITestEntryPage', subtitle: '发现适合你的职业方向' },
              { title: '求职意向设置', iconText: '🎯', page: 'pages/profile/JobIntentionPage', subtitle: '设定你的求职目标' },
              { title: '简历管理', iconText: '📄', page: 'pages/profile/ResumeManagementPage', subtitle: '管理你的简历' },
              { title: '求职归档', iconText: '📦', page: 'pages/profile/JobArchivePage', subtitle: `共 ${jobs.length} 条记录` }
            ])
          }, () => `job-tools-${this.archiveRefreshKey}`)

          // 设置
          this.MenuSectionText('设置', [
            { title: '账号设置', iconText: '👤', page: 'pages/profile/AccountSettingsPage' },
            { title: '数据导入/导出', iconText: '🔄', page: 'pages/profile/DataExportPage', subtitle: 'iOS与鸿蒙数据互通' },
            { title: '语言设置', iconText: '🌐', page: 'pages/profile/LanguageSettingsPage' },
            { title: '外观设置', iconText: '🎨', page: 'pages/profile/AppearanceSettingsPage' },
            { title: '通知设置', iconText: '🔔', page: 'pages/profile/NotificationSettingsPage' },
            { title: '帮助与反馈', iconText: '❓', page: 'pages/profile/HelpFeedbackPage' }
          ])

          // 订阅管理 - 与iOS保持一致
          this.MenuSectionText('订阅管理', [
            { title: '升级订阅', iconText: '👑', page: 'pages/profile/SubscriptionPage', highlight: true }
          ])

          // 服务条款 - 与iOS保持一致
          this.MenuSectionText('服务条款', [
            { title: '关于我们', iconText: 'ℹ️', page: 'pages/profile/AboutPage' }
          ])

          // 版本信息
          Text('版本 1.0.0')
            .fontSize(12)
            .fontColor(AppColors.TEXT_TERTIARY)
            .margin({ top: 24, bottom: 40 })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12 })
        .id(`profile-content-${this.themeVersion}`) // 添加ID以强制响应主题变化
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.BACKGROUND_SECONDARY)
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
        // 头像 - iOS风格
        Stack() {
          Column() {
            Text(this.userName.charAt(0).toUpperCase())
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
        }
        .margin({ right: 16 })

        // 用户信息
        Column() {
          Row({ space: 8 }) {
            Text(this.userName)
              .fontSize(20)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppColors.TEXT_PRIMARY)

            // 版本标签 - iOS风格
            this.UserVersionTag()
          }

          // 职位头衔
          Text(this.userTitle || '点击编辑添加职位头衔')
            .fontSize(15)
            .fontColor(this.userTitle ? '#666666' : '#8E8E93')
            .margin({ top: 6 })

          // 求职意向摘要
          if (this.jobIntentionSummary) {
            Text(this.jobIntentionSummary)
              .fontSize(13)
              .fontColor('#007AFF')
              .margin({ top: 4 })
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        // 编辑按钮 - iOS风格，未登录时显示"去登录"
        Button(this.isLoggedIn ? '编辑' : '去登录')
          .height(28)
          .fontSize(14)
          .fontColor(this.isLoggedIn ? AppColors.TEXT_SECONDARY : '#007AFF')
          .backgroundColor(this.isLoggedIn ? AppColors.BACKGROUND_TERTIARY : '#E1F0FF')
          .borderRadius(14)
          .padding({ left: 12, right: 12 })
          .onClick(() => {
            if (this.isLoggedIn) {
              this.editingName = this.userName;
              this.editingTitle = this.userTitle;
              this.showNameEditor = true;
            } else {
              // 未登录时跳转到账号设置页面
              router.pushUrl({ url: 'pages/profile/AccountSettingsPage' });
            }
          })
      }
      .width('100%')

      // 升级按钮（非Pro用户显示）- iOS风格渐变
      if (!this.isPro) {
        Button() {
          Row({ space: 8 }) {
            Text('👑')
              .fontSize(16)
            Text('升级 Pro 解锁全部功能')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF')
          }
        }
        .width('100%')
        .height(44)
        .backgroundColor('#FFD700')
        .borderRadius(22)
        .margin({ top: 16 })
        .shadow({
          radius: 8,
          color: 'rgba(255, 215, 0, 0.4)',
          offsetX: 0,
          offsetY: 4
        })
        .onClick(() => {
          router.pushUrl({ url: 'pages/profile/SubscriptionPage' });
        })
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(12)
    .margin({ bottom: 16 })
  }

  // 用户版本标签 - iOS风格
  @Builder
  UserVersionTag() {
    if (this.isPro) {
      Row({ space: 4 }) {
        Text('⭐')
          .fontSize(10)
        Text('Pro')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFD700')
      }
      .padding({ left: 8, right: 8, top: 3, bottom: 3 })
      .backgroundColor('#FFF8DC')
      .borderRadius(10)
    }
    // else {
    //   Text('免费版')
    //     .fontSize(12)
    //     .fontColor(AppColors.TEXT_SECONDARY)
    //     .padding({ left: 8, right: 8, top: 3, bottom: 3 })
    //     .backgroundColor(AppColors.BACKGROUND_TERTIARY)
    //     .borderRadius(10)
    // }
  }

  @Builder
  StatsRow() {
    Row() {
      this.StatItem('职位', this.jobCount.toString())

      Divider()
        .vertical(true)
        .height(30)
        .color(AppColors.SEPARATOR)

      this.StatItem('简历', this.resumeCount.toString())

      Divider()
        .vertical(true)
        .height(30)
        .color(AppColors.SEPARATOR)

      this.StatItem('面试', dataManager.getAllInterviews().length.toString())
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(16)
    .margin({ bottom: 16 })
    .justifyContent(FlexAlign.SpaceAround)
  }

  @Builder
  JobIntentionCard() {
    Column() {
      Text('求职意向')
        .fontSize(13)
        .fontColor(AppColors.TEXT_TERTIARY)
        .margin({ bottom: 8, left: 4 })

      Column() {
        Row() {
          Column() {
            Text('🎯')
              .fontSize(16)
          }
          .width(32)
          .height(32)
          .backgroundColor('#E8F5E9')
          .borderRadius(8)
          .justifyContent(FlexAlign.Center)
          .margin({ right: 12 })

          Column() {
            Text('期望职位')
              .fontSize(16)
              .fontColor(AppColors.TEXT_PRIMARY)

            Text(dataManager.jobIntention?.position || '未设置')
              .fontSize(13)
              .fontColor(dataManager.jobIntention?.position ? '#007AFF' : AppColors.TEXT_SECONDARY)
              .margin({ top: 2 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Image($r('sys.symbol.chevron_right'))
            .width(14)
            .height(14)
            .fillColor('#C7C7CC')
        }
        .width('100%')
        .height(60)
        .padding({ left: 16, right: 16 })
        .backgroundColor(AppColors.BACKGROUND_CARD)
        .hitTestBehavior(HitTestMode.Block)
        .onClick(() => {
          router.pushUrl({ url: 'pages/profile/JobIntentionPage' });
        })
      }
      .width('100%')
      .backgroundColor(AppColors.BACKGROUND_CARD)
      .borderRadius(12)
    }
    .width('100%')
    .margin({ bottom: 16 })
    .alignItems(HorizontalAlign.Start)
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
        .fontColor(AppColors.TEXT_SECONDARY)
        .margin({ top: 4 })
    }
  }

  @Builder
  MenuSectionText(title: string, items: MenuItemText[]) {
    Column() {
      Text(title)
        .fontSize(13)
        .fontColor(AppColors.TEXT_TERTIARY)
        .margin({ bottom: 8, left: 4 })

      Column() {
        ForEach(items, (item: MenuItemText, index: number) => {
          Row() {
            // 图标容器 - iOS风格圆角背景
            Column() {
              Text(item.iconText)
                .fontSize(16)
            }
            .width(32)
            .height(32)
            .backgroundColor(this.getIconBgColor(item.iconText))
            .borderRadius(8)
            .justifyContent(FlexAlign.Center)
            .margin({ right: 12 })

            Column() {
              Text(item.title)
                .fontSize(16)
                .fontColor(AppColors.TEXT_PRIMARY)

              if (item.subtitle) {
                Text(item.subtitle)
                  .fontSize(13)
                  .fontColor(AppColors.TEXT_SECONDARY)
                  .margin({ top: 2 })
              }
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            Image($r('sys.symbol.chevron_right'))
              .width(14)
              .height(14)
              .fillColor('#C7C7CC')
          }
          .width('100%')
          .height(item.subtitle ? 60 : 52)
          .padding({ left: 16, right: 16 })
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .hitTestBehavior(HitTestMode.Block)
          .onClick(() => {
            if (item.url && item.url.length > 0) {
              // 打开外部链接
              this.openUrl(item.url);
            } else if (item.page && item.page.length > 0) {
              router.pushUrl({ url: item.page });
            }
          })

          if (index < items.length - 1) {
            Divider()
              .color(AppColors.SEPARATOR)
              .margin({ left: 60 })
          }
        })
      }
      .width('100%')
      .backgroundColor(AppColors.BACKGROUND_CARD)
      .borderRadius(12)
    }
    .width('100%')
    .margin({ bottom: 16 })
    .alignItems(HorizontalAlign.Start)
  }

  // 根据图标获取背景色 - iOS风格
  getIconBgColor(iconText: string): string {
    switch (iconText) {
      case '🧩': return '#FFF0E6'; // MBTI - 橙色系
      case '🎯': return '#E8F5E9'; // 求职意向 - 绿色系
      case '📦': return '#F3E5F5'; // 归档 - 紫色系
      case '⭐': return '#FFF8DC'; // 收藏 - 金色系
      case '👤': return '#E1F0FF'; // 账户 - 蓝色系
      case '📄': return '#E1F0FF'; // 简历 - 蓝色系
      case '✨': return '#F0E6FF'; // AI使用量 - 紫色系
      case '🔄': return '#FFE8E0'; // 数据 - 橙红色系
      case '🌐': return '#E0F7FF'; // 语言 - 浅蓝色
      case '🎨': return '#F0E6FF'; // 外观 - 紫色系
      case '🔔': return '#FFF3E0'; // 通知 - 橙色系
      case '❓': return '#E1F0FF'; // 帮助 - 蓝色系
      case '👑': return '#FFF8DC'; // 订阅 - 金色系
      case '🔒': return '#E8F5E9'; // 隐私 - 绿色系
      case '📃': return '#FFF3E0'; // 协议 - 橙色系
      case 'ℹ️': return '#F5F5F5'; // 关于 - 灰色系
      default: return '#F5F5F5';
    }
  }

  // 打开外部URL
  openUrl(url: string): void {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      context.openLink(url, {
        appLinkingOnly: false
      });
    } catch (error) {
      console.error('Open URL error:', JSON.stringify(error));
      // 如果openLink失败，尝试使用startAbility打开浏览器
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

  @Builder
  NameEditorSheet() {
    Column() {
      Text('编辑个人信息')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ top: 20, bottom: 20 })

      // 名称输入
      Column() {
        Text('名称')
          .fontSize(14)
          .fontColor(AppColors.TEXT_SECONDARY)
          .margin({ bottom: 8 })

        TextInput({ placeholder: '请输入名称', text: this.editingName })
          .width('100%')
          .height(44)
          .fontSize(16)
          .backgroundColor(AppColors.BACKGROUND_TERTIARY)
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
          .fontColor(AppColors.TEXT_SECONDARY)
          .margin({ bottom: 8 })

        TextInput({ placeholder: '如：产品经理、前端工程师', text: this.editingTitle })
          .width('100%')
          .height(44)
          .fontSize(16)
          .backgroundColor(AppColors.BACKGROUND_TERTIARY)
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
          .fontColor(AppColors.TEXT_SECONDARY)
          .backgroundColor(AppColors.BACKGROUND_TERTIARY)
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
    // 同步到后端
    await dataManager.syncUserProfile();
    this.showNameEditor = false;
  }
}

interface MenuItemText {
  title: string;
  iconText: string;
  page: string;
  highlight?: boolean;
  subtitle?: string;
  url?: string;
}
