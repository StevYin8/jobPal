import { common } from '@kit.AbilityKit';
import { router } from '@kit.ArkUI';
import { dataManager } from '../services/DataManager';
import { themeManager } from '../services/ThemeManager';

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

// 聊天消息数据接口
interface ChatMessageData {
  role: string;
  content: string;
  timestamp: number;
}

@Entry
@Component
struct Index {
  @State currentIndex: number = 0;
  @State isInitialized: boolean = false;
  @State showOnboarding: boolean = false;
  @State refreshTrigger: number = 0;

  private tabsController: TabsController = new TabsController();

  aboutToAppear(): void {
    this.initializeApp();
  }

  async initializeApp(): Promise<void> {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      await dataManager.initialize(context);
      await themeManager.initialize(context);

      // 检查是否首次启动
      if (dataManager.isFirstLaunch) {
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
        .fontColor(this.currentIndex === targetIndex ? '#007AFF' : '#8E8E93')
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
            .fontColor('#666666')
            .margin({ top: 16 })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#F7F7F7')
      } else {
        // 主界面
        Tabs({ barPosition: BarPosition.End, controller: this.tabsController }) {
          TabContent() {
            DashboardContent({ refreshTrigger: $refreshTrigger })
          }
          .tabBar(this.TabBuilder('首页', 0, '🏠'))

          TabContent() {
            CalendarContent()
          }
          .tabBar(this.TabBuilder('日历', 1, '📅'))

          TabContent() {
            AIChatContent()
          }
          .tabBar(this.TabBuilder('AI', 2, '✨'))

          TabContent() {
            AnalyticsContent()
          }
          .tabBar(this.TabBuilder('数据', 3, '📊'))

          TabContent() {
            ProfileContent()
          }
          .tabBar(this.TabBuilder('我的', 4, '👤'))
        }
        .barHeight(49)
        .barMode(BarMode.Fixed)
        .onChange((index: number) => {
          this.currentIndex = index;
          // 切换Tab时触发刷新
          this.refreshTrigger++;
        })
      }

      // 新手引导弹窗
      if (this.showOnboarding) {
        OnboardingOverlay({ isVisible: $showOnboarding })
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
    NavDestination() {
      DashboardPage({ refreshTrigger: this.refreshTrigger })
    }
    .hideTitleBar(true)
  }
}

// Calendar 内容组件
@Component
struct CalendarContent {
  build() {
    NavDestination() {
      CalendarPage()
    }
    .hideTitleBar(true)
  }
}

// AI Chat 内容组件
@Component
struct AIChatContent {
  build() {
    NavDestination() {
      AIChatPage()
    }
    .hideTitleBar(true)
  }
}

// Analytics 内容组件
@Component
struct AnalyticsContent {
  build() {
    NavDestination() {
      AnalyticsPage()
    }
    .hideTitleBar(true)
  }
}

// Profile 内容组件
@Component
struct ProfileContent {
  build() {
    NavDestination() {
      ProfilePage()
    }
    .hideTitleBar(true)
  }
}

// Dashboard 页面
@Component
struct DashboardPage {
  @Prop @Watch('onRefreshChange') refreshTrigger: number = 0;
  @State jobs: Object[] = [];
  @State selectedStatus: string = 'all';
  @State searchText: string = '';

  aboutToAppear(): void {
    this.loadJobs();
  }

  onRefreshChange(): void {
    this.loadJobs();
  }

  loadJobs(): void {
    let jobs = dataManager.getJobs();

    // 搜索过滤
    if (this.searchText.trim().length > 0) {
      const keyword = this.searchText.toLowerCase();
      jobs = jobs.filter((job: Object) => {
        const j = job as Record<string, string>;
        return (j.companyName || '').toLowerCase().includes(keyword) ||
          (j.position || '').toLowerCase().includes(keyword);
      });
    }

    // 状态过滤
    if (this.selectedStatus !== 'all') {
      jobs = jobs.filter((job: Object) => {
        const j = job as Record<string, string>;
        return j.status === this.selectedStatus;
      });
    }

    // 排序：置顶优先，然后按创建时间
    jobs.sort((a: Object, b: Object) => {
      const ja = a as Record<string, Object>;
      const jb = b as Record<string, Object>;
      if (ja.isPinned && !jb.isPinned) return -1;
      if (!ja.isPinned && jb.isPinned) return 1;
      return (jb.createdAt as Date).getTime() - (ja.createdAt as Date).getTime();
    });

    this.jobs = jobs;
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column() {
        // 搜索栏 - iOS风格
        Row() {
          Text('🔍')
            .fontSize(14)
            .margin({ left: 8 })

          TextInput({ placeholder: '搜索公司或职位', text: this.searchText })
            .layoutWeight(1)
            .height(36)
            .backgroundColor(Color.Transparent)
            .fontSize(17)
            .placeholderColor('#8E8E93')
            .placeholderFont({ size: 17 })
            .caretColor('#007AFF')
            .onChange((value: string) => {
              this.searchText = value;
              this.loadJobs();
            })

          if (this.searchText.length > 0) {
            Image($r('sys.symbol.xmark_circle_fill'))
              .width(16)
              .height(16)
              .fillColor('#8E8E93')
              .margin({ right: 8 })
              .onClick(() => {
                this.searchText = '';
                this.loadJobs();
              })
          }
        }
        .width('100%')
        .height(36)
        .backgroundColor('#E5E5EA')
        .borderRadius(10)
        .margin({ left: 16, right: 16, bottom: 12 })

        // 状态筛选器 - iOS风格
        Scroll() {
          Row({ space: 8 }) {
            ForEach(['all', 'wishlist', 'applied', 'interviewing', 'offer'], (status: string) => {
              this.StatusChip(status)
            })
          }
          .padding({ left: 16, right: 16 })
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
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
              .fontColor('#000000')
              .margin({ top: 16 })

            Text('点击右下角添加你的第一个职位')
              .fontSize(16)
              .fontColor('#8E8E93')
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
          .padding({ left: 16, right: 16, top: 8, bottom: 100 })
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F2F2F7')

      // 浮动添加按钮 - iOS风格
      Button() {
        Text('+')
          .fontSize(28)
          .fontColor('#FFFFFF')
          .fontWeight(FontWeight.Medium)
      }
      .width(50)
      .height(50)
      .backgroundColor('#007AFF')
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
      .backgroundColor(this.selectedStatus === status ? '#007AFF' : '#FFFFFF')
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
      default:
        return '';
    }
  }
}

// 职位卡片组件 - iOS风格
@Component
struct JobCard {
  @Prop job: Record<string, Object>;

  build() {
    Column() {
      Row() {
        // 公司名和职位
        Column() {
          Row({ space: 6 }) {
            if (this.job.isPinned) {
              Image($r('sys.symbol.pin_fill'))
                .width(12)
                .height(12)
                .fillColor('#FF9500')
            }
            Text(this.job.companyName as string)
              .fontSize(20)
              .fontWeight(FontWeight.Medium)
              .fontColor('#000000')
          }

          Text(this.job.position as string)
            .fontSize(16)
            .fontColor('#8E8E93')
            .margin({ top: 4 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        // 更多按钮
        Text('⋮')
          .fontSize(20)
          .fontColor('#8E8E93')
      }
      .width('100%')

      // 进度条 - iOS风格圆点滑块
      Row() {
        ForEach(['wishlist', 'applied', 'interviewing', 'offer'], (status: string, index: number) => {
          Row() {
            // 圆点 - 第一个圆点为橙色
            Circle()
              .width(this.isStatusReached(status) ? 12 : 8)
              .height(this.isStatusReached(status) ? 12 : 8)
              .fill(this.isStatusReached(status) ? (index === 0 ? '#FF9500' : '#007AFF') : '#D1D1D6')

            // 连接线（最后一个不显示）
            if (index < 3) {
              Row()
                .layoutWeight(1)
                .height(2)
                .backgroundColor(this.isStatusReached(status) && this.isNextStatusReached(status) ? '#007AFF' : '#D1D1D6')
            }
          }
          .layoutWeight(index < 3 ? 1 : 0)
        })
      }
      .width('100%')
      .margin({ top: 16 })

      // 状态文字
      Row() {
        ForEach(['意愿', '申请', '面试', '录用'], (label: string, index: number) => {
          Text(label)
            .fontSize(11)
            .fontColor('#8E8E93')
            .width(50)
            .textAlign(index === 0 ? TextAlign.Start : (index === 3 ? TextAlign.End : TextAlign.Center))
        })
      }
      .width('100%')
      .margin({ top: 6 })
      .justifyContent(FlexAlign.SpaceBetween)
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(12)
    .shadow({
      radius: 5,
      color: 'rgba(0, 0, 0, 0.05)',
      offsetX: 0,
      offsetY: 2
    })
  }

  isStatusReached(checkStatus: string): boolean {
    const statusOrder = ['wishlist', 'applied', 'interviewing', 'offer'];
    const currentIndex = statusOrder.indexOf(this.job.status as string);
    const checkIndex = statusOrder.indexOf(checkStatus);
    if (this.job.status === 'rejected') {
      return checkIndex <= 2;
    }
    return checkIndex <= currentIndex;
  }

  isNextStatusReached(checkStatus: string): boolean {
    const statusOrder = ['wishlist', 'applied', 'interviewing', 'offer'];
    const checkIndex = statusOrder.indexOf(checkStatus);
    if (checkIndex < 3) {
      return this.isStatusReached(statusOrder[checkIndex + 1]);
    }
    return false;
  }

  getStatusDisplayName(status: string): string {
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

  getStatusColor(status: string): string {
    switch (status) {
      case 'wishlist':
        return '#FF9500';
      case 'applied':
        return '#5856D6';
      case 'interviewing':
        return '#007AFF';
      case 'offer':
        return '#34C759';
      case 'rejected':
        return '#FF3B30';
      default:
        return '#8E8E93';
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

// Calendar 页面 - iOS风格
@Component
struct CalendarPage {
  @State currentDate: Date = new Date();
  @State interviews: Object[] = [];
  @State selectedDay: number = new Date().getDate();

  aboutToAppear(): void {
    this.interviews = dataManager.getUpcomingInterviews();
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
                .fillColor('#007AFF')
                .onClick(() => {
                  this.currentDate = new Date(this.currentDate.getFullYear(), this.currentDate.getMonth() - 1, 1);
                })

              Text(this.formatMonth(this.currentDate))
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor('#000000')
                .layoutWeight(1)
                .textAlign(TextAlign.Center)

              Image($r('sys.symbol.chevron_right'))
                .width(20)
                .height(20)
                .fillColor('#007AFF')
                .onClick(() => {
                  this.currentDate = new Date(this.currentDate.getFullYear(), this.currentDate.getMonth() + 1, 1);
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
                    .fontColor('#8E8E93')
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
                        .fontColor(this.isToday(day) ? '#FFFFFF' : '#000000')
                        .fontWeight(this.isToday(day) ? FontWeight.Medium : FontWeight.Normal)
                    }
                    .width(36)
                    .height(36)
                    .justifyContent(FlexAlign.Center)
                    .backgroundColor(this.isToday(day) ? '#007AFF' : Color.Transparent)
                    .borderRadius(18)
                    .onClick(() => {
                      this.selectedDay = day;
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
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .margin({ left: 16, right: 16, top: 16 })

          // 今日面试 - iOS风格
          Column() {
            Text('今日面试')
              .fontSize(20)
              .fontWeight(FontWeight.Medium)
              .fontColor('#000000')
              .margin({ bottom: 16 })

            if (this.interviews.length === 0) {
              Column() {
                // 日历图标带勾
                Stack() {
                  Image($r('sys.symbol.calendar'))
                    .width(50)
                    .height(50)
                    .fillColor('#007AFF')

                  Image($r('sys.symbol.checkmark_circle_fill'))
                    .width(20)
                    .height(20)
                    .fillColor('#34C759')
                    .position({ x: 35, y: 35 })
                }

                Text('今日无面试安排')
                  .fontSize(16)
                  .fontColor('#000000')
                  .margin({ top: 16 })

                Text('您可以点击右下角的"+"按钮添加面试')
                  .fontSize(14)
                  .fontColor('#8E8E93')
                  .margin({ top: 8 })
              }
              .width('100%')
              .padding({ top: 40, bottom: 40 })
            } else {
              ForEach(this.interviews.slice(0, 5), (interview: Object) => {
                InterviewCard({ interview: interview as Record<string, Object> })
              })
            }
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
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
      .backgroundColor('#007AFF')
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
    .backgroundColor('#F2F2F7')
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
        Image($r('sys.symbol.video_fill'))
          .width(14)
          .height(14)
          .fillColor('#FFFFFF')
      }
      .width(32)
      .height(32)
      .justifyContent(FlexAlign.Center)
      .backgroundColor('#007AFF')
      .borderRadius(16)

      Column() {
        Text(this.interview.companyName as string)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor('#000000')

        Text(this.interview.jobTitle as string)
          .fontSize(14)
          .fontColor('#8E8E93')
          .margin({ top: 2 })

        Text(`${this.formatDate(this.interview.date as number)} ${this.interview.startTime as string}`)
          .fontSize(14)
          .fontColor('#8E8E93')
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
    .backgroundColor('#FFFFFF')
    .borderRadius(10)
    .margin({ bottom: 8 })
  }

  formatDate(timestamp: number): string {
    const date = new Date(timestamp);
    return `${date.getMonth() + 1}月${date.getDate()}日`;
  }
}

// AI Chat 页面 - iOS风格
@Component
struct AIChatPage {
  @State messages: Object[] = [];
  @State inputText: string = '';
  @State isLoading: boolean = false;

  build() {
    Column() {
      // 顶部导航 - iOS风格
      Row() {
        Text('AI 求职助手')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor('#000000')
          .layoutWeight(1)
          .textAlign(TextAlign.Center)

        Button() {
          Text('👤')
            .fontSize(20)
        }
        .width(36)
        .height(36)
        .backgroundColor(Color.Transparent)
        .position({ x: '100%', y: 0 })
        .translate({ x: -44 })
        .onClick(() => {
          router.pushUrl({ url: 'pages/ai/AIPersonaSelectionPage' });
        })
      }
      .width('100%')
      .height(44)
      .backgroundColor('#F2F2F7')
      .border({ width: { bottom: 0.5 }, color: '#C6C6C8' })

      // 消息列表
      List() {
        ForEach(this.messages, (message: Object) => {
          ListItem() {
            ChatBubble({ message: message as Record<string, Object> })
          }
        })
      }
      .width('100%')
      .layoutWeight(1)
      .padding(16)
      .backgroundColor('#F2F2F7')

      // 快捷功能区 - iOS风格
      if (this.messages.length === 0) {
        Column() {
          Text('✨')
            .fontSize(60)
            .margin({ bottom: 16 })

          Text('AI 求职助手')
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor('#000000')
            .margin({ bottom: 8 })

          Text('我可以帮你分析职位、优化简历、模拟面试')
            .fontSize(15)
            .fontColor('#8E8E93')
            .margin({ bottom: 24 })

          Column({ space: 8 }) {
            ForEach([
              '帮我分析这个职位',
              '优化我的简历',
              '模拟面试'
            ], (text: string) => {
              Row() {
                Text(text)
                  .fontSize(15)
                  .fontColor('#007AFF')
                  .layoutWeight(1)

                Text('→')
                  .fontSize(16)
                  .fontColor('#007AFF')
              }
              .width('100%')
              .padding({ left: 16, right: 12, top: 12, bottom: 12 })
              .backgroundColor('#FFFFFF')
              .borderRadius(12)
              .onClick(() => {
                this.inputText = text;
                this.sendMessage();
              })
            })
          }
          .width('100%')
          .padding({ left: 16, right: 16 })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#F2F2F7')
      }

      // 输入区域 - iOS风格
      Row({ space: 8 }) {
        Row() {
          TextInput({ placeholder: '输入你的问题...', text: this.inputText })
            .layoutWeight(1)
            .height(36)
            .backgroundColor(Color.Transparent)
            .fontSize(17)
            .placeholderColor('#8E8E93')
            .caretColor('#007AFF')
            .onChange((value: string) => {
              this.inputText = value;
            })
        }
        .layoutWeight(1)
        .height(36)
        .backgroundColor('#FFFFFF')
        .borderRadius(18)
        .padding({ left: 12, right: 12 })
        .border({ width: 1, color: '#E5E5EA' })

        Button() {
          if (this.isLoading) {
            LoadingProgress()
              .width(20)
              .height(20)
              .color('#FFFFFF')
          } else {
            Text('↑')
              .fontSize(16)
              .fontColor('#FFFFFF')
          }
        }
        .width(36)
        .height(36)
        .backgroundColor(this.inputText.length > 0 ? '#007AFF' : '#C7C7CC')
        .borderRadius(18)
        .enabled(this.inputText.length > 0 && !this.isLoading)
        .onClick(() => {
          this.sendMessage();
        })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 8 })
      .backgroundColor('#F2F2F7')
      .border({ width: { top: 0.5 }, color: '#C6C6C8' })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F2F2F7')
  }

  async sendMessage(): Promise<void> {
    if (this.inputText.trim().length === 0) return;

    const userMessage: ChatMessageData = {
      role: 'user',
      content: this.inputText,
      timestamp: Date.now()
    };
    this.messages.push(userMessage);
    this.inputText = '';
    this.isLoading = true;

    // 模拟AI回复（实际应调用AI服务）
    setTimeout(() => {
      const assistantMessage: ChatMessageData = {
        role: 'assistant',
        content: '感谢您的提问！我正在分析您的问题，请稍候...\n\n这是一个示例回复。在实际使用中，这里会显示AI的真实回答。',
        timestamp: Date.now()
      };
      this.messages.push(assistantMessage);
      this.isLoading = false;
    }, 1500);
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
      .backgroundColor(this.message.role === 'user' ? '#007AFF' : '#FFFFFF')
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
  @State stats: Record<string, Object> = {};

  aboutToAppear(): void {
    const statsData = dataManager.getJobStats();
    this.stats.total = statsData.total;
    this.stats.interviewCount = statsData.interviewCount;
    this.stats.offerCount = statsData.offerCount;
    this.stats.interviewRate = statsData.interviewRate;
    this.stats.offerRate = statsData.offerRate;
  }

  build() {
    Column() {
      // 顶部标题 - iOS风格
      Row() {
        Text('求职分析')
          .fontSize(34)
          .fontWeight(FontWeight.Bold)
          .fontColor('#000000')
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 8 })

      Scroll() {
        Column() {
          // 求职活跃度卡片 - iOS风格
          Row({ space: 16 }) {
            // 左侧环形图
            Stack() {
              // 外圈
              Circle()
                .width(70)
                .height(70)
                .fill(Color.Transparent)
                .stroke('#E5E5EA')
                .strokeWidth(8)

              // 进度圈
              Circle()
                .width(70)
                .height(70)
                .fill(Color.Transparent)
                .stroke('#007AFF')
                .strokeWidth(8)

              // 中心数字
              Column() {
                Text((this.stats.total as number ?? 0).toString())
                  .fontSize(24)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#007AFF')
                Text('分')
                  .fontSize(12)
                  .fontColor('#8E8E93')
              }
            }

            // 右侧文字
            Column() {
              Row({ space: 4 }) {
                Text('🔥')
                  .fontSize(16)
                Text('求职活跃度')
                  .fontSize(17)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#000000')

                Image($r('sys.symbol.info_circle'))
                  .width(16)
                  .height(16)
                  .fillColor('#C7C7CC')
              }

              Text('建议尝试重新整理方向，提高活跃度！')
                .fontSize(14)
                .fontColor('#8E8E93')
                .margin({ top: 4 })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .margin({ bottom: 12 })

          // 过去7天统计
          Column() {
            Row({ space: 4 }) {
              Text('📅')
                .fontSize(14)
              Text('过去7天')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor('#000000')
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
          .backgroundColor('#FFFFFF')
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
                .fontColor('#000000')

              Text('查看你在不同公司、岗位和轮次的面试表现')
                .fontSize(14)
                .fontColor('#8E8E93')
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
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .margin({ bottom: 12 })

          // 趋势图 - iOS风格
          Column() {
            Row() {
              Row({ space: 4 }) {
                Text('📈')
                  .fontSize(14)
                Text('趋势图')
                  .fontSize(17)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#000000')
              }

              Blank()

              Row() {
                Text('申请')
                  .fontSize(13)
                  .fontColor('#FFFFFF')
                  .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                  .backgroundColor('#34C759')
                  .borderRadius(14)

                Text('面试')
                  .fontSize(13)
                  .fontColor('#666666')
                  .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                  .backgroundColor('#F0F0F0')
                  .borderRadius(14)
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
                    .fill('#FF9500')
                  Text(day)
                    .fontSize(11)
                    .fontColor('#8E8E93')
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
                  .fontColor('#8E8E93')
                Text((this.stats.total as number ?? 0).toString())
                  .fontSize(24)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#007AFF')
                  .margin({ top: 4 })
              }
              .alignItems(HorizontalAlign.Start)

              Column() {
                Text('日均')
                  .fontSize(13)
                  .fontColor('#8E8E93')
                Text('0')
                  .fontSize(24)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#000000')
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
          .backgroundColor('#FFFFFF')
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
                .fontColor('#000000')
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
                  .fontColor('#000000')
                Text('建议至少新增 3-5 个投递')
                  .fontSize(14)
                  .fontColor('#8E8E93')
                  .margin({ top: 4 })
              }
              .alignItems(HorizontalAlign.Start)
              .margin({ left: 12 })
            }
            .width('100%')
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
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
                .fontColor('#000000')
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
                .fontColor('#000000')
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
                .fontColor('#000000')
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
          .backgroundColor('#FFFFFF')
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
    .backgroundColor('#F2F2F7')
  }

  getStatusCount(status: string): number {
    const jobs = dataManager.getJobs();
    return jobs.filter((job: Object) => {
      const j = job as Record<string, string>;
      return j.status === status;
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
          .fontColor('#000000')
      }
      Text(label)
        .fontSize(13)
        .fontColor('#8E8E93')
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
}

// Profile 页面 - iOS风格
@Component
struct ProfilePage {
  @State userName: string = '';
  @State isPro: boolean = false;
  @State jobStats: JobStats = { total: 0, offer: 0, rejected: 0 };

  aboutToAppear(): void {
    this.userName = dataManager.userName || '求职者';
    this.isPro = dataManager.isPro;
    this.loadStats();
  }

  loadStats(): void {
    const jobs = dataManager.getJobs();
    this.jobStats.total = jobs.length;
    this.jobStats.offer = jobs.filter((j: Object) => (j as Record<string, string>).status === 'offer').length;
    this.jobStats.rejected = jobs.filter((j: Object) => (j as Record<string, string>).status === 'rejected').length;
  }

  build() {
    Column() {
      // 顶部标题 - iOS风格
      Row() {
        Text('我的')
          .fontSize(34)
          .fontWeight(FontWeight.Bold)
          .fontColor('#000000')
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 8 })

      Scroll() {
        Column() {
          // 用户信息卡片 - iOS风格
          Row({ space: 16 }) {
            // 用户头像
            Column() {
              Text(this.userName.slice(0, 1))
                .fontSize(36)
                .fontWeight(FontWeight.Medium)
                .fontColor('#007AFF')
            }
            .width(80)
            .height(80)
            .justifyContent(FlexAlign.Center)
            .backgroundColor('#E1F0FF')
            .borderRadius(40)
            .border({ width: 2, color: '#C7E2FF' })

            // 用户信息
            Column() {
              Row({ space: 8 }) {
                Text(this.userName)
                  .fontSize(20)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#000000')

                // 版本标签
                Text(this.isPro ? 'Pro' : '免费版')
                  .fontSize(12)
                  .fontColor(this.isPro ? '#FFD700' : '#8E8E93')
                  .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                  .backgroundColor(this.isPro ? 'rgba(255, 215, 0, 0.15)' : '#F2F2F7')
                  .borderRadius(10)
              }

              Text('点击编辑个人资料')
                .fontSize(15)
                .fontColor('#8E8E93')
                .margin({ top: 4 })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            // 编辑按钮
            Text('编辑')
              .fontSize(14)
              .fontColor('#8E8E93')
              .padding({ left: 12, right: 12, top: 6, bottom: 6 })
              .backgroundColor('#F2F2F7')
              .borderRadius(14)
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)

          // 求职记录统计 - iOS风格
          Column() {
            Row() {
              Text('求职归档')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor('#000000')

              Blank()

              Text('查看全部')
                .fontSize(14)
                .fontColor('#007AFF')
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 16, bottom: 12 })

            Row() {
              this.StatItem(this.jobStats.total, '总计')
              Divider().vertical(true).height(30).color('#E5E5EA')
              this.StatItem(this.jobStats.offer, '录用')
              Divider().vertical(true).height(30).color('#E5E5EA')
              this.StatItem(this.jobStats.rejected, '拒绝')
            }
            .width('100%')
            .padding({ bottom: 16 })
          }
          .width('100%')
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .margin({ top: 12 })

          // 求职工具区域 - iOS风格
          Column() {
            Text('求职工具')
              .fontSize(13)
              .fontColor('#8E8E93')
              .fontWeight(FontWeight.Medium)
              .padding({ left: 16, bottom: 8 })
              .width('100%')

            Column() {
              this.SettingsRow('MBTI职业测评', '🧩', '#FF8C42', 'pages/mbti/MBTITestEntryPage')
            }
            .backgroundColor('#FFFFFF')
            .borderRadius(12)
          }
          .width('100%')
          .margin({ top: 24 })
          .alignItems(HorizontalAlign.Start)

          // 设置区域 - iOS风格
          Column() {
            Text('设置')
              .fontSize(13)
              .fontColor('#8E8E93')
              .fontWeight(FontWeight.Medium)
              .padding({ left: 16, bottom: 8 })
              .width('100%')

            Column() {
              this.SettingsRow('简历管理', '📄', '#007AFF', 'pages/profile/ResumeManagementPage')
              Divider().color('#E5E5EA').margin({ left: 56 })
              this.SettingsRow('数据导入/导出', '🔄', '#FF6B35', 'pages/profile/DataExportPage')
              Divider().color('#E5E5EA').margin({ left: 56 })
              this.SettingsRow('语言设置', '🌐', '#5AC8FA', 'pages/profile/LanguageSettingsPage')
              Divider().color('#E5E5EA').margin({ left: 56 })
              this.SettingsRow('外观设置', '🎨', '#9B59B6', 'pages/profile/AppearanceSettingsPage')
            }
            .backgroundColor('#FFFFFF')
            .borderRadius(12)
          }
          .width('100%')
          .margin({ top: 24 })
          .alignItems(HorizontalAlign.Start)

          // 订阅管理 - iOS风格
          Column() {
            Text('订阅管理')
              .fontSize(13)
              .fontColor('#8E8E93')
              .fontWeight(FontWeight.Medium)
              .padding({ left: 16, bottom: 8 })
              .width('100%')

            Column() {
              this.SettingsRow('升级订阅', '👑', '#FFD700', 'pages/profile/SubscriptionPage')
            }
            .backgroundColor('#FFFFFF')
            .borderRadius(12)
          }
          .width('100%')
          .margin({ top: 24 })
          .alignItems(HorizontalAlign.Start)

          // 服务条款 - iOS风格
          Column() {
            Text('服务条款')
              .fontSize(13)
              .fontColor('#8E8E93')
              .fontWeight(FontWeight.Medium)
              .padding({ left: 16, bottom: 8 })
              .width('100%')

            Column() {
              this.SettingsRow('隐私政策', '🔒', '#34C759', '')
              Divider().color('#E5E5EA').margin({ left: 56 })
              this.SettingsRow('用户协议', '📃', '#FF9500', '')
              Divider().color('#E5E5EA').margin({ left: 56 })
              this.SettingsRow('关于我们', 'ℹ️', '#8E8E93', 'pages/profile/AboutPage')
            }
            .backgroundColor('#FFFFFF')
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
    .backgroundColor('#F2F2F7')
  }

  @Builder
  StatItem(count: number, label: string) {
    Column() {
      Text(count.toString())
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor('#000000')

      Text(label)
        .fontSize(14)
        .fontColor('#8E8E93')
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
        .fontColor('#000000')
        .margin({ left: 12 })
        .layoutWeight(1)

      Text('>')
        .fontSize(14)
        .fontColor('#C7C7CC')
    }
    .width('100%')
    .height(50)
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
}

// 新手引导弹窗 - iOS风格
@Component
struct OnboardingOverlay {
  @Link isVisible: boolean;
  @State currentStep: number = 0;

  private steps: OnboardingStep[] = [
    { title: '欢迎使用职派', subtitle: '你的智能求职助手', icon: '✨' },
    { title: '记录求职进度', subtitle: '轻松管理面试安排', icon: '📋' },
    { title: 'AI智能助手', subtitle: '分析职位、优化简历、模拟面试', icon: '🧠' },
    { title: '数据分析', subtitle: '让求职更有方向', icon: '📊' }
  ];

  build() {
    Column() {
      // 跳过按钮
      Row() {
        Blank()
        if (this.currentStep < 3) {
          Text('跳过')
            .fontSize(17)
            .fontColor('#007AFF')
            .onClick(() => {
              dataManager.setFirstLaunchComplete();
              this.isVisible = false;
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
          .fontColor('#000000')
          .textAlign(TextAlign.Center)
          .margin({ bottom: 12 })

        Text(this.steps[this.currentStep].subtitle)
          .fontSize(17)
          .fontColor('#8E8E93')
          .textAlign(TextAlign.Center)
          .margin({ bottom: 48 })

        // 进度指示器
        Row({ space: 8 }) {
          ForEach([0, 1, 2, 3], (index: number) => {
            Column()
              .width(this.currentStep === index ? 24 : 8)
              .height(8)
              .backgroundColor(this.currentStep === index ? '#007AFF' : '#E5E5EA')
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
          .backgroundColor('#007AFF')
          .borderRadius(12)
          .onClick(() => {
            if (this.currentStep < 3) {
              this.currentStep++;
            } else {
              dataManager.setFirstLaunchComplete();
              this.isVisible = false;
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
    .backgroundColor('#FFFFFF')
  }
}
