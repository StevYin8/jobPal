import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { Job, JobStatus, JobStatusUtil, Interview, InterviewStatus, InterviewResult } from '../../models/Job';
import { dataManager, JobStats } from '../../services/DataManager';
import { promptAction } from '@kit.ArkUI';

// 漏斗阶段数据模型
interface FunnelStageData {
  title: string;
  count: number;
  color: string;
}

@Entry
@Component
struct AnalyticsPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @Prop @Watch('onRefreshTriggerChange') refreshTrigger: number = 0;
  @State stats: JobStats | null = null;
  @State jobs: Job[] = [];
  @State allInterviews: Interview[] = [];
  @State trendTab: number = 0; // 0: 申请, 1: 面试
  @State showInterviewStats: boolean = false;
  @State showScoreInfo: boolean = false; // 显示评分规则说明
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


  aboutToAppear(): void {
    this.loadData();
  }

  onPageShow(): void {
    this.loadData();
  }

  onRefreshTriggerChange(): void {
    this.loadData();
  }

  loadData(): void {
    this.stats = dataManager.getJobStats();
    this.jobs = dataManager.getJobs();
    this.allInterviews = dataManager.getAllInterviews();
  }

  // 计算活跃度分数 (0-100) - 与iOS保持一致
  getActivityScore(): number {
    let score = 0;
    
    // 统计所有职位（不限时间）- 与iOS保持一致
    const totalJobs = this.jobs.length;
    
    // 新增投递 +10分/个 (最多计算5个)
    // 统计所有已申请的职位（状态不是wishlist的）
    const appliedJobs = this.jobs.filter(job => 
      job.status !== JobStatus.WISHLIST
    ).length;
    score += Math.min(appliedJobs, 5) * 10;
    
    // 收到回复 +10分/个 (最多计算3个)
    // 有面试记录的职位
    const repliedJobs = this.jobs.filter(job => 
      job.interviews && job.interviews.length > 0
    ).length;
    score += Math.min(repliedJobs, 3) * 10;
    
    // 完成面试 +20分/次 (最多计算3次)
    const completedInterviews = this.allInterviews.filter(i => 
      i.status === 'completed'
    ).length;
    score += Math.min(completedInterviews, 3) * 20;
    
    // 成功录用 +30分/个
    const offers = this.jobs.filter(job => 
      job.status === JobStatus.OFFER
    ).length;
    score += offers * 30;
    
    // 连续新增记录 +5分（如果有3个以上的职位）
    if (totalJobs >= 3) {
      score += 5;
    }
    
    // 无操作一周 -10分
    // 检查最近7天是否有新增职位或面试
    const sevenDaysAgo = new Date();
    sevenDaysAgo.setDate(sevenDaysAgo.getDate() - 7);
    
    const hasRecentJob = this.jobs.some(job => {
      const checkDate = job.createdAt;
      return checkDate && checkDate >= sevenDaysAgo;
    });
    
    const hasRecentInterview = this.allInterviews.some(i => 
      i.date >= sevenDaysAgo
    );
    
    if (!hasRecentJob && !hasRecentInterview && totalJobs > 0) {
      score -= 10;
    }
    
    // 确保分数在0-100之间
    return Math.max(0, Math.min(score, 100));
  }
  
  // 检查是否有连续新增记录（连续3天或以上有投递）
  hasConsecutiveApplies(): boolean {
    const now = new Date();
    let consecutiveDays = 0;
    let maxConsecutive = 0;
    
    for (let i = 0; i < 30; i++) {
      const checkDate = new Date(now.getTime() - i * 24 * 60 * 60 * 1000);
      const dayStart = new Date(checkDate.getFullYear(), checkDate.getMonth(), checkDate.getDate());
      const dayEnd = new Date(checkDate.getFullYear(), checkDate.getMonth(), checkDate.getDate() + 1);
      
      const hasActivity = this.jobs.some(job => {
        const appDate = job.applicationDate || job.createdAt;
        return appDate && appDate >= dayStart && appDate < dayEnd;
      });
      
      if (hasActivity) {
        consecutiveDays++;
        maxConsecutive = Math.max(maxConsecutive, consecutiveDays);
      } else {
        consecutiveDays = 0;
      }
    }
    
    return maxConsecutive >= 3;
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
    if (score >= 90) return '求职状态非常活跃，继续保持！';
    if (score >= 70) return '求职进展良好，再接再厉～';
    if (score >= 40) return '可以稍微加大投递量试试～';
    return '建议增加投递频率哦～';
  }

  // 过去7天投递数
  getWeeklyApplied(): number {
    const now = new Date();
    const weekAgo = new Date(now.getTime() - 7 * 24 * 60 * 60 * 1000);
    return this.jobs.filter(job => {
      const appDate = job.applicationDate;
      return appDate && appDate >= weekAgo;
    }).length;
  }

  // 过去7天面试数
  getWeeklyInterviews(): number {
    const now = new Date();
    const weekAgo = new Date(now.getTime() - 7 * 24 * 60 * 60 * 1000);
    return this.allInterviews.filter(i => i.date >= weekAgo).length;
  }

  // 过去7天完成的面试数
  getWeeklyCompletedInterviews(): number {
    const now = new Date();
    const weekAgo = new Date(now.getTime() - 7 * 24 * 60 * 60 * 1000);
    return this.allInterviews.filter(i => i.date >= weekAgo && i.status === 'completed').length;
  }

  // 判断是否有数据
  hasData(): boolean {
    return this.jobs.length > 0;
  }

  build() {
    Navigation() {
      if (this.hasData()) {
        Scroll() {
          Column() {
            // 模块1：求职活跃度评分
            this.ActivityScoreCard()

            // 模块2：过去7天统计
            this.WeeklySummaryCard()

            // 模块3：面试统计入口
            this.InterviewStatsEntry()

            // 模块4：求职漏斗
            this.ApplicationFunnel()

            // 模块5：趋势图
            this.TrendChart()

            // 模块6：求职洞察
            this.InsightsSection()

            // 模块7：下一步行动
            this.NextStepsSection()
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 12, bottom: 40 })
        }
        .width('100%')
        .height('100%')
        .backgroundColor(AppColors.BACKGROUND_SECONDARY)
      } else {
        // 空状态视图
        this.EmptyStateView()
      }
    }
    .title('求职分析')
    .titleMode(NavigationTitleMode.Full)
  }

  // 空状态视图 - 参考iOS实现
  @Builder
  EmptyStateView() {
    Column() {
      Blank()
        .layoutWeight(1)

      // 图标
      Column() {
        Text('📊')
          .fontSize(40)
      }
      .width(100)
      .height(100)
      .backgroundColor('#007AFF15')
      .borderRadius(50)
      .justifyContent(FlexAlign.Center)

      // 文字
      Text('暂无求职数据')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ top: 24 })

      Text('添加您的第一个求职记录，开始追踪求职进展')
        .fontSize(14)
        .fontColor(AppColors.TEXT_SECONDARY)
        .textAlign(TextAlign.Center)
        .margin({ top: 8 })
        .padding({ left: 40, right: 40 })

      // 添加职位按钮
      Button() {
        Row({ space: 8 }) {
          Text('➕')
            .fontSize(16)
          Text('添加职位')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
        }
        .justifyContent(FlexAlign.Center)
      }
      .width(200)
      .height(48)
      .backgroundColor('#007AFF')
      .borderRadius(12)
      .margin({ top: 32 })
      .onClick(() => {
        router.pushUrl({ url: 'pages/dashboard/AddJobPage' });
      })

      // 加载示例数据按钮
      Button() {
        Row({ space: 8 }) {
          Text('📄')
            .fontSize(16)
          Text('加载示例数据')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor('#007AFF')
        }
        .justifyContent(FlexAlign.Center)
      }
      .width(200)
      .height(48)
      .backgroundColor(AppColors.BACKGROUND_CARD)
      .borderRadius(12)
      .borderWidth(1)
      .borderColor('#007AFF')
      .margin({ top: 12 })
      .onClick(async () => {
        await dataManager.loadSampleData();
        this.loadData();
      })

      Blank()
        .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(AppColors.BACKGROUND_SECONDARY)
    .id(`analytics-content-${this.themeVersion}`) // 添加ID以强制响应主题变化
  }

  // 模块1：求职活跃度评分卡片
  @Builder
  ActivityScoreCard() {
    Row() {
      // 评分圆环
      Stack() {
        // 背景圆环
        Circle()
          .width(80)
          .height(80)
          .fill(Color.Transparent)
          .stroke('#E5E5E5')
          .strokeWidth(10)

        // 进度圆环 (使用Progress组件模拟)
        Progress({ value: this.getActivityScore(), total: 100, type: ProgressType.Ring })
          .width(80)
          .height(80)
          .color(this.getScoreColor())
          .backgroundColor('#E5E5E5')
          .style({ strokeWidth: 10 })

        // 评分数字
        Column() {
          Text(this.getActivityScore().toString())
            .fontSize(24)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.getScoreColor())

          Text('分')
            .fontSize(10)
            .fontColor(AppColors.TEXT_TERTIARY)
        }
      }
      .width(80)
      .height(80)

      // 评分信息
      Column() {
        Row({ space: 6 }) {
          Text('🔥')
            .fontSize(14)

          Text('求职活跃度')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.TEXT_PRIMARY)

          // 评分规则按钮
          Row() {
            Image($r('sys.symbol.info_circle'))
              .width(16)
              .height(16)
              .fillColor('#8E8E93')
          }
          .width(24)
          .height(24)
          .justifyContent(FlexAlign.Center)
          .onClick(() => {
            this.showScoreInfo = true;
          })
        }

        Text(this.getScoreDescription())
          .fontSize(13)
          .fontColor(AppColors.TEXT_SECONDARY)
          .margin({ top: 6 })
      }
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 16 })
      .layoutWeight(1)
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(16)
    .margin({ bottom: 12 })
    .bindSheet($$this.showScoreInfo, this.ScoreInfoSheet(), {
      height: '80%',
      showClose: false,
      dragBar: true
    })
  }

  // 模块2：过去7天统计
  @Builder
  WeeklySummaryCard() {
    Column() {
      // 标题
      Row({ space: 6 }) {
        Text('📅')
          .fontSize(14)
        Text('过去7天')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.TEXT_PRIMARY)
      }
      .width('100%')
      .margin({ bottom: 12 })

      // 三列统计
      Row() {
        // 投递
        Column() {
          Row({ space: 6 }) {
            Text('✈️')
              .fontSize(14)
            Text(this.getWeeklyApplied().toString())
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.TEXT_PRIMARY)
          }
          Text('投递')
            .fontSize(12)
            .fontColor(AppColors.TEXT_SECONDARY)
            .margin({ top: 4 })
        }
        .layoutWeight(1)

        // 收到面试
        Column() {
          Row({ space: 6 }) {
            Text('👥')
              .fontSize(14)
            Text(this.getWeeklyInterviews().toString())
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.TEXT_PRIMARY)
          }
          Text('收到面试')
            .fontSize(12)
            .fontColor(AppColors.TEXT_SECONDARY)
            .margin({ top: 4 })
        }
        .layoutWeight(1)

        // 完成面试
        Column() {
          Row({ space: 6 }) {
            Text('✅')
              .fontSize(14)
            Text(this.getWeeklyCompletedInterviews().toString())
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.TEXT_PRIMARY)
          }
          Text('完成面试')
            .fontSize(12)
            .fontColor(AppColors.TEXT_SECONDARY)
            .margin({ top: 4 })
        }
        .layoutWeight(1)
      }
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(16)
    .margin({ bottom: 12 })
  }

  // 模块3：面试统计入口
  @Builder
  InterviewStatsEntry() {
    Row() {
      // 图标
      Column() {
        Text('📊')
          .fontSize(22)
      }
      .width(50)
      .height(50)
      .backgroundColor('#007AFF20')
      .borderRadius(25)
      .justifyContent(FlexAlign.Center)

      // 文字
      Column() {
        Text('面试统计')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.TEXT_PRIMARY)

        Text('查看你在不同公司、岗位和轮次的面试表现')
          .fontSize(13)
          .fontColor(AppColors.TEXT_SECONDARY)
          .margin({ top: 4 })
      }
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 16 })
      .layoutWeight(1)

      // 箭头
      Text('>')
        .fontSize(16)
        .fontColor(AppColors.TEXT_TERTIARY)
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(16)
    .margin({ bottom: 12 })
    .onClick(() => {
      router.pushUrl({
        url: 'pages/analytics/InterviewStatsPage'
      }).then(() => {
        console.info('跳转面试统计页面成功');
      }).catch((err: Error) => {
        console.error('跳转面试统计页面失败:', JSON.stringify(err));
      });
    })
  }

  // 模块4：求职漏斗
  @Builder
  ApplicationFunnel() {
    Column() {
      // 标题
      Row({ space: 8 }) {
        Text('⬇️')
          .fontSize(18)
        Text('求职漏斗')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
      }
      .width('100%')
      .margin({ bottom: 16 })

      // 漏斗步骤
      ForEach(this.getFunnelData(), (stage: FunnelStageData, index: number) => {
        Column() {
          this.FunnelStep(stage.title, stage.count, stage.color, this.calculateWidthRatio(stage.count, this.getMaxFunnelCount()))
          if (index < 5) {
            this.FunnelArrow(this.calculateRate(stage.count, this.getFunnelCountAtIndex(index + 1)))
          }
        }
      }, (stage: FunnelStageData) => stage.title)
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(16)
    .margin({ bottom: 12 })
    .alignItems(HorizontalAlign.Center)
  }

  // 获取漏斗数据 - 完全复用iOS的逻辑
  getFunnelData(): FunnelStageData[] {
    // iOS逻辑：
    // 1. 意愿清单总数 = wishlistCount + appliedCount（曾经加入愿望清单的总数）
    // 2. 已投递总数 = 所有非wishlist状态的职位
    // 3. 有反馈 = 收到面试 + 收到拒绝
    // 4. 收到面试 = interviewingCount + offerCount + 有面试记录的rejectedCount
    // 5. 完成面试 = 有已完成面试的职位数
    // 6. 已录用 = offerCount

    const wishlistCount = this.stats?.byStatus.get(JobStatus.WISHLIST) ?? 0;
    const appliedCount = this.stats?.byStatus.get(JobStatus.APPLIED) ?? 0;
    const interviewingCount = this.stats?.byStatus.get(JobStatus.INTERVIEWING) ?? 0;
    const offerCount = this.stats?.byStatus.get(JobStatus.OFFER) ?? 0;
    const rejectedCount = this.stats?.byStatus.get(JobStatus.REJECTED) ?? 0;

    // 计算有面试记录的rejected职位数
    const interviewedRejectedCount = this.jobs.filter(job =>
      job.status === JobStatus.REJECTED && job.interviews.length > 0
    ).length;

    // 漏斗第1层：愿望清单总数（包括已转化的）= 所有职位
    const funnelWishlistTotal = wishlistCount + appliedCount + interviewingCount + offerCount + rejectedCount;

    // 漏斗第2层：已投递总数 = 所有非wishlist状态的职位
    const funnelAppliedTotal = appliedCount + interviewingCount + offerCount + rejectedCount;

    // 漏斗第3层：有反馈总数（收到面试 + 收到拒绝）
    const funnelFeedbackTotal = interviewingCount + offerCount + rejectedCount;

    // 漏斗第4层：收到面试（有至少一个面试记录的职位）
    const funnelGotInterviewTotal = interviewingCount + offerCount + interviewedRejectedCount;

    // 漏斗第5层：完成面试（有已完成面试的职位数）
    const funnelCompletedInterviewTotal = this.getCompletedInterviewJobs();

    // 漏斗第6层：已录用总数
    const funnelOfferTotal = offerCount;

    return [
      { title: '意愿清单', count: funnelWishlistTotal, color: '#007AFF' },
      { title: '已投递', count: funnelAppliedTotal, color: '#FF9500' },
      { title: '有反馈', count: funnelFeedbackTotal, color: '#5856D6' },
      { title: '收到面试', count: funnelGotInterviewTotal, color: '#AF52DE' },
      { title: '完成面试', count: funnelCompletedInterviewTotal, color: '#FF2D55' },
      { title: '已录用', count: funnelOfferTotal, color: '#34C759' }
    ];
  }

  // 计算宽度比例 - 参考iOS算法：在30%~100%范围内按比例映射
  calculateWidthRatio(count: number, maxCount: number): number {
    const minRatio = 0.30;  // 最小30%
    const maxRatio = 1.0;   // 最大100%
    const range = maxRatio - minRatio;  // 70%的可变范围

    // 如果数量为0或最大值为0，显示最小宽度
    if (count === 0 || maxCount === 0) {
      return minRatio;
    }

    // 计算实际比例 (0.0 ~ 1.0)
    const actualRatio = count / maxCount;

    // 映射到 30% ~ 100% 范围
    return minRatio + (actualRatio * range);
  }

  // 计算转化率
  calculateRate(fromCount: number, toCount: number): number {
    if (fromCount === 0) return 0;
    return (toCount / fromCount) * 100;
  }

  // 获取漏斗最大数量 - 使用所有阶段中的最大值
  getMaxFunnelCount(): number {
    const data = this.getFunnelData();
    let maxCount = 1;
    for (const stage of data) {
      if (stage.count > maxCount) {
        maxCount = stage.count;
      }
    }
    return maxCount;
  }

  // 获取指定索引的漏斗数量
  getFunnelCountAtIndex(index: number): number {
    const data = this.getFunnelData();
    if (index >= 0 && index < data.length) {
      return data[index].count;
    }
    return 0;
  }

  @Builder
  FunnelStep(title: string, count: number, color: string, widthRatio: number) {
    Row() {
      Text(title)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')

      Blank()

      Text(count.toString())
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')
    }
    .width((Math.max(widthRatio, 0.30) * 100).toString() + '%')
    .height(44)
    .padding({ left: 12, right: 12 })
    .linearGradient({
      direction: GradientDirection.Right,
      colors: [[color + 'CC', 0], [color + '99', 1]]
    })
    .borderRadius(8)
    .onClick(() => {
      // 根据漏斗阶段跳转到对应的职位列表
      this.navigateToJobList(title);
    })
  }

  // 根据漏斗阶段跳转到对应的职位列表
  navigateToJobList(stage: string): void {
    let filterStatus = '';
    switch (stage) {
      case '意愿清单':
        filterStatus = 'wishlist';
        break;
      case '已投递':
        filterStatus = 'applied';
        break;
      case '收到面试':
        filterStatus = 'interviewing';
        break;
      case '已录用':
        filterStatus = 'offer';
        break;
      default:
        // 其他阶段暂不跳转
        return;
    }
    
    // 跳转到首页并传递筛选参数
    router.pushUrl({
      url: 'pages/Index',
      params: { filterStatus: filterStatus }
    });
  }

  @Builder
  FunnelArrow(rate: number) {
    Column() {
      Text('↓')
        .fontSize(12)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppColors.TEXT_TERTIARY)

      Row({ space: 4 }) {
        if (rate >= 60) {
          Text('✓')
            .fontSize(10)
            .fontColor('#34C759')
        } else if (rate < 30 && rate > 0) {
          Text('!')
            .fontSize(10)
            .fontColor('#FF3B30')
        }

        Text(rate.toFixed(0) + '%')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(rate >= 60 ? '#34C759' : (rate >= 30 ? '#FF9500' : '#FF3B30'))
      }
      .padding({ left: 8, right: 8, top: 2, bottom: 2 })
      .backgroundColor(rate >= 60 ? '#34C75915' : (rate >= 30 ? '#FF950015' : '#FF3B3015'))
      .borderRadius(10)
      .visibility(rate > 0 ? Visibility.Visible : Visibility.Hidden)
    }
    .width('100%')
    .height(36)
    .justifyContent(FlexAlign.Center)
  }

  getJobsWithFeedback(): number {
    return this.jobs.filter(job =>
      job.status === JobStatus.INTERVIEWING ||
      job.status === JobStatus.OFFER ||
      job.status === JobStatus.REJECTED ||
      job.interviews.length > 0
    ).length;
  }

  getCompletedInterviewJobs(): number {
    return this.jobs.filter(job =>
      job.interviews.some(i => i.status === 'completed')
    ).length;
  }

  // 模块5：趋势图
  @Builder
  TrendChart() {
    Column() {
      // 标题和切换
      Row() {
        Row({ space: 8 }) {
          Text('📈')
            .fontSize(18)
          Text('趋势图')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.TEXT_PRIMARY)
        }

        Blank()

        // 切换按钮
        Row() {
          Text('申请')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.trendTab === 0 ? '#FFFFFF' : '#666666')
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .backgroundColor(this.trendTab === 0 ? '#007AFF' : Color.Transparent)
            .borderRadius(6)
            .onClick(() => { this.trendTab = 0; })

          Text('面试')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.trendTab === 1 ? '#FFFFFF' : '#666666')
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .backgroundColor(this.trendTab === 1 ? '#007AFF' : Color.Transparent)
            .borderRadius(6)
            .onClick(() => { this.trendTab = 1; })
        }
        .backgroundColor(AppColors.BACKGROUND_TERTIARY)
        .borderRadius(8)
      }
      .width('100%')
      .margin({ bottom: 16 })

      // 趋势图 - 使用柱状图显示数据变化
      Row({ space: 4 }) {
        ForEach(this.getWeekDays(), (day: string, index: number) => {
          Column() {
            // 柱状图
            Column()
              .width(8)
              .height(this.getDayHeight(index))
              .backgroundColor(this.hasDayData(index) ? (this.trendTab === 0 ? '#FF9500' : '#007AFF') : '#E0E0E0')
              .borderRadius(4)
            
            Text(day)
              .fontSize(10)
              .fontColor(AppColors.TEXT_TERTIARY)
              .margin({ top: 8 })
          }
          .layoutWeight(1)
          .justifyContent(FlexAlign.End)
          .height(120)
        })
      }
      .width('100%')
      .height(120)
      .alignItems(VerticalAlign.Bottom)

      // 统计摘要
      Row({ space: 16 }) {
        Column() {
          Text('本周总计')
            .fontSize(12)
            .fontColor(AppColors.TEXT_SECONDARY)
          Text((this.trendTab === 0 ? this.getWeeklyApplied() : this.getWeeklyInterviews()).toString())
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.trendTab === 0 ? '#FF9500' : '#007AFF')
        }
        .alignItems(HorizontalAlign.Start)

        Column() {
          Text('日均')
            .fontSize(12)
            .fontColor(AppColors.TEXT_SECONDARY)
          Text(((this.trendTab === 0 ? this.getWeeklyApplied() : this.getWeeklyInterviews()) / 7).toFixed(1))
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.TEXT_SECONDARY)
        }
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .margin({ top: 16 })
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(16)
    .margin({ bottom: 12 })
    .alignItems(HorizontalAlign.Start)
  }

  getWeekDays(): string[] {
    const days = ['周六', '周日', '周一', '周二', '周三', '周四', '周五'];
    const today = new Date().getDay();
    const result: string[] = [];
    for (let i = 6; i >= 0; i--) {
      const dayIndex = (today - i + 7) % 7;
      result.push(['周日', '周一', '周二', '周三', '周四', '周五', '周六'][dayIndex]);
    }
    return result;
  }

  // 获取过去7天每天的数据
  getWeeklyDataByDay(): number[] {
    const result: number[] = [];
    const now = new Date();

    for (let i = 6; i >= 0; i--) {
      const dayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate() - i);
      const dayEnd = new Date(now.getFullYear(), now.getMonth(), now.getDate() - i + 1);

      if (this.trendTab === 0) {
        // 申请数据：按applicationDate统计
        const count = this.jobs.filter(job => {
          const appDate = job.applicationDate;
          return appDate && appDate >= dayStart && appDate < dayEnd;
        }).length;
        result.push(count);
      } else {
        // 面试数据：按面试日期统计
        const count = this.allInterviews.filter(interview => {
          const interviewDate = interview.date;
          return interviewDate >= dayStart && interviewDate < dayEnd;
        }).length;
        result.push(count);
      }
    }
    return result;
  }

  getDayHeight(index: number): number {
    const weeklyData = this.getWeeklyDataByDay();
    const maxCount = Math.max(...weeklyData, 1);
    const count = weeklyData[index] || 0;

    const minHeight = 12;
    const maxHeight = 100;

    if (count === 0) return minHeight;
    
    // 确保即使是1个数据也能看到明显的高度
    const ratio = count / maxCount;
    return minHeight + ratio * (maxHeight - minHeight);
  }

  // 获取某天是否有数据（用于显示圆点）
  hasDayData(index: number): boolean {
    const weeklyData = this.getWeeklyDataByDay();
    return (weeklyData[index] || 0) > 0;
  }

  // 模块6：求职洞察
  @Builder
  InsightsSection() {
    Column() {
      // 标题
      Row({ space: 8 }) {
        Text('💡')
          .fontSize(18)
        Text('求职洞察')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
          .layoutWeight(1)

        // 查看更多按钮
        Text('查看详情 >')
          .fontSize(14)
          .fontColor('#007AFF')
          .onClick(() => {
            // 显示详细的洞察分析
            this.showDetailedInsights();
          })
      }
      .width('100%')
      .margin({ bottom: 16 })

      // 洞察卡片
      this.InsightCard(
        this.getInsightIcon(),
        this.getInsightTitle(),
        this.getInsightDescription(),
        this.getInsightColor()
      )
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(16)
    .margin({ bottom: 12 })
    .alignItems(HorizontalAlign.Start)
  }

  // 显示详细洞察（可以扩展为独立页面）
  showDetailedInsights(): void {
    promptAction.showToast({
      message: '详细洞察功能开发中',
      duration: 2000
    });
  }

  @Builder
  InsightCard(icon: string, title: string, desc: string, color: string) {
    Row() {
      // 图标
      Column() {
        Text(icon)
          .fontSize(18)
      }
      .width(40)
      .height(40)
      .backgroundColor(color + '20')
      .borderRadius(20)
      .justifyContent(FlexAlign.Center)

      // 内容
      Column() {
        Text(title)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.TEXT_PRIMARY)

        Text(desc)
          .fontSize(13)
          .fontColor(AppColors.TEXT_SECONDARY)
          .margin({ top: 4 })
      }
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 12 })
      .layoutWeight(1)
    }
    .width('100%')
    .padding(12)
    .backgroundColor(color + '10')
    .borderRadius(12)
  }

  getInsightIcon(): string {
    const weeklyApplied = this.getWeeklyApplied();
    if (weeklyApplied < 3) return '⏰';
    if ((this.stats?.interviewCount ?? 0) === 0) return '📝';
    return '🎉';
  }

  getInsightTitle(): string {
    const weeklyApplied = this.getWeeklyApplied();
    if (weeklyApplied < 3) return '本周投递量偏低';
    if ((this.stats?.interviewCount ?? 0) === 0) return '尚未收到面试';
    return '进展顺利';
  }

  getInsightDescription(): string {
    const weeklyApplied = this.getWeeklyApplied();
    if (weeklyApplied < 3) return '建议至少新增 3-5 个投递';
    if ((this.stats?.interviewCount ?? 0) === 0) return '优化简历，增加投递量试试';
    return '继续保持当前的求职节奏';
  }

  getInsightColor(): string {
    const weeklyApplied = this.getWeeklyApplied();
    if (weeklyApplied < 3) return '#FF9500';
    if ((this.stats?.interviewCount ?? 0) === 0) return '#007AFF';
    return '#34C759';
  }

  // 模块7：下一步行动
  @Builder
  NextStepsSection() {
    Column() {
      // 标题
      Row({ space: 8 }) {
        Text('➡️')
          .fontSize(18)
        Text('下一步行动')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
      }
      .width('100%')
      .margin({ bottom: 16 })

      // 行动项
      Row() {
        Column() {
          Text('➕')
            .fontSize(16)
        }
        .width(36)
        .height(36)
        .backgroundColor('#007AFF20')
        .borderRadius(18)
        .justifyContent(FlexAlign.Center)

        Text('新增投递')
          .fontSize(15)
          .fontColor(AppColors.TEXT_PRIMARY)
          .margin({ left: 12 })
          .layoutWeight(1)

        Text('>')
          .fontSize(16)
          .fontColor(AppColors.TEXT_TERTIARY)
      }
      .width('100%')
      .padding(12)
      .onClick(() => {
        router.pushUrl({ url: 'pages/dashboard/AddJobPage' });
      })
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
  }

  formatDate(date: Date): string {
    const now = new Date();
    const diff = now.getTime() - date.getTime();
    const days = Math.floor(diff / (1000 * 60 * 60 * 24));

    if (days === 0) return '今天';
    if (days === 1) return '昨天';
    if (days < 7) return `${days}天前`;

    return `${date.getMonth() + 1}/${date.getDate()}`;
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
          .fontColor('#007AFF')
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
