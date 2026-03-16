import { common } from '@kit.AbilityKit';
import { router } from '@kit.ArkUI';
import { preferences } from '@kit.ArkData';
import { dataManager } from '../services/DataManager';
import { themeManager } from '../services/ThemeManager';
import { authService } from '../services/AuthService';
import { aiService } from '../services/AIService';
import { ChatMessage, ChatMessageRole, ChatMessageStatus, AIPersonaType, AIPersonaTypeUtil, ChatHistoryItem } from '../models/ChatMessage';
import { Job, JobStatus, Interview, DescriptionType } from '../models/Job';
import { AIThemeConfig, getThemeConfig } from '../models/AIThemeConfig';
import { AppColors } from '../constants/Colors';
import { JobExplorePage } from './explore/JobExplorePage';

// 引导步骤接口
interface OnboardingStep {
  title: string;
  subtitle: string;
  icon: string;
}

// 统计接口
interface JobStats {
  total: number;
  offer: number;
  rejected: number;
}

// 职位数据接口（用于UI显示）
interface JobData {
  id: string;
  companyName: string;
  position: string;
  status: JobStatus;
  interviews: Interview[];
  applicationDate?: Date;
  salary: string;
  location?: string;
  description?: string;
  contactPerson?: string;
  contactEmail?: string;
  contactPhone?: string;
  notes?: string;
  isFavorite: boolean;
  isPinned: boolean;
  selectedResumeId?: string;
  isArchived: boolean;
  jobUrl?: string;
  descriptionType: DescriptionType;
  descriptionImagePaths?: string[];
  statusUpdatedAt?: Date;
  createdAt: Date;
}

// 聊天消息数据接口
interface ChatMessageData {
  role: string;
  content: string;
  timestamp: number;
}

// AI聊天历史记录接口
interface AIChatHistoryRecord {
  id: string;
  title: string;
  date: string;
  messages: ChatMessage[];
  persona: AIPersonaType;
}

// 进度节点数据接口（用于首页JobCard）
interface ProgressNodeData {
  type: string;
  label: string;
  interviewStatus?: string;
  interviewResult?: string;
}

@Entry
@Component
struct Index {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @State currentIndex: number = 0;
  @State isInitialized: boolean = false;
  @State showOnboarding: boolean = false;
  @State showPrivacyDialog: boolean = false;
  @State refreshTrigger: number = 0;

  private tabsController: TabsController = new TabsController();
  
  onThemeChange(): void {
    // 主题变化时强制刷新所有Tab页面
    this.refreshTrigger++;
  }


  aboutToAppear(): void {
    this.initializeApp();
  }

  onPageShow(): void {
    // 从其他页面返回时刷新数据（如添加职位/面试后）
    if (this.isInitialized) {
      this.refreshTrigger++;
    }
  }

  async initializeApp(): Promise<void> {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      await dataManager.initialize(context);
      await authService.initialize(context);
      await themeManager.initialize(context);

      // 检查是否首次启动 - 先显示新手引导（内含隐私政策弹窗）
      if (dataManager.isFirstLaunch) {
        this.showPrivacyDialog = true;
        this.showOnboarding = true;
      }

      this.isInitialized = true;
    } catch (error) {
      console.error('Initialize app error:', JSON.stringify(error));
      this.isInitialized = true;
    }
  }

  @Builder
  TabBuilder(title: string, targetIndex: number, icon: string) {
    Column() {
      Text(icon)
        .fontSize(22)

      Text(title)
        .fontSize(10)
        .fontWeight(this.currentIndex === targetIndex ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.currentIndex === targetIndex ? AppColors.PRIMARY : AppColors.TEXT_SECONDARY)
        .margin({ top: 2 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.currentIndex = targetIndex;
      this.tabsController.changeIndex(targetIndex);
    })
  }

  build() {
    Stack() {
      if (!this.isInitialized) {
        // 加载中
        Column() {
          LoadingProgress()
            .width(50)
            .height(50)
            .color('#0088FF')

          Text('加载中...')
            .fontSize(14)
            .fontColor(AppColors.TEXT_SECONDARY)
            .margin({ top: 16 })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(AppColors.BACKGROUND_SECONDARY)
      } else {
        // 主界面
        Tabs({ barPosition: BarPosition.End, controller: this.tabsController }) {
          TabContent() {
            DashboardContent({ refreshTrigger: $refreshTrigger })
          }
          .tabBar(this.TabBuilder('首页', 0, '🏠'))

          TabContent() {
            ExploreContent({ refreshTrigger: $refreshTrigger })
          }
          .tabBar(this.TabBuilder('发现', 1, '🔍'))

          TabContent() {
            AIChatContent({ refreshTrigger: $refreshTrigger })
          }
          .tabBar(this.TabBuilder('AI', 2, '✨'))

          TabContent() {
            AnalyticsContent({ refreshTrigger: $refreshTrigger })
          }
          .tabBar(this.TabBuilder('数据', 3, '📊'))

          TabContent() {
            ProfileContent({ refreshTrigger: $refreshTrigger })
          }
          .tabBar(this.TabBuilder('我的', 4, '👤'))
        }
        .barHeight(49)
        .barMode(BarMode.Fixed)
        .onChange((index: number) => {
          this.currentIndex = index;
          // 切换Tab时触发刷新
          this.refreshTrigger++;
          // 切换到"我的"Tab时，强制刷新统计数据
          if (index === 4) {
            AppStorage.setOrCreate('profileRefreshTrigger', Date.now());
          }
        })
      }

      // 新手引导弹窗（包含隐私政策）
      if (this.showOnboarding || this.showPrivacyDialog) {
        OnboardingOverlay({
          isVisible: $showOnboarding,
          showPrivacyDialog: this.showPrivacyDialog,
          onPrivacyAgree: () => {
            this.showPrivacyDialog = false;
          },
          onDataLoaded: () => {
            this.refreshTrigger++;
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}

// Dashboard 内容组件
@Component
struct DashboardContent {
  @Link refreshTrigger: number;

  build() {
    DashboardPage({ refreshTrigger: this.refreshTrigger })
  }
}

// Explore 内容组件
@Component
struct ExploreContent {
  @Link refreshTrigger: number;

  build() {
    JobExplorePage({ refreshTrigger: this.refreshTrigger })
  }
}

// AI Chat 内容组件
@Component
struct AIChatContent {
  @Link refreshTrigger: number;

  build() {
    AIChatPage({ refreshTrigger: this.refreshTrigger })
  }
}

// Analytics 内容组件
@Component
struct AnalyticsContent {
  @Link refreshTrigger: number;

  build() {
    AnalyticsPage({ refreshTrigger: this.refreshTrigger })
  }
}

// Profile 内容组件
@Component
struct ProfileContent {
  @Link refreshTrigger: number;

  build() {
    ProfilePage({ refreshTrigger: this.refreshTrigger })
  }
}

// Dashboard 页面
@Component
struct DashboardPage {
  @Prop @Watch('onRefreshChange') refreshTrigger: number = 0;
  @State jobs: Object[] = [];
  @State selectedStatus: string = 'all';
  @State searchText: string = '';
  @State showSampleBanner: boolean = false;
  @StorageLink('dashboardRefreshTrigger') @Watch('onDashboardRefresh') dashboardRefreshTrigger: number = 0;

  aboutToAppear(): void {
    this.loadJobs();
    this.showSampleBanner = dataManager.hasSampleData();
  }

  onRefreshChange(): void {
    this.loadJobs();
    this.showSampleBanner = dataManager.hasSampleData();
  }

  onDashboardRefresh(): void {
    // 强制刷新列表 - 先清空再重新加载
    this.jobs = [];
    this.loadJobs();
  }

  loadJobs(): void {
    let jobs = dataManager.getJobs();

    // 搜索过滤
    if (this.searchText.trim().length > 0) {
      const keyword = this.searchText.toLowerCase();
      jobs = jobs.filter((job: Job) => {
        return (job.companyName || '').toLowerCase().includes(keyword) ||
          (job.position || '').toLowerCase().includes(keyword);
      });
    }

    // 状态过滤
    if (this.selectedStatus !== 'all') {
      jobs = jobs.filter((job: Job) => {
        return job.status === this.selectedStatus;
      });
    }

    // 排序：置顶优先，然后按创建时间
    jobs.sort((a: Job, b: Job) => {
      if (a.isPinned && !b.isPinned) return -1;
      if (!a.isPinned && b.isPinned) return 1;
      return b.createdAt.getTime() - a.createdAt.getTime();
    });

    // 转换为JobData数组以便UI使用
    this.jobs = jobs.map((job: Job): JobData => {
      return {
        id: job.id,
        companyName: job.companyName,
        position: job.position,
        status: job.status,
        interviews: job.interviews,
        applicationDate: job.applicationDate,
        salary: job.salary,
        location: job.location,
        description: job.description,
        contactPerson: job.contactPerson,
        contactEmail: job.contactEmail,
        contactPhone: job.contactPhone,
        notes: job.notes,
        isFavorite: job.isFavorite,
        isPinned: job.isPinned,
        selectedResumeId: job.selectedResumeId,
        isArchived: job.isArchived,
        jobUrl: job.jobUrl,
        descriptionType: job.descriptionType,
        descriptionImagePaths: job.descriptionImagePaths,
        statusUpdatedAt: job.statusUpdatedAt,
        createdAt: job.createdAt
      };
    });
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column() {
        // 示例数据横幅
        if (this.showSampleBanner) {
          this.SampleDataBanner()
        }

        // 搜索栏 + 日历按钮
        Row({ space: 8 }) {
          Row() {
            Text('🔍')
              .fontSize(14)
              .margin({ left: 8 })

            TextInput({ placeholder: '搜索公司或职位', text: this.searchText })
              .layoutWeight(1)
              .height(36)
              .backgroundColor(Color.Transparent)
              .fontSize(17)
              .placeholderColor(AppColors.TEXT_SECONDARY)
              .placeholderFont({ size: 17 })
              .caretColor(AppColors.PRIMARY)
              .onChange((value: string) => {
                this.searchText = value;
                this.loadJobs();
              })

            if (this.searchText.length > 0) {
              Image($r('sys.symbol.xmark_circle_fill'))
                .width(16)
                .height(16)
                .fillColor(AppColors.TEXT_SECONDARY)
                .margin({ right: 8 })
                .onClick(() => {
                  this.searchText = '';
                  this.loadJobs();
                })
            }
          }
          .layoutWeight(1)
          .height(36)
          .backgroundColor(AppColors.BACKGROUND_TERTIARY)
          .borderRadius(10)

          // 日历按钮 - 与iOS首页保持一致
          Stack() {
            Column() {
              Text('📅')
                .fontSize(20)
            }
            .width(36)
            .height(36)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(AppColors.BACKGROUND_TERTIARY)
            .borderRadius(10)

            // 面试提醒圆点
            if (this.getInterviewAlertLevel() === 2) {
              Circle()
                .width(8)
                .height(8)
                .fill('#FF3B30')
                .position({ x: 26, y: 2 })
            } else if (this.getInterviewAlertLevel() === 1) {
              Circle()
                .width(8)
                .height(8)
                .fill('#FF9500')
                .position({ x: 26, y: 2 })
            }
          }
          .width(36)
          .height(36)
          .onClick(() => {
            router.pushUrl({ url: 'pages/calendar/CalendarPage' });
          })
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
        .margin({ top: this.showSampleBanner ? 0 : 8, bottom: 8 })

        // 状态筛选器 - iOS风格横向滚动
        Scroll() {
          Row({ space: 8 }) {
            ForEach(['all', 'wishlist', 'applied', 'interviewing', 'offer', 'rejected'], (status: string) => {
              this.StatusChip(status)
            })
          }
          .padding({ left: 16, right: 16 })
        }
        .width('100%')
        .height(40)
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .margin({ bottom: 8 })

        // 职位列表
        if (this.jobs.length === 0) {
          // 空状态 - iOS风格
          Column() {
            Text('💼')
              .fontSize(60)

            Text('暂无职位记录')
              .fontSize(20)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppColors.TEXT_PRIMARY)
              .margin({ top: 16 })

            Text('点击右下角添加你的第一个职位')
              .fontSize(16)
              .fontColor(AppColors.TEXT_SECONDARY)
              .margin({ top: 8 })
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else {
          List({ space: 16 }) {
            ForEach(this.jobs, (job: Object) => {
              ListItem() {
                JobCard({ job: job as Record<string, Object> })
                  .onClick(() => {
                    const j = job as Record<string, string>;
                    router.pushUrl({
                      url: 'pages/dashboard/JobDetailPage',
                      params: { jobId: j.id }
                    });
                  })
              }
            })
          }
          .width('100%')
          .layoutWeight(1)
          .padding({ left: 16, right: 16, top: 8, bottom: 16 })
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.BACKGROUND_SECONDARY)

      // 浮动添加按钮 - iOS风格
      Button() {
        Text('+')
          .fontSize(28)
          .fontColor('#FFFFFF')
          .fontWeight(FontWeight.Medium)
      }
      .width(50)
      .height(50)
      .backgroundColor(AppColors.PRIMARY)
      .borderRadius(25)
      .shadow({
        radius: 8,
        color: 'rgba(0, 122, 255, 0.4)',
        offsetX: 0,
        offsetY: 4
      })
      .margin({ right: 20, bottom: 20 })
      .onClick(() => {
        router.pushUrl({ url: 'pages/dashboard/AddJobPage' });
      })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  StatusChip(status: string) {
    Text(this.getStatusName(status))
      .fontSize(14)
      .fontColor(this.selectedStatus === status ? '#FFFFFF' : '#000000')
      .padding({ left: 16, right: 16, top: 8, bottom: 8 })
      .backgroundColor(this.selectedStatus === status ? AppColors.PRIMARY : '#FFFFFF')
      .borderRadius(20)
      .shadow({
        radius: this.selectedStatus === status ? 4 : 2,
        color: this.selectedStatus === status ? 'rgba(0, 122, 255, 0.3)' : 'rgba(0, 0, 0, 0.05)',
        offsetX: 0,
        offsetY: this.selectedStatus === status ? 2 : 1
      })
      .border({
        width: this.selectedStatus === status ? 0 : 1,
        color: '#E5E5EA'
      })
      .onClick(() => {
        this.selectedStatus = status;
        this.loadJobs();
      })
  }

  getStatusName(status: string): string {
    switch (status) {
      case 'all':
        return '全部';
      case 'wishlist':
        return '意愿清单';
      case 'applied':
        return '已申请';
      case 'interviewing':
        return '面试中';
      case 'offer':
        return '已录用';
      case 'rejected':
        return '已拒绝';
      default:
        return '';
    }
  }

  // 获取面试提醒级别: 0=无, 1=3天内有面试(橙色), 2=今天有面试(红色)
  getInterviewAlertLevel(): number {
    const now = new Date();
    const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
    const allInterviews = dataManager.getAllInterviews();
    let hasToday = false;
    let hasUpcoming = false;

    for (const interview of allInterviews) {
      const interviewDate = new Date(
        interview.date.getFullYear(),
        interview.date.getMonth(),
        interview.date.getDate()
      );
      const diffDays = Math.floor((interviewDate.getTime() - today.getTime()) / (1000 * 60 * 60 * 24));
      if (diffDays === 0) {
        hasToday = true;
      } else if (diffDays > 0 && diffDays <= 3) {
        hasUpcoming = true;
      }
    }

    if (hasToday) return 2;
    if (hasUpcoming) return 1;
    return 0;
  }

  @Builder
  SampleDataBanner() {
    Row({ space: 10 }) {
      Image($r('sys.symbol.info_circle_fill'))
        .width(16)
        .height(16)
        .fillColor('#FF9500')

      Text('您正在查看示例数据')
        .fontSize(14)
        .fontColor(AppColors.TEXT_PRIMARY)
        .layoutWeight(1)

      Text('清除')
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.PRIMARY)
        .onClick(async () => {
          await dataManager.clearSampleData();
          this.showSampleBanner = false;
          this.loadJobs();
        })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .backgroundColor('rgba(255, 149, 0, 0.15)')
    .borderRadius(8)
    .margin({ left: 16, right: 16, top: 8 })
  }
}

// 职位卡片组件 - iOS风格（支持左滑操作）
@Component
struct JobCard {
  @Prop job: Record<string, Object>;
  @State cardOffset: number = 0;
  @State showingActionButtons: boolean = false;
  @State showingActionSheet: boolean = false;
  @State showingArchiveConfirmation: boolean = false;
  @State showingDeleteConfirmation: boolean = false;
  @State cardHeight: number = 0; // 存储卡片的实际高度

  private buttonWidth: number = 70;
  private totalButtonsWidth: number = 280; // 4个按钮 * 70

  build() {
    Stack({ alignContent: Alignment.End }) {
      // 背景操作按钮 - 只在滑动时显示
      if (this.cardOffset < 0) {
        Row({ space: 0 }) {
          this.ArchiveButton()
          this.PinButton()
          this.EditButton()
          this.DeleteButton()
        }
        .width(this.totalButtonsWidth)
        .height(this.cardHeight > 0 ? this.cardHeight : '100%')
      }

      // 主内容
      Column() {
        Row() {
          // 公司名和职位
          Column() {
            Row({ space: 6 }) {
              if (this.job.isPinned as boolean) {
                Text('📌')
                  .fontSize(12)
              }
              Text(this.job.companyName as string)
                .fontSize(20)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.TEXT_PRIMARY)
            }

            Text(this.job.position as string)
              .fontSize(16)
              .fontColor(AppColors.TEXT_SECONDARY)
              .margin({ top: 4 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          // 更多按钮
          Text('⋮')
            .fontSize(20)
            .fontColor(AppColors.TEXT_SECONDARY)
            .onClick(() => {
              this.showingActionSheet = true;
            })
        }
        .width('100%')

        // 动态进度条 - 参考iOS实现
        Row() {
          ForEach(this.getProgressNodes(), (node: ProgressNodeData, index: number) => {
            Row() {
              // 圆点
              Circle()
                .width(this.getCurrentIndex() >= index ? 12 : 8)
                .height(this.getCurrentIndex() >= index ? 12 : 8)
                .fill(this.getNodeColor(node, index))

              // 连接线（最后一个不显示）
              if (index < this.getProgressNodes().length - 1) {
                Row()
                  .layoutWeight(1)
                  .height(2)
                  .backgroundColor(this.getCurrentIndex() > index ? '#4CAF50' : '#D1D1D6')
              }
            }
            .layoutWeight(index < this.getProgressNodes().length - 1 ? 1 : 0)
          }, (node: ProgressNodeData, index: number) => `${node.type}-${index}`)
        }
        .width('100%')
        .margin({ top: 16 })

        // 状态文字 - 与节点对齐
        Row() {
          ForEach(this.getProgressNodes(), (node: ProgressNodeData, index: number) => {
            Text(node.label)
              .fontSize(11)
              .fontColor(this.getCurrentIndex() >= index ? this.getNodeColor(node, index) : AppColors.TEXT_SECONDARY)
              .layoutWeight(index < this.getProgressNodes().length - 1 ? 1 : 0)
              .textAlign(TextAlign.Start)
          }, (node: ProgressNodeData, index: number) => `label-${node.type}-${index}`)
        }
        .width('100%')
        .margin({ top: 6 })

        // 最近面试区域 - 与iOS保持一致
        this.RecentInterviewView()
      }
      .width('100%')
      .padding(16)
      .backgroundColor(AppColors.BACKGROUND_CARD)
      .borderRadius(12)
      .shadow({
        radius: 5,
        color: 'rgba(0, 0, 0, 0.05)',
        offsetX: 0,
        offsetY: 2
      })
      .offset({ x: this.cardOffset })
      .onAreaChange((oldValue: Area, newValue: Area) => {
        // 监听卡片高度变化
        this.cardHeight = Number(newValue.height);
      })
      .gesture(
        PanGesture({ direction: PanDirection.Horizontal })
          .onActionStart((event: GestureEvent) => {
            // 开始滑动
          })
          .onActionUpdate((event: GestureEvent) => {
            // 只允许向左滑动
            if (event.offsetX < -20) {
              const newOffset = Math.min(0, Math.max(-this.totalButtonsWidth, event.offsetX));
              this.cardOffset = newOffset;
            }
          })
          .onActionEnd((event: GestureEvent) => {
            // 判断是否显示按钮
            if (event.offsetX < -50 && this.cardOffset < -this.totalButtonsWidth / 3) {
              animateTo({ duration: 250, curve: Curve.EaseOut }, () => {
                this.cardOffset = -this.totalButtonsWidth;
                this.showingActionButtons = true;
              });
            } else {
              this.resetPosition();
            }
          })
      )
      .onClick(() => {
        if (this.showingActionButtons) {
          // 如果操作按钮显示中，收起按钮
          this.resetPosition();
        } else {
          // 否则跳转到详情页
          const j = this.job as Record<string, string>;
          router.pushUrl({
            url: 'pages/dashboard/JobDetailPage',
            params: { jobId: j.id }
          });
        }
      })
    }
    .width('100%')
    .borderRadius(12)
    .clip(true)
    .bindSheet($$this.showingActionSheet, this.ActionSheet(), {
      height: 300,
      showClose: true
    })
    .bindSheet($$this.showingArchiveConfirmation, this.ArchiveConfirmationSheet(), {
      height: 200,
      showClose: true
    })
    .bindSheet($$this.showingDeleteConfirmation, this.DeleteConfirmationSheet(), {
      height: 200,
      showClose: true
    })
  }

  @Builder
  RecentInterviewView() {
    if (this.job.interviews && (this.job.interviews as Object[]).length > 0) {
      Column() {
        Text('最近面试')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.TEXT_PRIMARY)
          .margin({ top: 16, bottom: 8 })
          .alignSelf(ItemAlign.Start)

        Row({ space: 12 }) {
          // 面试类型图标
          Column() {
            Text('🎥')
              .fontSize(16)
          }
          .width(32)
          .height(32)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(AppColors.PRIMARY)
          .borderRadius(16)

          // 面试信息
          Column() {
            Text(this.getInterviewTypeName(this.getLatestInterview()))
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppColors.TEXT_PRIMARY)

            Text(this.formatInterviewDateTime(this.getLatestInterview()))
              .fontSize(14)
              .fontColor(AppColors.TEXT_SECONDARY)
              .margin({ top: 2 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          // 状态标签
          this.getInterviewStatusBadge(this.getLatestInterview())
        }
        .width('100%')
        .padding({ top: 8, bottom: 8 })
      }
      .width('100%')
    }
  }

  getLatestInterview(): Record<string, Object> {
    const interviews = this.job.interviews as Object[];
    if (!interviews || interviews.length === 0) {
      return {} as Record<string, Object>;
    }
    const sorted = [...interviews].sort((a: Object, b: Object) => {
      const aDate = new Date((a as Record<string, Object>).date as string);
      const bDate = new Date((b as Record<string, Object>).date as string);
      return bDate.getTime() - aDate.getTime();
    });
    return sorted[0] as Record<string, Object>;
  }

  @Builder
  ArchiveButton() {
    Column() {
      Image($r('sys.symbol.archivebox_fill'))
        .width(16)
        .height(16)
        .fillColor('#FFFFFF')

      Text('归档')
        .fontSize(10)
        .fontColor('#FFFFFF')
        .margin({ top: 4 })
    }
    .width(this.buttonWidth)
    .height(this.cardHeight > 0 ? this.cardHeight : '100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(AppColors.TEXT_SECONDARY)
    .onClick(() => {
      this.showingArchiveConfirmation = true;
    })
  }

  @Builder
  PinButton() {
    Column() {
      Image($r((this.job.isPinned as boolean) ? 'sys.symbol.pin_slash_fill' : 'sys.symbol.pin_fill'))
        .width(16)
        .height(16)
        .fillColor('#FFFFFF')

      Text((this.job.isPinned as boolean) ? '取消置顶' : '置顶')
        .fontSize(10)
        .fontColor('#FFFFFF')
        .margin({ top: 4 })
    }
    .width(this.buttonWidth)
    .height(this.cardHeight > 0 ? this.cardHeight : '100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#FF9500')
    .onClick(() => {
      this.pinJob();
      this.resetPosition();
    })
  }

  @Builder
  EditButton() {
    Column() {
      Image($r('sys.symbol.square_and_pencil'))
        .width(16)
        .height(16)
        .fillColor('#FFFFFF')

      Text('编辑')
        .fontSize(10)
        .fontColor('#FFFFFF')
        .margin({ top: 4 })
    }
    .width(this.buttonWidth)
    .height(this.cardHeight > 0 ? this.cardHeight : '100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(AppColors.PRIMARY)
    .onClick(() => {
      this.editJob();
      this.resetPosition();
    })
  }

  @Builder
  DeleteButton() {
    Column() {
      Image($r('sys.symbol.trash_fill'))
        .width(16)
        .height(16)
        .fillColor('#FFFFFF')

      Text('删除')
        .fontSize(10)
        .fontColor('#FFFFFF')
        .margin({ top: 4 })
    }
    .width(this.buttonWidth)
    .height(this.cardHeight > 0 ? this.cardHeight : '100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#FF3B30')
    .onClick(() => {
      this.showingDeleteConfirmation = true;
    })
  }

  @Builder
  ActionSheet() {
    Column() {
      Text('选择操作')
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ top: 20, bottom: 20 })

      Column() {
        Button((this.job.isPinned as boolean) ? '取消置顶' : '置顶')
          .width('100%')
          .height(50)
          .fontSize(16)
          .fontColor(AppColors.PRIMARY)
          .backgroundColor(AppColors.BUTTON_SECONDARY)
          .onClick(() => {
            this.showingActionSheet = false;
            this.pinJob();
          })

        Button('编辑')
          .width('100%')
          .height(50)
          .fontSize(16)
          .fontColor(AppColors.PRIMARY)
          .backgroundColor(AppColors.BUTTON_SECONDARY)
          .margin({ top: 8 })
          .onClick(() => {
            this.showingActionSheet = false;
            this.editJob();
          })

        Button('归档')
          .width('100%')
          .height(50)
          .fontSize(16)
          .fontColor(AppColors.PRIMARY)
          .backgroundColor(AppColors.BUTTON_SECONDARY)
          .margin({ top: 8 })
          .onClick(() => {
            this.showingActionSheet = false;
            this.showingArchiveConfirmation = true;
          })

        Button('删除')
          .width('100%')
          .height(50)
          .fontSize(16)
          .fontColor('#FF3B30')
          .backgroundColor(AppColors.BUTTON_SECONDARY)
          .margin({ top: 8 })
          .onClick(() => {
            this.showingActionSheet = false;
            this.showingDeleteConfirmation = true;
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
    }
    .width('100%')
  }

  @Builder
  ArchiveConfirmationSheet() {
    Column() {
      Text('确认归档')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ top: 20, bottom: 12 })

      Text('归档后的职位将移至归档列表')
        .fontSize(15)
        .fontColor(AppColors.TEXT_SECONDARY)
        .margin({ bottom: 24 })

      Row({ space: 12 }) {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .fontSize(16)
          .fontColor(AppColors.TEXT_PRIMARY)
          .backgroundColor(AppColors.BUTTON_SECONDARY)
          .onClick(() => {
            this.showingArchiveConfirmation = false;
          })

        Button('确认归档')
          .layoutWeight(1)
          .height(44)
          .fontSize(16)
          .fontColor('#FFFFFF')
          .backgroundColor('#FF3B30')
          .onClick(() => {
            this.showingArchiveConfirmation = false;
            this.archiveJob();
            this.resetPosition();
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
    }
    .width('100%')
  }

  @Builder
  DeleteConfirmationSheet() {
    Column() {
      Text('确认删除')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ top: 20, bottom: 12 })

      Text(`确定要删除「${this.job.companyName} - ${this.job.position}」吗？此操作无法撤销。`)
        .fontSize(15)
        .fontColor(AppColors.TEXT_SECONDARY)
        .textAlign(TextAlign.Center)
        .margin({ bottom: 24, left: 16, right: 16 })

      Row({ space: 12 }) {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .fontSize(16)
          .fontColor(AppColors.TEXT_PRIMARY)
          .backgroundColor(AppColors.BUTTON_SECONDARY)
          .onClick(() => {
            this.showingDeleteConfirmation = false;
          })

        Button('删除')
          .layoutWeight(1)
          .height(44)
          .fontSize(16)
          .fontColor('#FFFFFF')
          .backgroundColor('#FF3B30')
          .onClick(() => {
            this.showingDeleteConfirmation = false;
            this.deleteJob();
            this.resetPosition();
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
    }
    .width('100%')
  }

  resetPosition(): void {
    animateTo({ duration: 250, curve: Curve.EaseOut }, () => {
      this.cardOffset = 0;
      this.showingActionButtons = false;
    });
  }

  pinJob(): void {
    const j = this.job as Record<string, Object>;
    const jobData: Job = new Job(
      j.companyName as string,
      j.position as string,
      j.salary as string,
      j.id as string,
      j.status as JobStatus,
      j.interviews as Interview[],
      j.applicationDate as Date | undefined,
      j.location as string | undefined,
      j.description as string | undefined,
      j.notes as string | undefined,
      j.contactPerson as string | undefined,
      j.contactEmail as string | undefined,
      j.contactPhone as string | undefined,
      j.isFavorite as boolean,
      !(j.isPinned as boolean),
      j.selectedResumeId as string | undefined,
      j.isArchived as boolean,
      j.jobUrl as string | undefined,
      j.descriptionType as DescriptionType,
      j.descriptionImagePaths as string[] | undefined,
      j.statusUpdatedAt as Date | undefined,
      j.createdAt as Date
    );
    dataManager.updateJob(jobData);
    // 触发刷新
    AppStorage.setOrCreate('dashboardRefreshTrigger', Date.now());
  }

  editJob(): void {
    const j = this.job as Record<string, string>;
    router.pushUrl({
      url: 'pages/dashboard/AddJobPage',
      params: { jobId: j.id, isEdit: true }
    });
  }

  archiveJob(): void {
    const j = this.job as Record<string, string>;
    dataManager.archiveJob(j.id);
    // 触发刷新
    AppStorage.setOrCreate('dashboardRefreshTrigger', Date.now());
    AppStorage.setOrCreate('profileRefreshTrigger', Date.now());
  }

  deleteJob(): void {
    const j = this.job as Record<string, string>;
    dataManager.deleteJob(j.id);
    // 触发刷新
    AppStorage.setOrCreate('dashboardRefreshTrigger', Date.now());
    AppStorage.setOrCreate('profileRefreshTrigger', Date.now());
  }

  getInterviewTypeName(interview: Record<string, Object>): string {
    const customName = interview.customTypeName as string;
    if (customName && customName.length > 0) {
      return customName;
    }
    const type = interview.type as string;
    switch (type) {
      case 'phone':
        return '电话面试';
      case 'video':
        return '视频面试';
      case 'onsite':
        return '现场面试';
      case 'ability':
        return '能力测试';
      case 'culture':
        return '文化面试';
      default:
        return '面试';
    }
  }

  formatInterviewDateTime(interview: Record<string, Object>): string {
    const date = new Date(interview.date as string);
    const month = date.getMonth() + 1;
    const day = date.getDate();
    const startTime = interview.startTime as string;
    const endTime = interview.endTime as string;
    return `${month}月${day}日 ${startTime} - ${endTime}`;
  }

  @Builder
  getInterviewStatusBadge(interview: Record<string, Object>) {
    // 优先显示面试结果
    if (interview.result && interview.result !== 'none') {
      Text(this.getResultDisplayName(interview.result as string))
        .fontSize(12)
        .fontColor(this.getResultColor(interview.result as string))
        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
        .backgroundColor(this.hexToRgba(this.getResultColor(interview.result as string), 0.1))
        .borderRadius(12)
    } else {
      // 没有结果时显示状态
      Text(this.getStatusDisplayName(interview.status as string))
        .fontSize(12)
        .fontColor(this.getStatusColor(interview.status as string))
        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
        .backgroundColor(this.hexToRgba(this.getStatusColor(interview.status as string), 0.1))
        .borderRadius(12)
    }
  }

  getResultDisplayName(result: string): string {
    switch (result) {
      case 'success':
        return '通过';
      case 'failure':
        return '未通过';
      case 'pending':
        return '等待结果';
      default:
        return '';
    }
  }

  getResultColor(result: string): string {
    switch (result) {
      case 'success':
        return '#34C759';
      case 'failure':
        return '#FF3B30';
      case 'pending':
        return '#FF9500';
      default:
        return AppColors.TEXT_SECONDARY;
    }
  }

  getStatusDisplayName(status: string): string {
    switch (status) {
      case 'scheduled':
        return '已安排';
      case 'rescheduled':
        return '已改期';
      case 'completed':
        return '已完成';
      case 'canceled':
        return '已取消';
      default:
        return '';
    }
  }

  getStatusColor(status: string): string {
    switch (status) {
      case 'scheduled':
      case 'rescheduled':
        return AppColors.PRIMARY;
      case 'completed':
        return '#A78BFA';
      case 'canceled':
        return AppColors.TEXT_SECONDARY;
      default:
        return AppColors.TEXT_SECONDARY;
    }
  }

  hexToRgba(hex: string, alpha: number): string {
    const r = parseInt(hex.slice(1, 3), 16);
    const g = parseInt(hex.slice(3, 5), 16);
    const b = parseInt(hex.slice(5, 7), 16);
    return `rgba(${r}, ${g}, ${b}, ${alpha})`;
  }

  // 获取动态进度节点
  getProgressNodes(): ProgressNodeData[] {
    const nodes: ProgressNodeData[] = [];
    nodes.push({ type: 'wishlist', label: '意愿' });
    nodes.push({ type: 'applied', label: '申请' });

    // 动态添加面试节点
    const interviews = this.job.interviews as Object[];
    if (interviews && interviews.length > 0) {
      const sortedInterviews = [...interviews].sort((a: Object, b: Object) => {
        const aDate = new Date((a as Record<string, Object>).date as string);
        const bDate = new Date((b as Record<string, Object>).date as string);
        return aDate.getTime() - bDate.getTime();
      });
      sortedInterviews.forEach((interview: Object, i: number) => {
        const iv = interview as Record<string, string>;
        nodes.push({
          type: 'interview',
          label: i === 0 ? '面试' : `${i + 1}面`,
          interviewStatus: iv.status,
          interviewResult: iv.result
        });
      });
    } else {
      nodes.push({ type: 'interview_placeholder', label: '面试' });
    }

    nodes.push({ type: 'offer', label: '录用' });
    return nodes;
  }

  // 获取当前进度索引
  getCurrentIndex(): number {
    const nodes = this.getProgressNodes();
    const status = this.job.status as string;

    if (status === 'rejected') {
      for (let i = nodes.length - 1; i >= 0; i--) {
        if (nodes[i].type === 'interview') {
          return i;
        }
      }
      return 1;
    }

    if (status === 'interviewing') {
      for (let i = nodes.length - 1; i >= 0; i--) {
        if (nodes[i].type === 'interview' || nodes[i].type === 'interview_placeholder') {
          return i;
        }
      }
      return 2;
    }

    if (status === 'offer') {
      return nodes.length - 1;
    }

    if (status === 'applied') {
      return 1;
    }

    return 0;
  }

  // 获取节点颜色 - 参考iOS实现
  getNodeColor(node: ProgressNodeData, index: number): string {
    const currentIdx = this.getCurrentIndex();

    // 未激活的节点
    if (currentIdx < index) {
      return '#D1D1D6';
    }

    // 面试节点特殊处理
    if (node.type === 'interview') {
      if (node.interviewResult === 'failure') {
        return '#F44336'; // 红色 - 面试失败
      }
      if (node.interviewResult === 'success') {
        return '#4CAF50'; // 绿色 - 面试通过
      }
      if (node.interviewResult === 'pending') {
        return '#FF9800'; // 橙色 - 等待结果
      }
      // 没有结果时根据状态显示
      if (node.interviewStatus === 'completed') {
        return '#A78BFA'; // 紫色 - 已完成等待结果
      }
      if (node.interviewStatus === 'scheduled' || node.interviewStatus === 'rescheduled') {
        return '#2196F3'; // 蓝色 - 已安排
      }
      if (node.interviewStatus === 'canceled') {
        return '#9E9E9E'; // 灰色 - 已取消
      }
      return '#2196F3';
    }

    // 面试占位节点
    if (node.type === 'interview_placeholder') {
      if (index <= currentIdx) {
        if (this.job.status === 'offer') {
          return '#4CAF50'; // 绿色
        }
        return '#2196F3'; // 蓝色
      }
      return '#D1D1D6';
    }

    // 当前节点
    if (index === currentIdx) {
      if (node.type === 'applied') {
        const interviews = this.job.interviews as Object[];
        if (this.job.status === 'rejected' && (!interviews || interviews.length === 0)) {
          return '#F44336'; // 红色 - 申请被直接拒绝
        }
        return '#2196F3'; // 蓝色
      }
      if (node.type === 'offer') {
        return '#4CAF50'; // 绿色
      }
      return '#9E9E9E'; // 灰色 - 意愿节点
    }

    // 已通过的节点（在当前节点之前）显示绿色
    return '#4CAF50';
  }

  getJobStatusDisplayName(status: string): string {
    switch (status) {
      case 'wishlist':
        return '意向';
      case 'applied':
        return '已投递';
      case 'interviewing':
        return '面试中';
      case 'offer':
        return '已录用';
      case 'rejected':
        return '已拒绝';
      default:
        return '';
    }
  }

  getJobStatusColor(status: string): string {
    switch (status) {
      case 'wishlist':
        return '#FF9500';
      case 'applied':
        return '#5856D6';
      case 'interviewing':
        return AppColors.PRIMARY;
      case 'offer':
        return '#34C759';
      case 'rejected':
        return '#FF3B30';
      default:
        return AppColors.TEXT_SECONDARY;
    }
  }

  getStatusColorLight(status: string): string {
    switch (status) {
      case 'wishlist':
        return 'rgba(255, 149, 0, 0.1)';
      case 'applied':
        return 'rgba(88, 86, 214, 0.1)';
      case 'interviewing':
        return 'rgba(0, 122, 255, 0.1)';
      case 'offer':
        return 'rgba(52, 199, 89, 0.1)';
      case 'rejected':
        return 'rgba(255, 59, 48, 0.1)';
      default:
        return 'rgba(142, 142, 147, 0.1)';
    }
  }
}

// Calendar 页面 - iOS风格 (添加面试日期标记)
@Component
struct CalendarPage {
  @Prop @Watch('onRefreshChange') refreshTrigger: number = 0;
  @State currentDate: Date = new Date();
  @State allInterviews: Interview[] = [];
  @State selectedDayInterviews: Interview[] = [];
  @State selectedDay: number = new Date().getDate();

  aboutToAppear(): void {
    this.loadInterviews();
  }

  onRefreshChange(): void {
    this.loadInterviews();
  }

  loadInterviews(): void {
    this.allInterviews = dataManager.getAllInterviews();
    this.updateSelectedDayInterviews();
  }

  updateSelectedDayInterviews(): void {
    const selectedDate = new Date(this.currentDate.getFullYear(), this.currentDate.getMonth(), this.selectedDay);
    this.selectedDayInterviews = this.allInterviews.filter((interview: Interview) => {
      const interviewDate = interview.date;
      return interviewDate.getDate() === selectedDate.getDate() &&
        interviewDate.getMonth() === selectedDate.getMonth() &&
        interviewDate.getFullYear() === selectedDate.getFullYear();
    });
  }

  hasInterviewOnDay(day: number): boolean {
    const checkDate = new Date(this.currentDate.getFullYear(), this.currentDate.getMonth(), day);
    return this.allInterviews.some((interview: Interview) => {
      const interviewDate = interview.date;
      return interviewDate.getDate() === checkDate.getDate() &&
        interviewDate.getMonth() === checkDate.getMonth() &&
        interviewDate.getFullYear() === checkDate.getFullYear();
    });
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column() {
        Scroll() {
          Column() {
            // 日历视图 - iOS风格
            Column() {
            // 月份导航
            Row() {
              Image($r('sys.symbol.chevron_left'))
                .width(20)
                .height(20)
                .fillColor(AppColors.PRIMARY)
                .onClick(() => {
                  this.currentDate = new Date(this.currentDate.getFullYear(), this.currentDate.getMonth() - 1, 1);
                  this.loadInterviews();
                })

              Text(this.formatMonth(this.currentDate))
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.TEXT_PRIMARY)
                .layoutWeight(1)
                .textAlign(TextAlign.Center)

              Image($r('sys.symbol.chevron_right'))
                .width(20)
                .height(20)
                .fillColor(AppColors.PRIMARY)
                .onClick(() => {
                  this.currentDate = new Date(this.currentDate.getFullYear(), this.currentDate.getMonth() + 1, 1);
                  this.loadInterviews();
                })
            }
            .width('100%')
            .padding({ bottom: 16 })

            // 星期标题 - iOS风格（统一颜色）
            Grid() {
              ForEach(['日', '一', '二', '三', '四', '五', '六'], (day: string) => {
                GridItem() {
                  Text(day)
                    .fontSize(13)
                    .fontColor(AppColors.TEXT_SECONDARY)
                    .fontWeight(FontWeight.Medium)
                }
              })
            }
            .columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr')
            .height(30)

            // 日期网格
            Grid() {
              ForEach(this.getDaysInMonth(), (day: number) => {
                GridItem() {
                  if (day > 0) {
                    Column() {
                      Text(day.toString())
                        .fontSize(17)
                        .fontColor(this.isToday(day) ? '#FFFFFF' : (this.selectedDay === day ? AppColors.PRIMARY : '#000000'))
                        .fontWeight(this.isToday(day) || this.selectedDay === day ? FontWeight.Medium : FontWeight.Normal)

                      // 面试标记点
                      if (this.hasInterviewOnDay(day)) {
                        Circle()
                          .width(6)
                          .height(6)
                          .fill(this.isToday(day) ? '#FFFFFF' : '#FF9500')
                          .margin({ top: 2 })
                      }
                    }
                    .width(36)
                    .height(44)
                    .justifyContent(FlexAlign.Center)
                    .backgroundColor(this.isToday(day) ? AppColors.PRIMARY : (this.selectedDay === day ? '#E6F3FF' : Color.Transparent))
                    .borderRadius(8)
                    .onClick(() => {
                      this.selectedDay = day;
                      this.updateSelectedDayInterviews();
                    })
                  }
                }
              })
            }
            .columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr')
            .rowsGap(4)
            .columnsGap(4)
            .margin({ top: 8 })
          }
          .width('100%')
          .padding(16)
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ left: 16, right: 16, top: 16 })

          // 选中日期的面试
          Column() {
            Text(`${this.currentDate.getMonth() + 1}月${this.selectedDay}日面试`)
              .fontSize(20)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppColors.TEXT_PRIMARY)
              .margin({ bottom: 16 })

            if (this.selectedDayInterviews.length === 0) {
              Column() {
                // 日历图标带勾
                Stack() {
                  Image($r('sys.symbol.calendar'))
                    .width(50)
                    .height(50)
                    .fillColor(AppColors.PRIMARY)

                  Image($r('sys.symbol.checkmark_circle_fill'))
                    .width(20)
                    .height(20)
                    .fillColor('#34C759')
                    .position({ x: 35, y: 35 })
                }

                Text('当天无面试安排')
                  .fontSize(16)
                  .fontColor(AppColors.TEXT_PRIMARY)
                  .margin({ top: 16 })

                Text('您可以点击右下角的"+"按钮添加面试')
                  .fontSize(14)
                  .fontColor(AppColors.TEXT_SECONDARY)
                  .margin({ top: 8 })
              }
              .width('100%')
              .padding({ top: 40, bottom: 40 })
            } else {
              ForEach(this.selectedDayInterviews, (interview: Interview) => {
                Row({ space: 12 }) {
                  Column() {
                    Text('🎥')
                      .fontSize(16)
                  }
                  .width(32)
                  .height(32)
                  .justifyContent(FlexAlign.Center)
                  .backgroundColor(AppColors.PRIMARY)
                  .borderRadius(16)

                  Column() {
                    Text(interview.companyName)
                      .fontSize(16)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(AppColors.TEXT_PRIMARY)

                    Text(interview.jobTitle)
                      .fontSize(14)
                      .fontColor(AppColors.TEXT_SECONDARY)
                      .margin({ top: 2 })

                    Text(`${interview.startTime} - ${interview.getTypeDisplayName()}`)
                      .fontSize(14)
                      .fontColor(AppColors.TEXT_SECONDARY)
                      .margin({ top: 4 })
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)

                  Image($r('sys.symbol.chevron_right'))
                    .width(14)
                    .height(14)
                    .fillColor('#C7C7CC')
                }
                .width('100%')
                .padding(12)
                .backgroundColor(AppColors.BACKGROUND_CARD)
                .borderRadius(10)
                .margin({ bottom: 8 })
                .onClick(() => {
                  router.pushUrl({
                    url: 'pages/calendar/InterviewDetailPage',
                    params: {
                      interviewId: interview.id,
                      jobId: interview.jobId
                    }
                  });
                })
              })
            }
          }
          .width('100%')
          .padding(16)
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ left: 16, right: 16, top: 16 })
          .alignItems(HorizontalAlign.Start)
          }
          .padding({ bottom: 100 })
        }
        .layoutWeight(1)
      }
      .width('100%')
      .height('100%')

      // 浮动添加按钮
      Button() {
        Text('+')
          .fontSize(28)
          .fontColor('#FFFFFF')
          .fontWeight(FontWeight.Medium)
      }
      .width(50)
      .height(50)
      .backgroundColor(AppColors.PRIMARY)
      .borderRadius(25)
      .shadow({
        radius: 8,
        color: 'rgba(0, 122, 255, 0.4)',
        offsetX: 0,
        offsetY: 4
      })
      .margin({ right: 20, bottom: 20 })
      .onClick(() => {
        router.pushUrl({ url: 'pages/dashboard/AddInterviewPage' });
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(AppColors.BACKGROUND_SECONDARY)
  }

  formatMonth(date: Date): string {
    return `${date.getFullYear()}年${date.getMonth() + 1}月`;
  }

  getDaysInMonth(): number[] {
    const year = this.currentDate.getFullYear();
    const month = this.currentDate.getMonth();
    const firstDay = new Date(year, month, 1).getDay();
    const daysInMonth = new Date(year, month + 1, 0).getDate();

    const days: number[] = [];
    for (let i = 0; i < firstDay; i++) {
      days.push(0);
    }
    for (let i = 1; i <= daysInMonth; i++) {
      days.push(i);
    }
    return days;
  }

  isToday(day: number): boolean {
    const today = new Date();
    return this.currentDate.getFullYear() === today.getFullYear() &&
      this.currentDate.getMonth() === today.getMonth() &&
      day === today.getDate();
  }
}

// 面试卡片组件 - iOS风格
@Component
struct InterviewCard {
  @Prop interview: Record<string, Object>;

  build() {
    Row({ space: 12 }) {
      // 面试类型图标
      Column() {
        Text('🎥')
          .fontSize(16)
      }
      .width(32)
      .height(32)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(AppColors.PRIMARY)
      .borderRadius(16)

      Column() {
        Text(this.interview.companyName as string)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.TEXT_PRIMARY)

        Text(this.interview.jobTitle as string)
          .fontSize(14)
          .fontColor(AppColors.TEXT_SECONDARY)
          .margin({ top: 2 })

        Text(`${this.formatDate(this.interview.date as number)} ${this.interview.startTime as string}`)
          .fontSize(14)
          .fontColor(AppColors.TEXT_SECONDARY)
          .margin({ top: 4 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Image($r('sys.symbol.chevron_right'))
        .width(14)
        .height(14)
        .fillColor('#C7C7CC')
    }
    .width('100%')
    .padding(12)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(10)
    .margin({ bottom: 8 })
  }

  formatDate(timestamp: number): string {
    const date = new Date(timestamp);
    return `${date.getMonth() + 1}月${date.getDate()}日`;
  }
}

// AI Chat 页面 - iOS风格 (使用真实API)
@Component
struct AIChatPage {
  @Prop @Watch('onRefreshChange') refreshTrigger: number = 0;
  @State messages: ChatMessage[] = [];
  @State inputText: string = '';
  @State isLoading: boolean = false;
  @State currentPersona: AIPersonaType = AIPersonaType.EUNUCH_MODE;
  @State showPersonaSelector: boolean = false;
  @State showUpgradePrompt: boolean = false;
  @State showHistorySheet: boolean = false;
  @State showSheet: boolean = false;
  @State activeSheet: string = ''; // 'persona', 'upgrade', 'history', 'login'
  @State currentTheme: AIThemeConfig = getThemeConfig(AIPersonaType.EUNUCH_MODE);
  @State remainingCalls: number = 15;
  @State isPro: boolean = false;
  @State isLoggedIn: boolean = false;
  @State hasAIConsent: boolean = false;
  @State chatHistory: AIChatHistoryRecord[] = [];
  private scroller: Scroller = new Scroller();
  private temporaryGreetingId: string = '';
  private userHasRepliedToGreeting: boolean = false;
  private welcomeTimerId: number = -1;
  private readonly freeMonthlyLimit: number = 15;

  async onRefreshChange(): Promise<void> {
    // 当refreshTrigger变化时，重新检查登录状态与AI同意状态
    await this.refreshAIAccessState();
  }

  async aboutToAppear(): Promise<void> {
    this.currentPersona = dataManager.selectedPersona;
    this.currentTheme = getThemeConfig(this.currentPersona);
    this.isPro = dataManager.isPro;
    this.remainingCalls = dataManager.getRemainingAICalls();
    
    // 检查登录状态与AI同意状态
    await this.refreshAIAccessState();
    
    // 只有登录且已同意AI条款后才显示欢迎消息
    if (this.isLoggedIn && this.hasAIConsent) {
      this.streamWelcomeMessage();
    }
  }

  async refreshAIAccessState(): Promise<void> {
    await this.checkLoginStatus();
    if (this.isLoggedIn) {
      const synced = await dataManager.syncAIConsentFromServer();
      if (!synced) {
        await dataManager.reloadAIConsentForCurrentAccount();
      }
    } else {
      await dataManager.reloadAIConsentForCurrentAccount();
    }
    this.hasAIConsent = dataManager.aiConsent;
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

  aboutToDisappear(): void {
    if (this.temporaryGreetingId && !this.userHasRepliedToGreeting) {
      const index = this.messages.findIndex(m => m.id === this.temporaryGreetingId);
      if (index !== -1) {
        this.messages = [...this.messages.slice(0, index), ...this.messages.slice(index + 1)];
      }
    }
    if (this.welcomeTimerId !== -1) {
      clearTimeout(this.welcomeTimerId);
      this.welcomeTimerId = -1;
    }
    this.temporaryGreetingId = '';
    this.userHasRepliedToGreeting = false;
  }

  streamWelcomeMessage(): void {
    const fullContent = AIPersonaTypeUtil.getWelcomeMessage(this.currentPersona, dataManager.userName);
    const welcomeMessage = new ChatMessage(
      ChatMessageRole.ASSISTANT,
      '',
      undefined,
      undefined,
      ChatMessageStatus.STREAMING
    );
    this.messages = [...this.messages, welcomeMessage];
    this.temporaryGreetingId = welcomeMessage.id;
    this.userHasRepliedToGreeting = false;

    // 逐字输出动画
    const characters = fullContent.split('');
    let currentIndex = 0;
    const baseDelay = 35; // 35ms per character

    const typeNextChar = () => {
      if (currentIndex < characters.length) {
        const char = characters[currentIndex];
        const messageIndex = this.messages.findIndex(m => m.id === welcomeMessage.id);
        
        if (messageIndex !== -1) {
          // 更新消息内容
          const updatedMessage = new ChatMessage(
            ChatMessageRole.ASSISTANT,
            this.messages[messageIndex].content + char,
            welcomeMessage.id,
            this.messages[messageIndex].timestamp,
            ChatMessageStatus.STREAMING,
            this.messages[messageIndex].sceneType
          );
          
          const newMessages = [...this.messages];
          newMessages[messageIndex] = updatedMessage;
          this.messages = newMessages;
        }

        currentIndex++;

        // 根据字符类型调整延迟
        let delay = baseDelay;
        if ('，。！？,.!?;；'.includes(char)) {
          delay = 100; // 标点符号后停顿100ms
        } else if (char === '\n') {
          delay = 150; // 换行后停顿150ms
        }

        this.welcomeTimerId = setTimeout(typeNextChar, delay);
      } else {
        // 输出完成，标记为已发送
        const messageIndex = this.messages.findIndex(m => m.id === welcomeMessage.id);
        if (messageIndex !== -1) {
          const completedMessage = new ChatMessage(
            ChatMessageRole.ASSISTANT,
            this.messages[messageIndex].content,
            welcomeMessage.id,
            this.messages[messageIndex].timestamp,
            ChatMessageStatus.SENT,
            this.messages[messageIndex].sceneType
          );
          
          const newMessages = [...this.messages];
          newMessages[messageIndex] = completedMessage;
          this.messages = newMessages;
        }
        this.welcomeTimerId = -1;
      }
    };

    typeNextChar();
  }

  build() {
    Stack() {
      Column() {
        // 顶部导航栏 - 根据人格主题显示不同样式
        Column() {
          Row() {
            // 左侧人格图标
            Column() {
              Text(this.currentTheme.badgeIcon)
                .fontSize(16)
            }
            .width(32)
            .height(32)
            .backgroundColor(this.currentTheme.headerBackgroundColor)
            .borderRadius(16)
            .justifyContent(FlexAlign.Center)

          // 标题
          Column() {
            Text('AI 求职助手')
              .fontSize(17)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppColors.TEXT_PRIMARY)
          }
          .margin({ left: 8 })

          Blank()

          // AI 使用次数标签（免费用户显示）
          if (!this.isPro) {
            Row({ space: 4 }) {
              if (dataManager.hasReachedAILimit()) {
                Text('⚠️')
                  .fontSize(12)
                Text('升级Pro')
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#FF9500')
              } else {
                Text('✨')
                  .fontSize(12)
                Text(this.remainingCalls.toString())
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AppColors.PRIMARY)
              }
            }
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor(dataManager.hasReachedAILimit() ? 'rgba(255, 149, 0, 0.15)' : 'rgba(0, 122, 255, 0.12)')
            .borderRadius(12)
            .margin({ right: 8 })
            .onClick(() => {
              if (dataManager.hasReachedAILimit()) {
                console.info('Index AIChatPage: UsageBadge clicked');
                this.activeSheet = 'upgrade';
                this.showSheet = true;
              }
            })
          }

          // 更多菜单按钮
          Button() {
            Text('⋯')
              .fontSize(20)
              .fontColor(AppColors.TEXT_SECONDARY)
          }
          .width(32)
          .height(32)
          .backgroundColor(AppColors.BACKGROUND_TERTIARY)
          .borderRadius(16)
          .bindMenu([
            {
              value: '新建对话',
              action: () => {
                this.saveAndStartNewChat();
              }
            },
            {
              value: '切换人格',
              action: () => {
                console.info('Index AIChatPage: menu switch persona');
                this.activeSheet = 'persona';
                this.showSheet = true;
              }
            },
            {
              value: '历史对话',
              action: () => {
                this.activeSheet = 'history';
                this.showSheet = true;
              }
            }
          ])
        }
        .width('100%')
        .height(44)
        .padding({ left: 16, right: 16 })

        // 人格标签（可点击切换）- 左对齐
        Row({ space: 6 }) {
          Text(this.currentTheme.badgeIcon)
            .fontSize(12)
          Text(AIPersonaTypeUtil.getDisplayName(this.currentPersona))
            .fontSize(13)
            .fontColor(this.currentTheme.primaryColor)
          Text('点击切换')
            .fontSize(11)
            .fontColor(AppColors.TEXT_TERTIARY)
        }
        .width('100%')
        .justifyContent(FlexAlign.Start)
        .padding({ left: 16, top: 4, bottom: 8, right: 16 })
        .onClick(() => {
          console.info('Index AIChatPage: persona switch clicked');
          this.activeSheet = 'persona';
          this.showSheet = true;
        })
      }
      .width('100%')
      .backgroundColor(this.currentTheme.headerBackgroundColor)

      // 消息列表
      List({ scroller: this.scroller }) {
        // 顶部用户信息和AI介绍
        ListItem() {
          this.ChatHeaderView()
        }

        ForEach(this.messages, (message: ChatMessage) => {
          ListItem() {
            this.MessageBubble(message)
          }
        }, (message: ChatMessage) => message.id + '_' + message.status + '_' + message.content.length.toString())
      }
      .width('100%')
      .layoutWeight(1)
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })

      // 输入区域
      Row({ space: 12 }) {
        Row() {
          TextInput({ placeholder: '输入你的问题...', text: this.inputText })
            .layoutWeight(1)
            .height(40)
            .backgroundColor(Color.Transparent)
            .fontSize(16)
            .placeholderColor(AppColors.TEXT_TERTIARY)
            .caretColor(AppColors.PRIMARY)
            .onChange((value: string) => {
              this.inputText = value;
            })
            .onSubmit(() => {
              this.sendMessage();
            })
        }
        .layoutWeight(1)
        .height(44)
        .backgroundColor(AppColors.BACKGROUND_CARD)
        .borderRadius(22)
        .padding({ left: 16, right: 16 })
        .border({ width: 1, color: '#E8E8E8' })

        Button() {
          if (this.isLoading) {
            LoadingProgress()
              .width(18)
              .height(18)
              .color(AppColors.TEXT_SECONDARY)
          } else {
            Text('↑')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.TEXT_SECONDARY)
          }
        }
        .width(36)
        .height(36)
        .backgroundColor(AppColors.BACKGROUND_TERTIARY)
        .borderRadius(18)
        .enabled(!this.isLoading)
        .onClick(() => {
          this.sendMessage();
        })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })
      .backgroundColor(AppColors.BACKGROUND_CARD)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.BACKGROUND_CARD)
      // 未登录遮罩层
      if (!this.isLoggedIn) {
        Column() {
          Column() {
            Text('🔐')
              .fontSize(60)
              .margin({ bottom: 16 })

            Text('需要登录')
              .fontSize(24)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.TEXT_PRIMARY)
              .margin({ bottom: 8 })

            Text('使用AI功能需要先登录账号')
              .fontSize(16)
              .fontColor(AppColors.TEXT_SECONDARY)
              .margin({ bottom: 32 })

            Button('立即登录')
              .width(200)
              .height(44)
              .fontSize(16)
              .fontColor('#FFFFFF')
              .backgroundColor(AppColors.PRIMARY)
              .borderRadius(22)
              .onClick(() => {
                router.pushUrl({ url: 'pages/profile/AccountSettingsPage' });
              })
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
        }
        .width('100%')
        .height('100%')
        .backgroundColor('rgba(255, 255, 255, 0.95)')
        .justifyContent(FlexAlign.Center)
      } else if (!this.hasAIConsent) {
        Column() {
          Column({ space: 14 }) {
            Text('🛡️')
              .fontSize(56)

            Text('使用 AI 功能前需先同意条款')
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.TEXT_PRIMARY)
              .textAlign(TextAlign.Center)

            Text('为了保障你的数据安全，使用 AI 前请先阅读并同意《用户协议》和《隐私政策》。')
              .fontSize(14)
              .lineHeight(22)
              .fontColor(AppColors.TEXT_SECONDARY)
              .textAlign(TextAlign.Center)
              .padding({ left: 8, right: 8 })

            Row() {
              Text('《用户协议》')
                .fontSize(14)
                .fontColor(AppColors.PRIMARY)
                .onClick(() => {
                  this.openPolicyUrl('https://stevyin.com/jobpal/terms');
                })

              Text('  和  ')
                .fontSize(14)
                .fontColor(AppColors.TEXT_SECONDARY)

              Text('《隐私政策》')
                .fontSize(14)
                .fontColor(AppColors.PRIMARY)
                .onClick(() => {
                  this.openPolicyUrl('https://stevyin.com/jobpal/privacy');
                })
            }
            .justifyContent(FlexAlign.Center)

            Button('同意并开始使用')
              .width(220)
              .height(44)
              .fontSize(16)
              .fontColor('#FFFFFF')
              .backgroundColor(AppColors.PRIMARY)
              .borderRadius(22)
              .margin({ top: 8 })
              .onClick(async () => {
                await dataManager.setAIConsent(true);
                this.hasAIConsent = true;
                if (this.messages.length === 0) {
                  this.streamWelcomeMessage();
                }
              })
          }
          .width('100%')
          .padding({ left: 24, right: 24 })
          .justifyContent(FlexAlign.Center)
        }
        .width('100%')
        .height('100%')
        .backgroundColor('rgba(255, 255, 255, 0.95)')
        .justifyContent(FlexAlign.Center)
      }
    }
    .width('100%')
    .height('100%')
    .bindSheet($$this.showSheet, this.UnifiedSheet(), {
      height: this.activeSheet === 'persona' ? '70%' : (this.activeSheet === 'upgrade' || this.activeSheet === 'login' ? 350 : '60%'),
      showClose: true,
      onDisappear: () => {
        this.activeSheet = '';
      }
    })
  }

  @Builder
  UnifiedSheet() {
    if (this.activeSheet === 'persona') {
      this.PersonaSelectorSheet()
    } else if (this.activeSheet === 'upgrade') {
      this.UpgradePromptSheet()
    } else if (this.activeSheet === 'history') {
      this.ChatHistorySheet()
    }
  }

  // 聊天页面顶部 - 显示用户头像和AI介绍
  @Builder
  ChatHeaderView() {
    Column() {
      // 顶部留白
    }
    .width('100%')
    .height(20)
  }

  @Builder
  MessageBubble(message: ChatMessage) {
    Column() {
      if (message.role === ChatMessageRole.USER) {
        Row() {
          Blank()
          Column() {
            Text(message.content)
              .fontSize(15)
              .fontColor(AppColors.TEXT_PRIMARY)
              .lineHeight(22)
          }
          .constraintSize({ maxWidth: '80%' })
          .padding(12)
          .backgroundColor(AppColors.BACKGROUND_TERTIARY)
          .borderRadius(16)
        }
        .width('100%')
      } else {
        // AI消息 - 左对齐
        Row() {
          // AI头像 - 使用统一的 AI 标志（sparkles）
          Stack() {
            Circle()
              .width(28)
              .height(28)
              .fill(this.currentTheme.primaryColor)
              .opacity(0.25)
            
            Text('✨')
              .fontSize(14)
          }
          .width(28)
          .height(28)
          .margin({ right: 8, top: 4 })

          Column() {
            if (message.status === ChatMessageStatus.STREAMING && message.content.length === 0) {
              Row({ space: 4 }) {
                LoadingProgress()
                  .width(16)
                  .height(16)
                  .color(this.currentTheme.primaryColor)
                Text('正在思考...')
                  .fontSize(14)
                  .fontColor(AppColors.TEXT_SECONDARY)
              }
            } else {
              Text(message.content)
                .fontSize(15)
                .fontColor(this.currentTheme.bubbleTextColor)
                .lineHeight(22)
            }
          }
          .constraintSize({ maxWidth: '75%' })
          .padding(12)
          .backgroundColor(this.currentTheme.bubbleBackgroundColor)
          .borderRadius(this.currentTheme.bubbleCornerRadius)
          .border({
            width: this.currentTheme.bubbleBorderWidth,
            color: this.currentTheme.bubbleBorderColor
          })
        }
        .width('100%')
        .justifyContent(FlexAlign.Start)
      }
    }
    .width('100%')
    .margin({ bottom: 12 })
    .alignItems(message.role === ChatMessageRole.USER ? HorizontalAlign.End : HorizontalAlign.Start)
  }

  @Builder
  PersonaSelectorSheet() {
    Column() {
      Text('选择AI人格')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ top: 20, bottom: 20 })

      List({ space: 12 }) {
        ForEach(AIPersonaTypeUtil.getAllTypes(), (persona: AIPersonaType) => {
          ListItem() {
            Row() {
              Column() {
                Text(AIPersonaTypeUtil.getIcon(persona))
                  .fontSize(24)
              }
              .width(50)
              .height(50)
              .backgroundColor(AIPersonaTypeUtil.getColor(persona))
              .borderRadius(25)
              .justifyContent(FlexAlign.Center)
              .margin({ right: 12 })

              Column() {
                Text(AIPersonaTypeUtil.getDisplayName(persona))
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AppColors.TEXT_PRIMARY)

                Text(AIPersonaTypeUtil.getDescription(persona))
                  .fontSize(13)
                  .fontColor(AppColors.TEXT_SECONDARY)
                  .margin({ top: 2 })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              if (this.currentPersona === persona) {
                Text('✓')
                  .fontSize(20)
                  .fontColor(AppColors.PRIMARY)
              }
            }
            .width('100%')
            .padding(12)
            .backgroundColor(this.currentPersona === persona ? '#E1F0FF' : '#FFFFFF')
            .borderRadius(12)
            .border({
              width: this.currentPersona === persona ? 2 : 0,
              color: AppColors.PRIMARY
            })
            .onClick(() => {
              // 立即关闭弹窗
              this.showSheet = false;
              // 然后执行人格切换
              this.selectPersona(persona);
            })
          }
        })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
    }
    .width('100%')
  }

  @Builder
  UpgradePromptSheet() {
    Column() {
      Column() {
        Text('👑')
          .fontSize(50)
          .margin({ bottom: 16 })

        Text('升级到 Pro')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
          .margin({ bottom: 8 })

        Text('您本月的免费AI对话次数已用完\n升级Pro解锁无限AI对话')
          .fontSize(15)
          .fontColor(AppColors.TEXT_SECONDARY)
          .textAlign(TextAlign.Center)
          .lineHeight(22)
          .margin({ bottom: 24 })

        Button('立即升级')
          .width('80%')
          .height(44)
          .fontSize(16)
          .fontColor('#FFFFFF')
          .backgroundColor('#FFD700')
          .borderRadius(22)
          .onClick(() => {
            this.showSheet = false;
            router.pushUrl({ url: 'pages/profile/SubscriptionPage' });
          })

        Button('稍后再说')
          .width('80%')
          .height(44)
          .fontSize(16)
          .fontColor(AppColors.TEXT_SECONDARY)
          .backgroundColor(Color.Transparent)
          .margin({ top: 8 })
          .onClick(() => {
            this.showSheet = false;
          })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  ChatHistorySheet() {
    Column() {
      Text('历史对话')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ top: 20, bottom: 20 })

      if (this.chatHistory.length === 0) {
        Column() {
          Text('💬')
            .fontSize(48)
            .margin({ bottom: 16 })
          Text('暂无历史对话')
            .fontSize(15)
            .fontColor(AppColors.TEXT_SECONDARY)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List({ space: 12 }) {
          ForEach(this.chatHistory, (item: AIChatHistoryRecord) => {
            ListItem() {
              Row() {
                Column() {
                  Text(item.title)
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(AppColors.TEXT_PRIMARY)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })

                  Text(item.date)
                    .fontSize(12)
                    .fontColor(AppColors.TEXT_SECONDARY)
                    .margin({ top: 4 })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Text('→')
                  .fontSize(16)
                  .fontColor(AppColors.TEXT_TERTIARY)
              }
              .width('100%')
              .padding(12)
              .backgroundColor(AppColors.BUTTON_SECONDARY)
              .borderRadius(12)
              .onClick(() => {
                this.messages = item.messages;
                this.showHistorySheet = false;
              })
            }
          })
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 16, right: 16 })
      }

      Button('新建对话')
        .width('90%')
        .height(44)
        .fontSize(16)
        .fontColor('#FFFFFF')
        .backgroundColor(AppColors.PRIMARY)
        .borderRadius(22)
        .margin({ top: 16, bottom: 20 })
        .onClick(() => {
          this.showHistorySheet = false;
          this.saveAndStartNewChat();
        })
    }
    .width('100%')
    .height('100%')
  }

  async sendMessage(): Promise<void> {
    const text = this.inputText.trim();
    if (text.length === 0 || this.isLoading) return;

    // 必须登录且同意AI条款后才能使用
    if (!this.isLoggedIn || !this.hasAIConsent) {
      return;
    }

    // 检查AI使用限制
    if (!this.isPro && dataManager.hasReachedAILimit()) {
      console.info('Index AIChatPage: sendMessage limit reached');
      this.activeSheet = 'upgrade';
      this.showSheet = true;
      return;
    }

    // 标记用户已回复临时欢迎消息
    if (this.temporaryGreetingId) {
      this.userHasRepliedToGreeting = true;
      this.temporaryGreetingId = '';
    }

    const userMessage = new ChatMessage(ChatMessageRole.USER, text);
    this.messages = [...this.messages, userMessage];
    this.inputText = '';

    const loadingMessage = ChatMessage.loadingMessage();
    this.messages = [...this.messages, loadingMessage];
    this.isLoading = true;

    this.scrollToBottom();

    try {
      const history: ChatHistoryItem[] = this.messages
        .filter(m => m.status !== ChatMessageStatus.STREAMING)
        .slice(-10)
        .map((m: ChatMessage): ChatHistoryItem => {
          return {
            role: m.role,
            content: m.content
          };
        });

      let responseContent = '';
      await aiService.sendMessage(
        text,
        'general',
        history,
        (chunk: string) => {
          responseContent += chunk;
          const index = this.messages.findIndex(m => m.id === loadingMessage.id);
          if (index !== -1) {
            const updatedMsg = this.messages[index];
            updatedMsg.content = responseContent;
            updatedMsg.status = ChatMessageStatus.STREAMING;
            this.messages = [...this.messages.slice(0, index), updatedMsg, ...this.messages.slice(index + 1)];
          }
        }
      );

      const index = this.messages.findIndex(m => m.id === loadingMessage.id);
      if (index !== -1) {
        const updatedMsg = this.messages[index];
        updatedMsg.content = responseContent || '抱歉，我暂时无法回答这个问题。';
        updatedMsg.status = ChatMessageStatus.SENT;
        this.messages = [...this.messages.slice(0, index), updatedMsg, ...this.messages.slice(index + 1)];
      }

      // 增加AI使用次数
      await dataManager.incrementAIUsage();
      this.remainingCalls = dataManager.getRemainingAICalls();
    } catch (error) {
      console.error('Send message error:', JSON.stringify(error));
      const index = this.messages.findIndex(m => m.id === loadingMessage.id);
      if (index !== -1) {
        const updatedMsg = this.messages[index];
        updatedMsg.content = '抱歉，网络连接出现问题，请稍后重试。';
        updatedMsg.status = ChatMessageStatus.FAILED;
        this.messages = [...this.messages.slice(0, index), updatedMsg, ...this.messages.slice(index + 1)];
      }
    } finally {
      this.isLoading = false;
      this.scrollToBottom();
    }
  }

  selectPersona(persona: AIPersonaType): void {
    // 停止当前的欢迎消息动画
    if (this.welcomeTimerId !== -1) {
      clearTimeout(this.welcomeTimerId);
      this.welcomeTimerId = -1;
    }

    // 更新人格和主题
    this.currentPersona = persona;
    this.currentTheme = getThemeConfig(persona);
    dataManager.setSelectedPersona(persona);
    
    // 清空消息并显示新的欢迎消息
    this.messages = [];
    this.streamWelcomeMessage();
  }

  clearChat(): void {
    if (this.welcomeTimerId !== -1) {
      clearTimeout(this.welcomeTimerId);
      this.welcomeTimerId = -1;
    }
    this.messages = [];
    this.streamWelcomeMessage();
  }

  saveAndStartNewChat(): void {
    // 如果当前有对话内容（除了欢迎消息），保存到历史记录
    const meaningfulMessages = this.messages.filter(m => 
      m.id !== this.temporaryGreetingId && 
      (m.role === ChatMessageRole.USER || (m.role === ChatMessageRole.ASSISTANT && m.content.length > 0))
    );

    if (meaningfulMessages.length > 0) {
      // 生成对话标题（使用第一条用户消息）
      const firstUserMessage = meaningfulMessages.find(m => m.role === ChatMessageRole.USER);
      const title = firstUserMessage ? 
        (firstUserMessage.content.length > 20 ? firstUserMessage.content.substring(0, 20) + '...' : firstUserMessage.content) :
        '对话 ' + new Date().toLocaleString('zh-CN', { month: 'numeric', day: 'numeric', hour: '2-digit', minute: '2-digit' });

      // 检查是否已存在相同标题的对话（去重）
      const isDuplicate = this.chatHistory.some(item => item.title === title);
      
      if (!isDuplicate) {
        // 创建历史记录对象
        const historyRecord: AIChatHistoryRecord = {
          id: Date.now().toString(),
          title: title,
          date: new Date().toLocaleString('zh-CN', { month: 'numeric', day: 'numeric', hour: '2-digit', minute: '2-digit' }),
          messages: [...this.messages],
          persona: this.currentPersona
        };

        // 添加到历史记录列表开头
        this.chatHistory = [historyRecord, ...this.chatHistory];
        
        console.info('Index AIChatPage: Saved chat to history: ' + title);
      } else {
        console.info('Index AIChatPage: Duplicate chat not saved: ' + title);
      }
    }

    // 清空当前对话
    this.clearChat();
  }

  openPolicyUrl(url: string): void {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      context.openLink(url, {
        appLinkingOnly: false
      });
    } catch (error) {
      console.error('AIChatPage open policy url error:', JSON.stringify(error));
    }
  }

  scrollToBottom(): void {
    setTimeout(() => {
      this.scroller.scrollToIndex(this.messages.length - 1);
    }, 100);
  }
}

// 聊天气泡组件 - iOS风格
@Component
struct ChatBubble {
  @Prop message: Record<string, Object>;

  build() {
    Row() {
      if (this.message.role === 'user') {
        Blank()
      }

      Column() {
        Text(this.message.content as string)
          .fontSize(17)
          .fontColor(this.message.role === 'user' ? '#FFFFFF' : '#000000')
          .lineHeight(22)
      }
      .constraintSize({ maxWidth: '75%' })
      .padding({ left: 12, right: 12, top: 8, bottom: 8 })
      .backgroundColor(this.message.role === 'user' ? AppColors.PRIMARY : '#FFFFFF')
      .borderRadius(18)
      .shadow({
        radius: 1,
        color: 'rgba(0, 0, 0, 0.1)',
        offsetX: 0,
        offsetY: 1
      })

      if (this.message.role !== 'user') {
        Blank()
      }
    }
    .width('100%')
    .margin({ bottom: 8 })
  }
}

// Analytics 页面 - iOS风格
@Component
struct AnalyticsPage {
  @Prop @Watch('onRefreshChange') refreshTrigger: number = 0;
  @State stats: Record<string, Object> = {};
  @State trendTab: number = 0; // 0: 申请, 1: 面试
  @State showScoreInfo: boolean = false; // 显示评分规则说明

  aboutToAppear(): void {
    this.loadStats();
  }

  onRefreshChange(): void {
    this.loadStats();
  }

  loadStats(): void {
    const statsData = dataManager.getJobStats();
    this.stats.total = statsData.total;
    this.stats.interviewCount = statsData.interviewCount;
    this.stats.offerCount = statsData.offerCount;
    this.stats.interviewRate = statsData.interviewRate;
    this.stats.offerRate = statsData.offerRate;
  }

  // 计算活跃度分数 (0-100) - 与iOS保持一致
  getActivityScore(): number {
    let score = 0;
    const jobs = dataManager.getJobs();
    const allInterviews = dataManager.getAllInterviews();
    
    // 新增投递 +10分/个 (最多计算5个)
    const appliedJobs = jobs.filter(job => job.status !== JobStatus.WISHLIST).length;
    score += Math.min(appliedJobs, 5) * 10;
    
    // 收到回复 +10分/个 (最多计算3个)
    const repliedJobs = jobs.filter(job => job.interviews && job.interviews.length > 0).length;
    score += Math.min(repliedJobs, 3) * 10;
    
    // 完成面试 +20分/次 (最多计算3次)
    const completedInterviews = allInterviews.filter(i => i.status === 'completed').length;
    score += Math.min(completedInterviews, 3) * 20;
    
    // 成功录用 +30分/个
    const offers = jobs.filter(job => job.status === JobStatus.OFFER).length;
    score += offers * 30;
    
    // 有多个职位记录 +5分
    if (jobs.length >= 3) {
      score += 5;
    }
    
    // 无操作一周 -10分
    const sevenDaysAgo = new Date();
    sevenDaysAgo.setDate(sevenDaysAgo.getDate() - 7);
    const hasRecentJob = jobs.some(job => job.createdAt >= sevenDaysAgo);
    const hasRecentInterview = allInterviews.some(i => i.date >= sevenDaysAgo);
    if (!hasRecentJob && !hasRecentInterview && jobs.length > 0) {
      score -= 10;
    }
    
    return Math.max(0, Math.min(score, 100));
  }

  // 获取分数颜色
  getScoreColor(): string {
    const score = this.getActivityScore();
    if (score >= 70) return '#34C759';
    if (score >= 40) return '#FF9500';
    return '#FF3B30';
  }

  // 获取分数描述
  getScoreDescription(): string {
    const score = this.getActivityScore();
    if (score >= 90) return '表现优秀！求职势头很好！';
    if (score >= 70) return '继续保持，你已经很努力了！';
    if (score >= 40) return '可以稍微加大投递量试试～';
    return '建议尝试新策略，提高活跃度！';
  }

  build() {
    Column() {
      // 顶部标题 - iOS风格
      Row() {
        Text('求职分析')
          .fontSize(34)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 8 })

      Scroll() {
        Column() {
          // 求职活跃度卡片 - iOS风格
          Row({ space: 16 }) {
            // 左侧环形图
            Stack() {
              // 背景圆环
              Circle()
                .width(70)
                .height(70)
                .fill(Color.Transparent)
                .stroke('#E5E5EA')
                .strokeWidth(8)

              // 进度圆环
              Progress({ value: this.getActivityScore(), total: 100, type: ProgressType.Ring })
                .width(70)
                .height(70)
                .color(this.getScoreColor())
                .backgroundColor(AppColors.BACKGROUND_TERTIARY)
                .style({ strokeWidth: 8 })

              // 中心数字
              Column() {
                Text(this.getActivityScore().toString())
                  .fontSize(24)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.getScoreColor())
                Text('分')
                  .fontSize(12)
                  .fontColor(AppColors.TEXT_SECONDARY)
              }
            }

            // 右侧文字
            Column() {
              Row({ space: 6 }) {
                Text('🔥')
                  .fontSize(16)
                Text('求职活跃度')
                  .fontSize(17)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AppColors.TEXT_PRIMARY)

                // 评分规则按钮 - 使用文本图标
                Row() {
                  Text('i')
                    .fontSize(12)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(AppColors.PRIMARY)
                }
                .width(20)
                .height(20)
                .backgroundColor('#E1F0FF')
                .borderRadius(10)
                .justifyContent(FlexAlign.Center)
                .onClick(() => {
                  this.showScoreInfo = true;
                })
              }

              Text(this.getScoreDescription())
                .fontSize(14)
                .fontColor(AppColors.TEXT_SECONDARY)
                .margin({ top: 4 })
                .maxLines(2)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
          .padding(16)
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ bottom: 12 })
          .bindSheet($$this.showScoreInfo, this.ScoreInfoSheet(), {
            height: '80%',
            showClose: false,
            dragBar: true
          })

          // 过去7天统计
          Column() {
            Row({ space: 4 }) {
              Text('📅')
                .fontSize(14)
              Text('过去7天')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.TEXT_PRIMARY)
            }
            .margin({ bottom: 16 })

            Row() {
              this.StatItem('📤', (this.stats.total as number ?? 0).toString(), '投递')
              this.StatItem('👥', (this.stats.interviewCount as number ?? 0).toString(), '收到面试')
              this.StatItem('✅', (this.stats.offerCount as number ?? 0).toString(), '完成面试')
            }
            .width('100%')
            .justifyContent(FlexAlign.SpaceAround)
          }
          .width('100%')
          .padding(16)
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ bottom: 12 })
          .alignItems(HorizontalAlign.Start)

          // 面试统计入口
          Row() {
            Column() {
              Text('📊')
                .fontSize(24)
            }
            .width(44)
            .height(44)
            .backgroundColor('#E1F0FF')
            .borderRadius(12)
            .justifyContent(FlexAlign.Center)

            Column() {
              Text('面试统计')
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.TEXT_PRIMARY)

              Text('查看你在不同公司、岗位和轮次的面试表现')
                .fontSize(14)
                .fontColor(AppColors.TEXT_SECONDARY)
                .margin({ top: 4 })
            }
            .alignItems(HorizontalAlign.Start)
            .margin({ left: 12 })
            .layoutWeight(1)

            Image($r('sys.symbol.chevron_right'))
              .width(14)
              .height(14)
              .fillColor('#C7C7CC')
          }
          .width('100%')
          .padding(16)
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ bottom: 12 })
          .onClick(() => {
            router.pushUrl({ url: 'pages/analytics/InterviewStatsPage' });
          })

          // 求职漏斗 - iOS风格
          Column() {
            Row({ space: 8 }) {
              Text('⏳')
                .fontSize(18)
              Text('求职漏斗')
                .fontSize(18)
                .fontWeight(FontWeight.Bold)
                .fontColor(AppColors.TEXT_PRIMARY)
            }
            .width('100%')
            .margin({ bottom: 16 })

            // 漏斗步骤 - 复用iOS逻辑
            this.FunnelItem('意愿清单', this.getFunnelWishlistTotal(), AppColors.PRIMARY, this.calculateFunnelWidth(this.getFunnelWishlistTotal()))
            this.FunnelArrow(this.calculateFunnelRate(this.getFunnelWishlistTotal(), this.getFunnelAppliedTotal()))
            this.FunnelItem('已投递', this.getFunnelAppliedTotal(), '#FF9500', this.calculateFunnelWidth(this.getFunnelAppliedTotal()))
            this.FunnelArrow(this.calculateFunnelRate(this.getFunnelAppliedTotal(), this.getFunnelFeedbackTotal()))
            this.FunnelItem('有反馈', this.getFunnelFeedbackTotal(), '#5856D6', this.calculateFunnelWidth(this.getFunnelFeedbackTotal()))
            this.FunnelArrow(this.calculateFunnelRate(this.getFunnelFeedbackTotal(), this.getFunnelGotInterviewTotal()))
            this.FunnelItem('收到面试', this.getFunnelGotInterviewTotal(), '#AF52DE', this.calculateFunnelWidth(this.getFunnelGotInterviewTotal()))
            this.FunnelArrow(this.calculateFunnelRate(this.getFunnelGotInterviewTotal(), this.getCompletedInterviewJobs()))
            this.FunnelItem('完成面试', this.getCompletedInterviewJobs(), '#FF2D55', this.calculateFunnelWidth(this.getCompletedInterviewJobs()))
            this.FunnelArrow(this.calculateFunnelRate(this.getCompletedInterviewJobs(), this.getStatusCount('offer')))
            this.FunnelItem('已录用', this.getStatusCount('offer'), '#34C759', this.calculateFunnelWidth(this.getStatusCount('offer')))
          }
          .width('100%')
          .padding(16)
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ bottom: 12 })
          .alignItems(HorizontalAlign.Center)

          // 趋势图 - iOS风格
          Column() {
            Row() {
              Row({ space: 4 }) {
                Text('📈')
                  .fontSize(14)
                Text('趋势图')
                  .fontSize(17)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AppColors.TEXT_PRIMARY)
              }

              Blank()

              Row() {
                Text('申请')
                  .fontSize(13)
                  .fontColor(this.trendTab === 0 ? '#FFFFFF' : AppColors.TEXT_SECONDARY)
                  .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                  .backgroundColor(this.trendTab === 0 ? '#34C759' : '#F0F0F0')
                  .borderRadius(14)
                  .onClick(() => { this.trendTab = 0; })

                Text('面试')
                  .fontSize(13)
                  .fontColor(this.trendTab === 1 ? '#FFFFFF' : AppColors.TEXT_SECONDARY)
                  .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                  .backgroundColor(this.trendTab === 1 ? AppColors.PRIMARY : '#F0F0F0')
                  .borderRadius(14)
                  .onClick(() => { this.trendTab = 1; })
              }
            }
            .width('100%')
            .margin({ bottom: 20 })

            // 趋势线（简化版）
            Row({ space: 4 }) {
              ForEach(['周六', '周日', '周一', '周二', '周三', '周四', '周五'], (day: string) => {
                Column() {
                  Circle()
                    .width(8)
                    .height(8)
                    .fill(this.trendTab === 0 ? '#FF9500' : AppColors.PRIMARY)
                  Text(day)
                    .fontSize(11)
                    .fontColor(AppColors.TEXT_SECONDARY)
                    .margin({ top: 8 })
                }
              })
            }
            .width('100%')
            .height(80)
            .justifyContent(FlexAlign.SpaceAround)
            .alignItems(VerticalAlign.Bottom)

            // 本周总计和日均
            Row() {
              Column() {
                Text('本周总计')
                  .fontSize(13)
                  .fontColor(AppColors.TEXT_SECONDARY)
                Text(this.trendTab === 0 ? (this.stats.total as number ?? 0).toString() : (this.stats.interviewCount as number ?? 0).toString())
                  .fontSize(24)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.trendTab === 0 ? '#FF9500' : AppColors.PRIMARY)
                  .margin({ top: 4 })
              }
              .alignItems(HorizontalAlign.Start)

              Column() {
                Text('日均')
                  .fontSize(13)
                  .fontColor(AppColors.TEXT_SECONDARY)
                Text(((this.trendTab === 0 ? (this.stats.total as number ?? 0) : (this.stats.interviewCount as number ?? 0)) / 7).toFixed(1))
                  .fontSize(24)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(AppColors.TEXT_PRIMARY)
                  .margin({ top: 4 })
              }
              .alignItems(HorizontalAlign.Start)
              .margin({ left: 40 })
            }
            .width('100%')
            .margin({ top: 16 })
          }
          .width('100%')
          .padding(16)
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ bottom: 12 })
          .alignItems(HorizontalAlign.Start)

          // 求职洞察 - iOS风格
          Column() {
            Row({ space: 4 }) {
              Text('💡')
                .fontSize(14)
              Text('求职洞察')
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.TEXT_PRIMARY)
            }
            .margin({ bottom: 16 })

            Row() {
              Column() {
                Text('⬇️')
                  .fontSize(20)
              }
              .width(40)
              .height(40)
              .backgroundColor('#FFF3E0')
              .borderRadius(20)
              .justifyContent(FlexAlign.Center)

              Column() {
                Text('本周投递量偏低')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AppColors.TEXT_PRIMARY)
                Text('建议至少新增 3-5 个投递')
                  .fontSize(14)
                  .fontColor(AppColors.TEXT_SECONDARY)
                  .margin({ top: 4 })
              }
              .alignItems(HorizontalAlign.Start)
              .margin({ left: 12 })
            }
            .width('100%')
          }
          .width('100%')
          .padding(16)
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ bottom: 12 })
          .alignItems(HorizontalAlign.Start)

          // 下一步行动 - iOS风格
          Column() {
            Row({ space: 4 }) {
              Text('➡️')
                .fontSize(14)
              Text('下一步行动')
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.TEXT_PRIMARY)
            }
            .margin({ bottom: 16 })

            // 新增投递
            Row() {
              Column() {
                Text('➕')
                  .fontSize(16)
              }
              .width(36)
              .height(36)
              .backgroundColor('#E8F5E9')
              .borderRadius(18)
              .justifyContent(FlexAlign.Center)

              Text('新增投递')
                .fontSize(15)
                .fontColor(AppColors.TEXT_PRIMARY)
                .margin({ left: 12 })
                .layoutWeight(1)

              Image($r('sys.symbol.chevron_right'))
                .width(14)
                .height(14)
                .fillColor('#C7C7CC')
            }
            .width('100%')
            .padding({ top: 8, bottom: 8 })
            .onClick(() => {
              router.pushUrl({ url: 'pages/dashboard/AddJobPage' });
            })

            // 查看意愿清单
            Row() {
              Column() {
                Text('⭐')
                  .fontSize(16)
              }
              .width(36)
              .height(36)
              .backgroundColor('#FFF8E1')
              .borderRadius(18)
              .justifyContent(FlexAlign.Center)

              Text('查看意愿清单')
                .fontSize(15)
                .fontColor(AppColors.TEXT_PRIMARY)
                .margin({ left: 12 })
                .layoutWeight(1)

              Image($r('sys.symbol.chevron_right'))
                .width(14)
                .height(14)
                .fillColor('#C7C7CC')
            }
            .width('100%')
            .padding({ top: 8, bottom: 8 })
          }
          .width('100%')
          .padding(16)
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ bottom: 12 })
          .alignItems(HorizontalAlign.Start)
        }
        .padding({ left: 16, right: 16, bottom: 100 })
      }
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(AppColors.BACKGROUND_SECONDARY)
  }

  getStatusCount(status: string): number {
    const jobs = dataManager.getJobs();
    return jobs.filter((job: Object) => {
      const j = job as Record<string, string>;
      return j.status === status;
    }).length;
  }

  // iOS漏斗逻辑：意愿清单总数 = 所有职位（曾经加入愿望清单的总数）
  getFunnelWishlistTotal(): number {
    const jobs = dataManager.getJobs();
    return jobs.filter((job: Object) => {
      const j = job as Record<string, Object>;
      return !(j.isArchived as boolean);
    }).length;
  }

  // iOS漏斗逻辑：已投递总数 = 所有非wishlist状态的职位
  getFunnelAppliedTotal(): number {
    const jobs = dataManager.getJobs();
    return jobs.filter((job: Object) => {
      const j = job as Record<string, Object>;
      const status = j.status as string;
      return !(j.isArchived as boolean) && status !== 'wishlist';
    }).length;
  }

  // iOS漏斗逻辑：有反馈总数 = 面试中 + 录用 + 已拒绝
  getFunnelFeedbackTotal(): number {
    const jobs = dataManager.getJobs();
    return jobs.filter((job: Object) => {
      const j = job as Record<string, Object>;
      const status = j.status as string;
      return !(j.isArchived as boolean) &&
        (status === 'interviewing' || status === 'offer' || status === 'rejected');
    }).length;
  }

  // iOS漏斗逻辑：收到面试 = 面试中 + 录用 + 有面试记录的rejected
  getFunnelGotInterviewTotal(): number {
    const jobs = dataManager.getJobs();
    return jobs.filter((job: Object) => {
      const j = job as Record<string, Object>;
      const status = j.status as string;
      const interviews = j.interviews as Object[] ?? [];
      return !(j.isArchived as boolean) &&
        (status === 'interviewing' || status === 'offer' ||
          (status === 'rejected' && interviews.length > 0));
    }).length;
  }

  // 计算漏斗宽度比例 - 30%~100%范围
  calculateFunnelWidth(count: number): number {
    const maxCount = this.getFunnelWishlistTotal();
    if (count === 0 || maxCount === 0) return 30;
    const ratio = count / maxCount;
    return Math.round(30 + ratio * 70);
  }

  // 计算转化率
  calculateFunnelRate(fromCount: number, toCount: number): string {
    if (fromCount === 0) return '0%';
    const rate = Math.round((toCount / fromCount) * 100);
    return `${rate}%`;
  }

  getCompletedInterviewJobs(): number {
    const jobs = dataManager.getJobs();
    return jobs.filter((job: Object) => {
      const j = job as Record<string, Object>;
      const interviews = j.interviews as Object[] ?? [];
      return !(j.isArchived as boolean) && interviews.some((i: Object) => {
        const interview = i as Record<string, string>;
        return interview.status === 'completed';
      });
    }).length;
  }

  @Builder
  StatItem(icon: string, value: string, label: string) {
    Column() {
      Row({ space: 4 }) {
        Text(icon)
          .fontSize(14)
        Text(value)
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
      }
      Text(label)
        .fontSize(13)
        .fontColor(AppColors.TEXT_SECONDARY)
        .margin({ top: 4 })
    }
  }

  @Builder
  FunnelItem(label: string, count: number, color: string, widthPercent: number) {
    Row() {
      Text(label)
        .fontSize(14)
        .fontColor('#FFFFFF')
        .fontWeight(FontWeight.Medium)

      Blank()

      Text(count.toString())
        .fontSize(14)
        .fontColor('#FFFFFF')
        .fontWeight(FontWeight.Bold)
    }
    .width(`${widthPercent}%`)
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .backgroundColor(color)
    .borderRadius(8)
  }

  @Builder
  FunnelArrow(percent: string) {
    Column() {
      Text('↓')
        .fontSize(14)
        .fontColor('#FF9500')
      Text(percent)
        .fontSize(12)
        .fontColor('#FF9500')
    }
  }

  // 评分规则说明 Sheet - 与iOS保持一致
  @Builder
  ScoreInfoSheet() {
    Column() {
      // 标题栏
      Row() {
        Text('评分规则')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)

        Button('关闭')
          .fontSize(16)
          .fontColor(AppColors.PRIMARY)
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            this.showScoreInfo = false;
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 16, bottom: 16 })

      Scroll() {
        Column() {
          // 标题说明
          Text('求职活跃度评分基于您过去 30 天的求职行为计算，满分 100 分。')
            .fontSize(15)
            .fontColor(AppColors.TEXT_SECONDARY)
            .lineHeight(22)
            .margin({ bottom: 20 })

          // 加分项
          Column() {
            Row({ space: 8 }) {
              Text('➕')
                .fontSize(16)
                .fontColor('#34C759')
              Text('加分项')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.TEXT_PRIMARY)
            }
            .width('100%')
            .margin({ bottom: 12 })

            this.ScoreRuleRow('新增投递', '+10')
            this.ScoreRuleRow('收到回复', '+10')
            this.ScoreRuleRow('完成一次面试', '+20')
            this.ScoreRuleRow('成功录用', '+30')
            this.ScoreRuleRow('连续投递（3天以上）', '+5')
          }
          .width('100%')
          .padding(16)
          .backgroundColor('rgba(52, 199, 89, 0.1)')
          .borderRadius(12)
          .margin({ bottom: 16 })

          // 减分项
          Column() {
            Row({ space: 8 }) {
              Text('➖')
                .fontSize(16)
                .fontColor('#FF3B30')
              Text('减分项')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.TEXT_PRIMARY)
            }
            .width('100%')
            .margin({ bottom: 12 })

            this.ScoreRuleRow('一周无操作', '-10')
          }
          .width('100%')
          .padding(16)
          .backgroundColor('rgba(255, 59, 48, 0.1)')
          .borderRadius(12)
          .margin({ bottom: 16 })

          // 评分等级
          Column() {
            Row({ space: 8 }) {
              Text('📊')
                .fontSize(16)
              Text('评分等级')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.TEXT_PRIMARY)
            }
            .width('100%')
            .margin({ bottom: 12 })

            this.ScoreLevelRow('90+', '表现优秀！求职势头很好！', '#34C759')
            this.ScoreLevelRow('70-89', '继续保持，你已经很努力了！', '#34C759')
            this.ScoreLevelRow('40-69', '可以稍微加大投递量试试～', '#FF9500')
            this.ScoreLevelRow('<40', '建议尝试新策略，提高活跃度！', '#FF3B30')
          }
          .width('100%')
          .padding(16)
          .backgroundColor('rgba(0, 122, 255, 0.1)')
          .borderRadius(12)
        }
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 40 })
      }
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(AppColors.BACKGROUND_SECONDARY)
  }

  @Builder
  ScoreRuleRow(action: string, points: string) {
    Row() {
      Text(action)
        .fontSize(14)
        .fontColor(AppColors.TEXT_PRIMARY)
        .layoutWeight(1)

      Text(points)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(points.startsWith('+') ? '#34C759' : '#FF3B30')
    }
    .width('100%')
    .padding({ top: 8, bottom: 8 })
  }

  @Builder
  ScoreLevelRow(range: string, desc: string, color: string) {
    Row() {
      Text(range)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(color)
        .width(60)

      Text(desc)
        .fontSize(14)
        .fontColor(AppColors.TEXT_PRIMARY)
        .layoutWeight(1)
    }
    .width('100%')
    .padding({ top: 8, bottom: 8 })
  }
}

// 编辑姓名弹窗
@CustomDialog
struct NameEditorDialog {
  controller: CustomDialogController;
  @Link editingName: string;
  onSave: (name: string) => void = () => {};

  build() {
    Column() {
      Text('编辑姓名')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ bottom: 20 })

      TextInput({ placeholder: '请输入姓名', text: this.editingName })
        .width('100%')
        .height(44)
        .fontSize(16)
        .backgroundColor(AppColors.BACKGROUND_TERTIARY)
        .borderRadius(8)
        .padding({ left: 12, right: 12 })
        .onChange((value: string) => {
          this.editingName = value;
        })

      Row({ space: 12 }) {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .fontSize(16)
          .fontColor(AppColors.TEXT_SECONDARY)
          .backgroundColor(AppColors.BACKGROUND_TERTIARY)
          .borderRadius(22)
          .onClick(() => {
            this.controller.close();
          })

        Button('保存')
          .layoutWeight(1)
          .height(44)
          .fontSize(16)
          .fontColor('#FFFFFF')
          .backgroundColor(AppColors.PRIMARY)
          .borderRadius(22)
          .onClick(() => {
            this.onSave(this.editingName);
            this.controller.close();
          })
      }
      .width('100%')
      .margin({ top: 24 })
    }
    .width(300)
    .padding(24)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(16)
  }
}

// Profile 页面 - iOS风格
@Component
struct ProfilePage {
  @Prop @Watch('onRefreshChange') refreshTrigger: number = 0;
  @StorageLink('profileRefreshTrigger') @Watch('onStorageRefresh') profileRefreshTrigger: number = 0;
  @State userName: string = '';
  @State isPro: boolean = false;
  @State archiveTotal: number = 0;
  @State archiveOffer: number = 0;
  @State archiveRejected: number = 0;
  @State isLoggedIn: boolean = false;
  @State nickname: string = '';
  @State expectedPosition: string = '';  // 期望职位
  @State workCities: string[] = [];  // 工作城市
  @State salaryText: string = '';  // 薪资文本
  @State industries: string[] = [];  // 期望行业
  @State jobTypeText: string = '';  // 求职类型
  // 编辑弹窗相关状态
  @State editingName: string = '';
  
  private nameEditorController: CustomDialogController = new CustomDialogController({
    builder: NameEditorDialog({
      editingName: $editingName,
      onSave: (name: string) => {
        this.saveUserName(name);
      }
    }),
    alignment: DialogAlignment.Center,
    customStyle: true
  });

  async aboutToAppear(): Promise<void> {
    await this.loadAuthState();
    this.loadData();
  }

  async onRefreshChange(): Promise<void> {
    await this.loadAuthState();
    this.loadData();
  }

  onStorageRefresh(): void {
    // 当 AppStorage 中 profileRefreshTrigger 变化时，重新加载统计数据
    this.loadStats();
  }

  async loadAuthState(): Promise<void> {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      const authPrefs = await preferences.getPreferences(context, 'auth_settings');
      this.isLoggedIn = await authPrefs.get('isLoggedIn', false) as boolean;
      // 只有登录状态才读取nickname
      if (this.isLoggedIn) {
        this.nickname = await authPrefs.get('nickname', '') as string;
      } else {
        this.nickname = '';
      }
    } catch (error) {
      console.error('Load auth state error:', JSON.stringify(error));
    }
  }

  loadData(): void {
    // 未登录时不显示缓存数据
    if (this.isLoggedIn) {
      this.userName = dataManager.userName || '求职者';
      this.isPro = dataManager.isPro;
      this.loadJobIntention();
    } else {
      this.userName = '求职者';
      this.isPro = false;
      this.expectedPosition = '';
      this.workCities = [];
      this.industries = [];
      this.jobTypeText = '';
      this.salaryText = '';
    }
    this.loadStats();
  }

  loadJobIntention(): void {
    const intention = dataManager.jobIntention;
    if (intention) {
      this.expectedPosition = intention.position || '';
      this.workCities = intention.workCities || [];
      this.industries = intention.industries || [];
      this.jobTypeText = intention.getJobTypeText();
      this.salaryText = intention.getSalaryText();
    } else {
      this.expectedPosition = '';
      this.workCities = [];
      this.industries = [];
      this.jobTypeText = '';
      this.salaryText = '';
    }
  }

  hasJobIntention(): boolean {
    return this.expectedPosition.length > 0 || this.workCities.length > 0;
  }

  loadStats(): void {
    // 只统计已归档的职位（与 JobArchivePage 保持一致）
    const allJobs = dataManager.getAllJobs();
    const archivedJobs = allJobs.filter((j: Object) => (j as Record<string, boolean>).isArchived === true);
    // 分别更新每个状态变量以确保UI刷新
    this.archiveTotal = archivedJobs.length;
    this.archiveOffer = archivedJobs.filter((j: Object) => (j as Record<string, string>).status === 'offer').length;
    this.archiveRejected = archivedJobs.filter((j: Object) => (j as Record<string, string>).status === 'rejected').length;
  }

  build() {
    Column() {
      // 顶部标题 - iOS风格
      Row() {
        Text('我的')
          .fontSize(34)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 8 })

      Scroll() {
        Column() {
          // TODO: 单机版暂时注释掉登录状态检查，后续版本恢复
          // 用户信息卡片 - iOS风格（单机版：不区分登录状态，直接显示可编辑的用户信息）
          // if (this.isLoggedIn) {
          //   // 已登录状态
          //   ...原有代码...
          // } else {
          //   // 未登录状态 - 提示登录
          //   ...原有代码...
          // }
          
          // 单机版：求职名片卡 - 整合用户信息和求职意向
          Column() {
            // 顶部：用户信息行
            Row({ space: 12 }) {
              // 用户头像
              Column() {
                Text((this.nickname || this.userName || '求').slice(0, 1))
                  .fontSize(28)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AppColors.PRIMARY)
              }
              .width(56)
              .height(56)
              .justifyContent(FlexAlign.Center)
              .backgroundColor('#E1F0FF')
              .borderRadius(28)

              // 用户名和版本标签
              Column() {
                Row({ space: 8 }) {
                  Text(this.nickname || this.userName || '求职者')
                    .fontSize(18)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(AppColors.TEXT_PRIMARY)

                  if (this.isPro) {
                    Row({ space: 4 }) {
                      Text('👑')
                        .fontSize(10)
                      Text('Pro')
                        .fontSize(12)
                        .fontWeight(FontWeight.Medium)
                        .fontColor('#FFD700')
                    }
                    .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                    .backgroundColor('rgba(255, 215, 0, 0.15)')
                    .borderRadius(10)
                  } else {
                    Row({ space: 4 }) {
                      Text('✨')
                        .fontSize(10)
                      Text('升级Pro')
                        .fontSize(12)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(AppColors.TEXT_SECONDARY)
                    }
                    .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                    .backgroundColor(AppColors.BACKGROUND_TERTIARY)
                    .borderRadius(10)
                    .onClick(() => {
                      router.pushUrl({ url: 'pages/profile/SubscriptionPage' });
                    })
                  }
                }
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              // 编辑按钮
              Text(this.isLoggedIn ? '编辑' : '登录')
                .fontSize(14)
                .fontColor(this.isLoggedIn ? AppColors.TEXT_SECONDARY : '#FFFFFF')
                .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                .backgroundColor(this.isLoggedIn ? AppColors.BACKGROUND_SECONDARY : '#007AFF')
                .borderRadius(14)
                .onClick(() => {
                  router.pushUrl({ url: 'pages/profile/AccountSettingsPage' });
                })
            }
            .width('100%')

            // 求职意向区域
            if (this.hasJobIntention()) {
              // 已设置求职意向 - 显示名片
              Column() {
                // 期望职位 - 大字醒目
                Row() {
                  Text('🎯')
                    .fontSize(20)
                    .margin({ right: 8 })
                  Text(this.expectedPosition || '未设置职位')
                    .fontSize(20)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(AppColors.TEXT_PRIMARY)
                    .layoutWeight(1)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .width('100%')
                .margin({ top: 16 })

                // 标签行 - 使用 Flex 自动换行，显示所有标签
                Flex({ wrap: FlexWrap.Wrap }) {
                  // 城市标签 - 显示所有城市
                  ForEach(this.workCities, (city: string) => {
                    Text(city)
                      .fontSize(12)
                      .fontColor('#5856D6')
                      .backgroundColor('rgba(88, 86, 214, 0.1)')
                      .borderRadius(12)
                      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                      .margin({ right: 8, top: 10 })
                  })

                  // 薪资标签
                  if (this.salaryText) {
                    Text(this.salaryText)
                      .fontSize(12)
                      .fontColor('#34C759')
                      .backgroundColor('rgba(52, 199, 89, 0.1)')
                      .borderRadius(12)
                      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                      .margin({ right: 8, top: 10 })
                  }

                  // 求职类型标签
                  if (this.jobTypeText) {
                    Text(this.jobTypeText)
                      .fontSize(12)
                      .fontColor(AppColors.PRIMARY)
                      .backgroundColor('rgba(0, 122, 255, 0.1)')
                      .borderRadius(12)
                      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                      .margin({ right: 8, top: 10 })
                  }

                  // 行业标签 - 显示所有行业
                  ForEach(this.industries, (industry: string) => {
                    Text(industry)
                      .fontSize(12)
                      .fontColor('#FF9500')
                      .backgroundColor('rgba(255, 149, 0, 0.1)')
                      .borderRadius(12)
                      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                      .margin({ right: 8, top: 10 })
                  })
                }
                .width('100%')
              }
              .width('100%')
              .onClick(() => {
                router.pushUrl({ url: 'pages/profile/JobIntentionPage' });
              })
            } else {
              // 未设置求职意向 - 显示引导
              Column() {
                Row() {
                  Text('🎯')
                    .fontSize(24)
                    .margin({ right: 12 })

                  Column() {
                    Text('设置你的求职意向')
                      .fontSize(16)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(AppColors.TEXT_PRIMARY)

                    Text('告诉我们你想找什么工作，AI 将为你提供更精准的建议')
                      .fontSize(13)
                      .fontColor(AppColors.TEXT_TERTIARY)
                      .margin({ top: 4 })
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)

                  Image($r('sys.symbol.chevron_right'))
                    .width(16)
                    .height(16)
                    .fillColor(AppColors.TEXT_TERTIARY)
                }
                .width('100%')
              }
              .width('100%')
              .padding({ top: 16 })
              .onClick(() => {
                router.pushUrl({ url: 'pages/profile/JobIntentionPage' });
              })
            }
          }
          .width('100%')
          .padding(16)
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)

          // 求职工具区域 - iOS风格
          Column() {
            Text('求职工具')
              .fontSize(13)
              .fontColor(AppColors.TEXT_SECONDARY)
              .fontWeight(FontWeight.Medium)
              .padding({ left: 16, bottom: 8 })
              .width('100%')

            Column() {
              this.SettingsRowWithSubtitle('职业档案', '📋', '#5856D6', 'pages/profile/CareerProfilePage', '完善你的职业背景')
              Divider().color('#E5E5EA').margin({ left: 56 })
              this.SettingsRowWithSubtitle('MBTI 性格测评', '🧩', '#FF8C42', 'pages/mbti/MBTITestEntryPage', '发现适合你的职业方向')
              Divider().color('#E5E5EA').margin({ left: 56 })
              this.SettingsRowWithSubtitle('简历管理', '📄', AppColors.PRIMARY, 'pages/profile/ResumeManagementPage', '管理你的简历')
              Divider().color('#E5E5EA').margin({ left: 56 })
              this.SettingsRowWithSubtitle('求职归档', '📦', '#AF52DE', 'pages/profile/JobArchivePage', '查看历史求职记录')
            }
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
          }
          .width('100%')
          .margin({ top: 12 })
          .alignItems(HorizontalAlign.Start)

          // 订阅管理 - iOS风格（与iOS版本一致）
          Column() {
            Text('订阅管理')
              .fontSize(13)
              .fontColor(AppColors.TEXT_SECONDARY)
              .fontWeight(FontWeight.Medium)
              .padding({ left: 16, bottom: 8 })
              .width('100%')

            Column() {
              this.SettingsRow('升级订阅', '👑', '#FFD700', 'pages/profile/SubscriptionPage')
            }
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
          }
          .width('100%')
          .margin({ top: 24 })
          .alignItems(HorizontalAlign.Start)


          // 设置区域 - iOS风格（与iOS版本一致）
          Column() {
            Text('设置')
              .fontSize(13)
              .fontColor(AppColors.TEXT_SECONDARY)
              .fontWeight(FontWeight.Medium)
              .padding({ left: 16, bottom: 8 })
              .width('100%')

            Column() {
              this.SettingsRow('账号设置', '👤', AppColors.PRIMARY, 'pages/profile/AccountSettingsPage')
              Divider().color('#E5E5EA').margin({ left: 56 })
              this.SettingsRow('数据导入/导出', '🔄', '#FF6B35', 'pages/profile/DataExportPage')
              Divider().color('#E5E5EA').margin({ left: 56 })
              //this.SettingsRow('语言设置', '🌐', '#5AC8FA', 'pages/profile/LanguageSettingsPage')
              //Divider().color('#E5E5EA').margin({ left: 56 })
              //this.SettingsRow('外观设置', '🎨', '#9B59B6', 'pages/profile/AppearanceSettingsPage')
              //Divider().color('#E5E5EA').margin({ left: 56 })
              this.SettingsRow('通知设置', '🔔', '#FF9500', 'pages/profile/NotificationSettingsPage')
              
            }
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
          }
          .width('100%')
          .margin({ top: 24 })
          .alignItems(HorizontalAlign.Start)

         
          // 关于 - iOS风格
          Column() {
            Text('关于')
              .fontSize(13)
              .fontColor(AppColors.TEXT_SECONDARY)
              .fontWeight(FontWeight.Medium)
              .padding({ left: 16, bottom: 8 })
              .width('100%')

            Column() {
              this.SettingsRow('关于我们', 'ℹ️', AppColors.TEXT_SECONDARY, 'pages/profile/AboutPage')
            }
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
          }
          .width('100%')
          .margin({ top: 24 })
          .alignItems(HorizontalAlign.Start)
        }
        .padding({ left: 16, right: 16, bottom: 100 })
      }
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(AppColors.BACKGROUND_SECONDARY)
  }

  async saveUserName(name: string): Promise<void> {
    if (name.trim().length > 0) {
      await dataManager.setUserName(name.trim());
      this.userName = name.trim();
      this.nickname = name.trim();
    }
  }

  @Builder
  StatItem(count: number, label: string) {
    Column() {
      Text(count.toString())
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppColors.TEXT_PRIMARY)

      Text(label)
        .fontSize(14)
        .fontColor(AppColors.TEXT_SECONDARY)
        .margin({ top: 4 })
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  SettingsRow(title: string, iconEmoji: string, iconColor: string, page: string) {
    Row() {
      // 图标背景
      Column() {
        Text(iconEmoji)
          .fontSize(16)
      }
      .width(32)
      .height(32)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.hexToRgba(iconColor, 0.15))
      .borderRadius(8)

      Text(title)
        .fontSize(16)
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ left: 12 })
        .layoutWeight(1)

      Image($r('sys.symbol.chevron_right'))
        .width(14)
        .height(14)
        .fillColor('#C7C7CC')
    }
    .width('100%')
    .height(50)
    .padding({ left: 16, right: 16 })
    .onClick(() => {
      if (page && page.length > 0) {
        router.pushUrl({ url: page });
      } else if (title === '隐私政策') {
        this.openUrl('https://stevyin.com/jobpal/privacy');
      } else if (title === '用户协议') {
        this.openUrl('https://stevyin.com/jobpal/terms');
      }
    })
  }

  @Builder
  SettingsRowWithSubtitle(title: string, iconEmoji: string, iconColor: string, page: string, subtitle: string) {
    Row() {
      // 图标背景
      Column() {
        Text(iconEmoji)
          .fontSize(16)
      }
      .width(32)
      .height(32)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.hexToRgba(iconColor, 0.15))
      .borderRadius(8)

      Column() {
        Text(title)
          .fontSize(16)
          .fontColor(AppColors.TEXT_PRIMARY)

        Text(subtitle)
          .fontSize(13)
          .fontColor(AppColors.TEXT_SECONDARY)
          .margin({ top: 2 })
      }
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 12 })
      .layoutWeight(1)

      Image($r('sys.symbol.chevron_right'))
        .width(14)
        .height(14)
        .fillColor('#C7C7CC')
    }
    .width('100%')
    .height(60)
    .padding({ left: 16, right: 16 })
    .onClick(() => {
      if (page && page.length > 0) {
        router.pushUrl({ url: page });
      }
    })
  }

  hexToRgba(hex: string, alpha: number): string {
    const r = parseInt(hex.slice(1, 3), 16);
    const g = parseInt(hex.slice(3, 5), 16);
    const b = parseInt(hex.slice(5, 7), 16);
    return `rgba(${r}, ${g}, ${b}, ${alpha})`;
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
}

// 新手引导弹窗 - iOS风格
@Component
struct OnboardingOverlay {
  @Link isVisible: boolean;
  @Prop showPrivacyDialog: boolean = false;
  onPrivacyAgree: () => void = () => {};
  onDataLoaded: () => void = () => {};
  @State currentStep: number = 0;
  @State showAIWelcome: boolean = false;
  @State aiGreeting: string = '';
  @State isLoadingAI: boolean = false;
  @State localShowPrivacyDialog: boolean = false;

  private steps: OnboardingStep[] = [
    { title: '欢迎使用JobPal 求职记', subtitle: '你的智能求职助手', icon: '✨' },
    { title: '记录求职进度', subtitle: '轻松管理面试安排', icon: '📋' },
    { title: '智能助手', subtitle: '记录职位、管理简历、记录面试', icon: '🧠' },
    { title: '数据分析', subtitle: '让求职更有方向', icon: '📊' }
  ];

  private aiGreetings: string[] = [
    '你好！我是你的求职助手 🎯\n\n无论你是应届生还是职场老手，我都会陪伴你走过求职的每一步。从简历优化到面试准备，有任何问题随时问我！',
    '欢迎来到JobPal 求职记！✨\n\n作为你的AI助手，我可以帮你分析职位匹配度、准备面试问题、优化简历内容。让我们一起找到理想的工作吧！',
    'Hi！准备好开启求职之旅了吗？🚀\n\n我会帮你追踪每一次投递，分析求职数据，提供个性化建议。记住，每一次尝试都在让你离目标更近！'
  ];

  aboutToAppear(): void {
    this.localShowPrivacyDialog = this.showPrivacyDialog;
  }

  build() {
    Stack() {
      // 新手引导内容
      Column() {
        if (this.showAIWelcome) {
          // AI欢迎页面 + 示例数据选择
          this.AIWelcomeView()
        } else {
          // 功能介绍步骤
          this.StepView()
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.BACKGROUND_CARD)

      // 隐私政策弹窗（叠加在新手引导上）
      if (this.localShowPrivacyDialog) {
        PrivacyPolicyDialog({
          isVisible: $localShowPrivacyDialog,
          onAgree: () => {
            this.localShowPrivacyDialog = false;
            this.onPrivacyAgree();
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  StepView() {
    Column() {
      // 跳过按钮
      Row() {
        Blank()
        if (this.currentStep < 3) {
          Text('跳过')
            .fontSize(17)
            .fontColor(AppColors.PRIMARY)
            .onClick(() => {
              this.showAIWelcomeScreen();
            })
        }
      }
      .width('100%')
      .padding({ top: 16, right: 20 })

      Blank()
        .layoutWeight(1)

      Column() {
        // 图标
        Column() {
          Text(this.steps[this.currentStep].icon)
            .fontSize(60)
        }
        .width(120)
        .height(120)
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#E1F0FF')
        .borderRadius(30)
        .margin({ bottom: 32 })

        Text(this.steps[this.currentStep].title)
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
          .textAlign(TextAlign.Center)
          .margin({ bottom: 12 })

        Text(this.steps[this.currentStep].subtitle)
          .fontSize(17)
          .fontColor(AppColors.TEXT_SECONDARY)
          .textAlign(TextAlign.Center)
          .margin({ bottom: 48 })

        // 进度指示器
        Row({ space: 8 }) {
          ForEach([0, 1, 2, 3], (index: number) => {
            Column()
              .width(this.currentStep === index ? 24 : 8)
              .height(8)
              .backgroundColor(this.currentStep === index ? AppColors.PRIMARY : '#E5E5EA')
              .borderRadius(4)
              .animation({ duration: 300, curve: Curve.EaseOut })
          })
        }
        .margin({ bottom: 48 })

        Button(this.currentStep === 3 ? '开始使用' : '继续')
          .width('100%')
          .height(50)
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .backgroundColor(AppColors.PRIMARY)
          .borderRadius(12)
          .onClick(() => {
            if (this.currentStep < 3) {
              this.currentStep++;
            } else {
              this.showAIWelcomeScreen();
            }
          })
      }
      .width('100%')
      .padding({ left: 40, right: 40 })

      Blank()
        .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  AIWelcomeView() {
    Column() {
      Blank()
        .layoutWeight(1)

      // AI头像
      Column() {
        Text('✨')
          .fontSize(40)
      }
      .width(100)
      .height(100)
      .linearGradient({
        direction: GradientDirection.RightBottom,
        colors: [[AppColors.PRIMARY, 0], ['#AF52DE', 1]]
      })
      .borderRadius(50)
      .justifyContent(FlexAlign.Center)

      // AI消息气泡
      if (this.isLoadingAI) {
        Row({ space: 8 }) {
          ForEach([0, 1, 2], () => {
            Circle()
              .width(10)
              .height(10)
              .fill(AppColors.PRIMARY)
          })
        }
        .padding({ top: 20, bottom: 20 })
      } else {
        Text(this.aiGreeting)
          .fontSize(16)
          .fontColor(AppColors.TEXT_PRIMARY)
          .textAlign(TextAlign.Center)
          .lineHeight(24)
          .padding(20)
          .backgroundColor(AppColors.BUTTON_SECONDARY)
          .borderRadius(16)
          .margin({ left: 24, right: 24, top: 24 })
      }

      Blank()
        .layoutWeight(1)

      // 选项按钮
      if (!this.isLoadingAI) {
        Column({ space: 12 }) {
          // 加载示例数据
          Button() {
            Row() {
              Text('📄')
                .fontSize(18)
                .margin({ right: 12 })

              Column() {
                Text('加载示例数据')
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#FFFFFF')

                Text('先体验完整功能')
                  .fontSize(12)
                  .fontColor('#FFFFFF')
                  .opacity(0.8)
                  .margin({ top: 2 })
              }
              .alignItems(HorizontalAlign.Start)

              Blank()

              Text('>')
                .fontSize(18)
                .fontColor('#FFFFFF')
            }
            .width('100%')
            .padding({ left: 20, right: 20 })
          }
          .width('100%')
          .height(60)
          .backgroundColor(AppColors.PRIMARY)
          .borderRadius(12)
          .onClick(() => {
            this.loadSampleDataAndFinish();
          })

          // 直接开始记录
          Button() {
            Row() {
              Text('➕')
                .fontSize(18)
                .margin({ right: 12 })

              Text('直接开始记录')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.TEXT_PRIMARY)

              Blank()

              Text('>')
                .fontSize(18)
                .fontColor(AppColors.TEXT_TERTIARY)
            }
            .width('100%')
            .padding({ left: 20, right: 20 })
          }
          .width('100%')
          .height(54)
          .backgroundColor(AppColors.BUTTON_SECONDARY)
          .borderRadius(12)
          .onClick(() => {
            this.finishOnboarding();
          })
        }
        .width('100%')
        .padding({ left: 24, right: 24, bottom: 40 })
      }
    }
    .width('100%')
    .height('100%')
  }

  showAIWelcomeScreen(): void {
    this.showAIWelcome = true;
    this.loadAIGreeting();
  }

  loadAIGreeting(): void {
    this.isLoadingAI = true;
    setTimeout(() => {
      const randomIndex = Math.floor(Math.random() * this.aiGreetings.length);
      this.aiGreeting = this.aiGreetings[randomIndex];
      this.isLoadingAI = false;
    }, 800);
  }

  async loadSampleDataAndFinish(): Promise<void> {
    await dataManager.loadSampleData();
    await dataManager.setFirstLaunchComplete();
    this.onDataLoaded();
    this.isVisible = false;
  }

  async finishOnboarding(): Promise<void> {
    await dataManager.setFirstLaunchComplete();
    this.isVisible = false;
  }

  // 打开隐私政策
  openPrivacyPolicy(): void {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      context.openLink('https://stevyin.com/jobpal/privacy', {
        appLinkingOnly: false
      });
    } catch (error) {
      console.error('Open privacy policy error:', JSON.stringify(error));
      // 如果openLink失败，尝试使用startAbility打开浏览器
      try {
        const ctx = getContext(this) as common.UIAbilityContext;
        ctx.startAbility({
          action: 'ohos.want.action.viewData',
          entities: ['entity.system.browsable'],
          uri: 'https://stevyin.com/jobpal/privacy'
        });
      } catch (e) {
        console.error('Start browser error:', JSON.stringify(e));
      }
    }
  }
}

// 隐私政策弹窗组件
@Component
struct PrivacyPolicyDialog {
  @Link isVisible: boolean;
  onAgree: () => void = () => {};

  build() {
    Stack() {
      // 半透明遮罩
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('rgba(0, 0, 0, 0.5)')

      // 弹窗内容
      Column() {
        // 标题
        Text('个人隐私保护指引')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
          .margin({ top: 24, bottom: 16 })

        // 内容区域
        Scroll() {
          Column() {
            Text('欢迎您使用JobPal 求职记！')
              .fontSize(15)
              .fontColor(AppColors.TEXT_PRIMARY)
              .lineHeight(24)
              .margin({ bottom: 12 })

            Text('为了更好地为您提供问题咨询、发布评论等相关服务，我们会根据您使用服务的具体功能需要，收集必要的用户信息。您可通过阅读')
              .fontSize(15)
              .fontColor(AppColors.TEXT_PRIMARY)
              .lineHeight(24)

            Row() {
              Text('《隐私政策》')
                .fontSize(15)
                .fontColor(AppColors.PRIMARY)
                .fontWeight(FontWeight.Medium)
                .decoration({ type: TextDecorationType.Underline, color: AppColors.PRIMARY })
                .onClick(() => {
                  this.openLink('https://stevyin.com/jobpal/privacy');
                })

              Text(' 和 ')
                .fontSize(15)
                .fontColor(AppColors.TEXT_PRIMARY)

              Text('《用户协议》')
                .fontSize(15)
                .fontColor(AppColors.PRIMARY)
                .fontWeight(FontWeight.Medium)
                .decoration({ type: TextDecorationType.Underline, color: AppColors.PRIMARY })
                .onClick(() => {
                  this.openLink('https://stevyin.com/jobpal/terms');
                })
            }
            .margin({ top: 4, bottom: 12 })

            Text('了解我们收集、使用、存储和共享个人信息的情况，以及对您个人隐私的保护措施。JobPal 求职记深知个人信息对您的重要性，我们将以最高标准遵守法律法规要求，尽全力保护您的个人信息安全。')
              .fontSize(15)
              .fontColor(AppColors.TEXT_PRIMARY)
              .lineHeight(24)
              .margin({ bottom: 16 })

            Text('如您同意，请点击"同意"开始接受我们的服务。')
              .fontSize(15)
              .fontColor(AppColors.TEXT_PRIMARY)
              .lineHeight(24)
          }
          .width('100%')
          .padding({ left: 20, right: 20 })
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Auto)
        .edgeEffect(EdgeEffect.Spring)

        // 按钮区域
        Row({ space: 12 }) {
          Button('暂不使用')
            .layoutWeight(1)
            .height(48)
            .fontSize(16)
            .fontColor(AppColors.TEXT_SECONDARY)
            .backgroundColor(AppColors.BUTTON_SECONDARY)
            .borderRadius(12)
            .onClick(() => {
              // 退出应用
              const context = getContext(this) as common.UIAbilityContext;
              context.terminateSelf();
            })

          Button('同意')
            .layoutWeight(1)
            .height(48)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
            .backgroundColor(AppColors.PRIMARY)
            .borderRadius(12)
            .onClick(() => {
              this.onAgree();
            })
        }
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 20, top: 16 })
      }
      .width('85%')
      .constraintSize({ maxHeight: '70%' })
      .backgroundColor(AppColors.BACKGROUND_CARD)
      .borderRadius(16)
      .shadow({
        radius: 20,
        color: 'rgba(0, 0, 0, 0.15)',
        offsetX: 0,
        offsetY: 4
      })
    }
    .width('100%')
    .height('100%')
    .alignContent(Alignment.Center)
  }

  // 打开链接
  openLink(url: string): void {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      context.openLink(url, {
        appLinkingOnly: false
      });
    } catch (error) {
      console.error('Open link error:', JSON.stringify(error));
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
}
