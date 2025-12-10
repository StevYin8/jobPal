import { common } from '@kit.AbilityKit';
import { dataManager } from '../services/DataManager';
import { themeManager } from '../services/ThemeManager';

@Entry
@Component
struct Index {
  @State currentIndex: number = 0;
  @State isInitialized: boolean = false;
  @State showOnboarding: boolean = false;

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
  TabBuilder(title: string, targetIndex: number, selectedIcon: Resource, normalIcon: Resource) {
    Column() {
      Image(this.currentIndex === targetIndex ? selectedIcon : normalIcon)
        .width(24)
        .height(24)
        .fillColor(this.currentIndex === targetIndex ? '#0088FF' : '#999999')

      Text(title)
        .fontSize(10)
        .fontWeight(this.currentIndex === targetIndex ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.currentIndex === targetIndex ? '#0088FF' : '#999999')
        .margin({ top: 4 })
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
            DashboardContent()
          }
          .tabBar(this.TabBuilder('首页', 0, $r('sys.symbol.house_fill'), $r('sys.symbol.house')))

          TabContent() {
            CalendarContent()
          }
          .tabBar(this.TabBuilder('日历', 1, $r('sys.symbol.calendar'), $r('sys.symbol.calendar')))

          TabContent() {
            AIChatContent()
          }
          .tabBar(this.TabBuilder('AI助手', 2, $r('sys.symbol.sparkles'), $r('sys.symbol.sparkles')))

          TabContent() {
            AnalyticsContent()
          }
          .tabBar(this.TabBuilder('数据', 3, $r('sys.symbol.chart_pie_fill'), $r('sys.symbol.chart_pie')))

          TabContent() {
            ProfileContent()
          }
          .tabBar(this.TabBuilder('我的', 4, $r('sys.symbol.person_fill'), $r('sys.symbol.person')))
        }
        .barHeight(56)
        .barMode(BarMode.Fixed)
        .onChange((index: number) => {
          this.currentIndex = index;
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
  build() {
    NavDestination() {
      DashboardPage()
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
  @State jobs: Object[] = [];
  @State selectedStatus: string = 'all';
  @State searchText: string = '';

  aboutToAppear(): void {
    this.loadJobs();
  }

  loadJobs(): void {
    this.jobs = dataManager.getJobs();
  }

  build() {
    Column() {
      // 顶部导航栏
      Row() {
        Text('职派')
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor('#000000')

        Blank()

        Button() {
          Image($r('sys.symbol.plus'))
            .width(20)
            .height(20)
            .fillColor('#0088FF')
        }
        .width(40)
        .height(40)
        .backgroundColor('#F0F0F0')
        .borderRadius(20)
        .onClick(() => {
          // TODO: 跳转到添加职位页面
        })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })

      // 搜索栏
      Row() {
        Image($r('sys.symbol.magnifyingglass'))
          .width(16)
          .height(16)
          .fillColor('#999999')
          .margin({ left: 12 })

        TextInput({ placeholder: '搜索公司或职位', text: this.searchText })
          .width('100%')
          .height(36)
          .backgroundColor(Color.Transparent)
          .fontSize(14)
          .placeholderColor('#999999')
          .onChange((value: string) => {
            this.searchText = value;
          })
      }
      .width('100%')
      .height(40)
      .backgroundColor('#F5F5F5')
      .borderRadius(20)
      .margin({ left: 16, right: 16, bottom: 12 })

      // 状态筛选器
      Scroll() {
        Row({ space: 8 }) {
          ForEach(['all', 'wishlist', 'applied', 'interviewing', 'offer', 'rejected'], (status: string) => {
            this.StatusChip(status)
          })
        }
        .padding({ left: 16, right: 16 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .margin({ bottom: 12 })

      // 职位列表
      if (this.jobs.length === 0) {
        // 空状态
        Column() {
          Image($r('sys.symbol.briefcase'))
            .width(80)
            .height(80)
            .fillColor('#CCCCCC')

          Text('暂无职位记录')
            .fontSize(16)
            .fontColor('#999999')
            .margin({ top: 16 })

          Text('点击右上角添加你的第一个职位')
            .fontSize(14)
            .fontColor('#CCCCCC')
            .margin({ top: 8 })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List({ space: 12 }) {
          ForEach(this.jobs, (job: Object) => {
            ListItem() {
              JobCard({ job: job as Record<string, Object> })
            }
          })
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 16, right: 16 })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F7F7F7')
  }

  @Builder
  StatusChip(status: string) {
    Text(this.getStatusName(status))
      .fontSize(13)
      .fontColor(this.selectedStatus === status ? '#FFFFFF' : '#666666')
      .padding({ left: 14, right: 14, top: 6, bottom: 6 })
      .backgroundColor(this.selectedStatus === status ? '#0088FF' : '#F0F0F0')
      .borderRadius(16)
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
}

// 职位卡片组件
@Component
struct JobCard {
  @Prop job: Record<string, Object>;

  build() {
    Column() {
      Row() {
        // 公司名和职位
        Column() {
          Text(this.job.companyName as string)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor('#000000')

          Text(this.job.position as string)
            .fontSize(14)
            .fontColor('#666666')
            .margin({ top: 4 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        // 状态标签
        Text(this.getStatusDisplayName(this.job.status as string))
          .fontSize(12)
          .fontColor('#FFFFFF')
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .backgroundColor(this.getStatusColor(this.job.status as string))
          .borderRadius(12)
      }
      .width('100%')

      // 薪资和地点
      Row({ space: 16 }) {
        if (this.job.salary) {
          Row({ space: 4 }) {
            Image($r('sys.symbol.yuan_sign_circle'))
              .width(14)
              .height(14)
              .fillColor('#999999')
            Text(this.job.salary as string)
              .fontSize(13)
              .fontColor('#999999')
          }
        }

        if (this.job.location) {
          Row({ space: 4 }) {
            Image($r('sys.symbol.location'))
              .width(14)
              .height(14)
              .fillColor('#999999')
            Text(this.job.location as string)
              .fontSize(13)
              .fontColor('#999999')
          }
        }
      }
      .width('100%')
      .margin({ top: 12 })
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(12)
    .shadow({
      radius: 4,
      color: 'rgba(0, 0, 0, 0.05)',
      offsetX: 0,
      offsetY: 2
    })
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
        return '#999999';
    }
  }
}

// Calendar 页面
@Component
struct CalendarPage {
  @State currentDate: Date = new Date();
  @State interviews: Object[] = [];

  aboutToAppear(): void {
    this.interviews = dataManager.getUpcomingInterviews();
  }

  build() {
    Column() {
      // 顶部标题
      Row() {
        Text('日历')
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor('#000000')
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })

      // 日历视图
      Column() {
        Text(this.formatMonth(this.currentDate))
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor('#000000')

        // 简化的日历网格
        Grid() {
          ForEach(['日', '一', '二', '三', '四', '五', '六'], (day: string) => {
            GridItem() {
              Text(day)
                .fontSize(12)
                .fontColor('#999999')
            }
          })
        }
        .columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr')
        .rowsGap(8)
        .columnsGap(8)
        .height(30)
        .margin({ top: 16 })
      }
      .width('100%')
      .padding(16)
      .backgroundColor('#FFFFFF')
      .borderRadius(12)
      .margin({ left: 16, right: 16, top: 12 })

      // 即将进行的面试
      Column() {
        Text('即将进行的面试')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor('#000000')
          .margin({ bottom: 12 })

        if (this.interviews.length === 0) {
          Text('暂无面试安排')
            .fontSize(14)
            .fontColor('#999999')
            .margin({ top: 20 })
        } else {
          ForEach(this.interviews.slice(0, 5), (interview: Object) => {
            InterviewCard({ interview: interview as Record<string, Object> })
          })
        }
      }
      .width('100%')
      .padding(16)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F7F7F7')
  }

  formatMonth(date: Date): string {
    return `${date.getFullYear()}年${date.getMonth() + 1}月`;
  }
}

// 面试卡片组件
@Component
struct InterviewCard {
  @Prop interview: Record<string, Object>;

  build() {
    Row() {
      Column() {
        Text(this.interview.companyName as string)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#000000')

        Text(this.interview.jobTitle as string)
          .fontSize(13)
          .fontColor('#666666')
          .margin({ top: 2 })

        Row({ space: 8 }) {
          Text(this.formatDate(this.interview.date as number))
            .fontSize(12)
            .fontColor('#999999')

          Text(this.interview.startTime as string)
            .fontSize(12)
            .fontColor('#0088FF')
        }
        .margin({ top: 6 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding(12)
    .backgroundColor('#FFFFFF')
    .borderRadius(8)
    .margin({ bottom: 8 })
  }

  formatDate(timestamp: number): string {
    const date = new Date(timestamp);
    return `${date.getMonth() + 1}月${date.getDate()}日`;
  }
}

// AI Chat 页面
@Component
struct AIChatPage {
  @State messages: Object[] = [];
  @State inputText: string = '';
  @State isLoading: boolean = false;

  build() {
    Column() {
      // 顶部导航
      Row() {
        Text('AI 职业顾问')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#000000')

        Blank()

        Button() {
          Image($r('sys.symbol.person_crop_circle'))
            .width(20)
            .height(20)
            .fillColor('#0088FF')
        }
        .width(36)
        .height(36)
        .backgroundColor('#F0F0F0')
        .borderRadius(18)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })
      .backgroundColor('#FFFFFF')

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

      // 快捷功能区
      if (this.messages.length === 0) {
        Column() {
          Text('你可以问我：')
            .fontSize(14)
            .fontColor('#999999')
            .margin({ bottom: 12 })

          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
            ForEach([
              '帮我分析这个职位',
              '优化我的简历',
              '模拟面试',
              '薪资谈判技巧'
            ], (text: string) => {
              Text(text)
                .fontSize(13)
                .fontColor('#0088FF')
                .padding({ left: 12, right: 12, top: 8, bottom: 8 })
                .backgroundColor('#F0F8FF')
                .borderRadius(16)
                .margin({ right: 8, bottom: 8 })
                .onClick(() => {
                  this.inputText = text;
                })
            })
          }
        }
        .width('100%')
        .padding(16)
      }

      // 输入区域
      Row({ space: 12 }) {
        TextInput({ placeholder: '输入你的问题...', text: this.inputText })
          .layoutWeight(1)
          .height(40)
          .backgroundColor('#F5F5F5')
          .borderRadius(20)
          .padding({ left: 16, right: 16 })
          .fontSize(14)
          .onChange((value: string) => {
            this.inputText = value;
          })

        Button() {
          if (this.isLoading) {
            LoadingProgress()
              .width(20)
              .height(20)
              .color('#FFFFFF')
          } else {
            Image($r('sys.symbol.arrow_up'))
              .width(18)
              .height(18)
              .fillColor('#FFFFFF')
          }
        }
        .width(40)
        .height(40)
        .backgroundColor(this.inputText.length > 0 ? '#0088FF' : '#CCCCCC')
        .borderRadius(20)
        .enabled(this.inputText.length > 0 && !this.isLoading)
        .onClick(() => {
          this.sendMessage();
        })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })
      .backgroundColor('#FFFFFF')
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F7F7F7')
  }

  async sendMessage(): Promise<void> {
    if (this.inputText.trim().length === 0) return;

    const userMessage = {
      role: 'user',
      content: this.inputText,
      timestamp: Date.now()
    };
    this.messages.push(userMessage);
    this.inputText = '';
    this.isLoading = true;

    // 模拟AI回复（实际应调用AI服务）
    setTimeout(() => {
      const assistantMessage = {
        role: 'assistant',
        content: '感谢您的提问！我正在分析您的问题，请稍候...\n\n这是一个示例回复。在实际使用中，这里会显示AI的真实回答。',
        timestamp: Date.now()
      };
      this.messages.push(assistantMessage);
      this.isLoading = false;
    }, 1500);
  }
}

// 聊天气泡组件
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
          .fontSize(14)
          .fontColor(this.message.role === 'user' ? '#FFFFFF' : '#000000')
          .lineHeight(22)
      }
      .maxWidth('80%')
      .padding(12)
      .backgroundColor(this.message.role === 'user' ? '#0088FF' : '#FFFFFF')
      .borderRadius(16)

      if (this.message.role !== 'user') {
        Blank()
      }
    }
    .width('100%')
    .margin({ bottom: 12 })
  }
}

// Analytics 页面
@Component
struct AnalyticsPage {
  @State stats: Record<string, Object> = {};

  aboutToAppear(): void {
    const statsData = dataManager.getJobStats();
    this.stats = {
      total: statsData.total,
      interviewCount: statsData.interviewCount,
      offerCount: statsData.offerCount,
      interviewRate: statsData.interviewRate,
      offerRate: statsData.offerRate
    };
  }

  build() {
    Column() {
      // 顶部标题
      Row() {
        Text('数据分析')
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor('#000000')
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })

      Scroll() {
        Column() {
          // 概览卡片
          Row({ space: 12 }) {
            this.StatCard('投递总数', (this.stats.total as number ?? 0).toString(), '#0088FF')
            this.StatCard('面试数', (this.stats.interviewCount as number ?? 0).toString(), '#007AFF')
          }
          .width('100%')
          .margin({ bottom: 12 })

          Row({ space: 12 }) {
            this.StatCard('录用数', (this.stats.offerCount as number ?? 0).toString(), '#34C759')
            this.StatCard('面试率', `${(this.stats.interviewRate as number ?? 0).toFixed(1)}%`, '#FF9500')
          }
          .width('100%')
          .margin({ bottom: 24 })

          // 状态分布
          Column() {
            Text('状态分布')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor('#000000')
              .margin({ bottom: 16 })

            // 简化的统计图
            Row({ space: 8 }) {
              ForEach([
                { name: '意向', color: '#FF9500' },
                { name: '投递', color: '#5856D6' },
                { name: '面试', color: '#007AFF' },
                { name: '录用', color: '#34C759' },
                { name: '拒绝', color: '#FF3B30' }
              ], (item: Record<string, string>) => {
                Column() {
                  Text(item.name)
                    .fontSize(11)
                    .fontColor('#666666')

                  Column()
                    .width(40)
                    .height(60)
                    .backgroundColor(item.color)
                    .borderRadius(4)
                    .margin({ top: 8 })
                }
              })
            }
            .width('100%')
            .justifyContent(FlexAlign.SpaceAround)
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
        }
        .padding({ left: 16, right: 16 })
      }
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F7F7F7')
  }

  @Builder
  StatCard(title: string, value: string, color: string) {
    Column() {
      Text(value)
        .fontSize(28)
        .fontWeight(FontWeight.Bold)
        .fontColor(color)

      Text(title)
        .fontSize(13)
        .fontColor('#666666')
        .margin({ top: 4 })
    }
    .layoutWeight(1)
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(12)
    .alignItems(HorizontalAlign.Center)
  }
}

// Profile 页面
@Component
struct ProfilePage {
  @State userName: string = '';
  @State isPro: boolean = false;

  aboutToAppear(): void {
    this.userName = dataManager.userName || '求职者';
    this.isPro = dataManager.isPro;
  }

  build() {
    Column() {
      // 用户头像和信息
      Column() {
        Image($r('sys.symbol.person_crop_circle_fill'))
          .width(80)
          .height(80)
          .fillColor('#0088FF')

        Text(this.userName)
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#000000')
          .margin({ top: 12 })

        if (this.isPro) {
          Row({ space: 4 }) {
            Image($r('sys.symbol.crown_fill'))
              .width(14)
              .height(14)
              .fillColor('#FFD700')
            Text('Pro 会员')
              .fontSize(12)
              .fontColor('#FFD700')
          }
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .backgroundColor('#FFF8DC')
          .borderRadius(12)
          .margin({ top: 8 })
        }
      }
      .width('100%')
      .padding({ top: 40, bottom: 24 })
      .backgroundColor('#FFFFFF')

      // 菜单列表
      List() {
        ListItem() {
          this.MenuItem('简历管理', $r('sys.symbol.doc_text'))
        }

        ListItem() {
          this.MenuItem('订阅', $r('sys.symbol.crown'))
        }

        ListItem() {
          this.MenuItem('数据导入/导出', $r('sys.symbol.arrow_left_arrow_right'))
        }

        ListItem() {
          this.MenuItem('设置', $r('sys.symbol.gearshape'))
        }

        ListItem() {
          this.MenuItem('帮助与反馈', $r('sys.symbol.questionmark_circle'))
        }

        ListItem() {
          this.MenuItem('关于', $r('sys.symbol.info_circle'))
        }
      }
      .width('100%')
      .layoutWeight(1)
      .padding({ top: 12 })
      .backgroundColor('#F7F7F7')
      .divider({
        strokeWidth: 0.5,
        color: '#E5E5E5',
        startMargin: 56,
        endMargin: 16
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F7F7F7')
  }

  @Builder
  MenuItem(title: string, icon: Resource) {
    Row() {
      Image(icon)
        .width(22)
        .height(22)
        .fillColor('#666666')
        .margin({ right: 12 })

      Text(title)
        .fontSize(15)
        .fontColor('#000000')
        .layoutWeight(1)

      Image($r('sys.symbol.chevron_right'))
        .width(16)
        .height(16)
        .fillColor('#CCCCCC')
    }
    .width('100%')
    .height(50)
    .padding({ left: 16, right: 16 })
    .backgroundColor('#FFFFFF')
  }
}

// 新手引导弹窗
@Component
struct OnboardingOverlay {
  @Link isVisible: boolean;
  @State currentStep: number = 0;

  private steps: string[] = [
    '欢迎使用职派！\n你的智能求职助手',
    '记录求职进度\n管理面试安排',
    'AI助手随时帮你\n分析职位、优化简历',
    '数据分析\n让求职更有方向'
  ];

  build() {
    Column() {
      Blank()
        .layoutWeight(1)

      Column() {
        Text(this.steps[this.currentStep])
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor('#000000')
          .textAlign(TextAlign.Center)
          .margin({ bottom: 40 })

        Row({ space: 8 }) {
          ForEach([0, 1, 2, 3], (index: number) => {
            Circle()
              .width(this.currentStep === index ? 24 : 8)
              .height(8)
              .fill(this.currentStep === index ? '#0088FF' : '#CCCCCC')
          })
        }
        .margin({ bottom: 40 })

        Button(this.currentStep === 3 ? '开始使用' : '下一步')
          .width('80%')
          .height(50)
          .fontSize(16)
          .fontColor('#FFFFFF')
          .backgroundColor('#0088FF')
          .borderRadius(25)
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
      .padding(40)

      Blank()
        .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FFFFFF')
  }
}
