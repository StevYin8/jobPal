import { router } from '@kit.ArkUI';
import { Job, JobStatus, JobStatusUtil, Interview } from '../../models/Job';
import { dataManager, JobStats } from '../../services/DataManager';

@Entry
@Component
struct AnalyticsPageEntry {
  @State stats: JobStats | null = null;
  @State jobs: Job[] = [];
  @State allInterviews: Interview[] = [];
  @State trendTab: number = 0; // 0: 申请, 1: 面试
  @State showInterviewStats: boolean = false;

  aboutToAppear(): void {
    this.loadData();
  }

  onPageShow(): void {
    this.loadData();
  }

  loadData(): void {
    this.stats = dataManager.getJobStats();
    this.jobs = dataManager.getJobs();
    this.allInterviews = dataManager.getAllInterviews();
  }

  // 计算活跃度分数 (0-100)
  getActivityScore(): number {
    let score = 30; // 基础分
    const stats = this.stats;
    if (!stats) return score;

    // 30天内投递 +10分/个 (最多+30)
    score += Math.min(stats.total * 10, 30);
    // 有面试 +20分
    if (stats.interviewCount > 0) score += 20;
    // 有录用 +30分
    if (stats.offerCount > 0) score += 30;

    return Math.min(score, 100);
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

  build() {
    Navigation() {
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
      .backgroundColor('#F7F7F7')
    }
    .title('求职分析')
    .titleMode(NavigationTitleMode.Full)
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
            .fontColor('#999999')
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
            .fontColor('#000000')

          Text('ⓘ')
            .fontSize(14)
            .fontColor('#999999')
        }

        Text(this.getScoreDescription())
          .fontSize(13)
          .fontColor('#666666')
          .margin({ top: 6 })
      }
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 16 })
      .layoutWeight(1)
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .margin({ bottom: 12 })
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
          .fontColor('#000000')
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
              .fontColor('#000000')
          }
          Text('投递')
            .fontSize(12)
            .fontColor('#666666')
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
              .fontColor('#000000')
          }
          Text('收到面试')
            .fontSize(12)
            .fontColor('#666666')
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
              .fontColor('#000000')
          }
          Text('完成面试')
            .fontSize(12)
            .fontColor('#666666')
            .margin({ top: 4 })
        }
        .layoutWeight(1)
      }
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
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
          .fontColor('#000000')

        Text('查看你在不同公司、岗位和轮次的面试表现')
          .fontSize(13)
          .fontColor('#666666')
          .margin({ top: 4 })
      }
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 16 })
      .layoutWeight(1)

      // 箭头
      Text('>')
        .fontSize(16)
        .fontColor('#CCCCCC')
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .margin({ bottom: 12 })
    .onClick(() => {
      // TODO: 跳转到面试统计详情页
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
          .fontColor('#000000')
      }
      .width('100%')
      .margin({ bottom: 16 })

      // 漏斗步骤
      this.FunnelStep('意愿清单', this.stats?.byStatus.get(JobStatus.WISHLIST) ?? 0, '#007AFF', 1.0)
      this.FunnelArrow(this.getFunnelRate(JobStatus.WISHLIST, JobStatus.APPLIED))
      this.FunnelStep('已申请', this.stats?.byStatus.get(JobStatus.APPLIED) ?? 0, '#FF9500', 0.85)
      this.FunnelArrow(this.getFunnelRate(JobStatus.APPLIED, JobStatus.INTERVIEWING))
      this.FunnelStep('有反馈', this.getJobsWithFeedback(), '#5856D6', 0.70)
      this.FunnelArrow(50)
      this.FunnelStep('收到面试', this.stats?.byStatus.get(JobStatus.INTERVIEWING) ?? 0, '#AF52DE', 0.55)
      this.FunnelArrow(this.getFunnelRate(JobStatus.INTERVIEWING, JobStatus.OFFER))
      this.FunnelStep('完成面试', this.getCompletedInterviewJobs(), '#FF2D55', 0.40)
      this.FunnelArrow(0)
      this.FunnelStep('已录用', this.stats?.byStatus.get(JobStatus.OFFER) ?? 0, '#34C759', 0.30)
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .margin({ bottom: 12 })
    .alignItems(HorizontalAlign.Start)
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
    .width((widthRatio * 100).toString() + '%')
    .height(44)
    .padding({ left: 12, right: 12 })
    .backgroundColor(color)
    .borderRadius(8)
    .alignSelf(ItemAlign.Center)
  }

  @Builder
  FunnelArrow(rate: number) {
    Column() {
      Text('↓')
        .fontSize(12)
        .fontColor('#CCCCCC')

      if (rate > 0) {
        Text(rate.toFixed(0) + '%')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(rate >= 60 ? '#34C759' : (rate >= 30 ? '#FF9500' : '#FF3B30'))
          .padding({ left: 8, right: 8, top: 2, bottom: 2 })
          .backgroundColor(rate >= 60 ? '#34C75920' : (rate >= 30 ? '#FF950020' : '#FF3B3020'))
          .borderRadius(10)
      }
    }
    .width('100%')
    .height(36)
    .justifyContent(FlexAlign.Center)
  }

  getFunnelRate(from: JobStatus, to: JobStatus): number {
    const fromCount = this.stats?.byStatus.get(from) ?? 0;
    const toCount = this.stats?.byStatus.get(to) ?? 0;
    if (fromCount === 0) return 0;
    return (toCount / fromCount) * 100;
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
            .fontColor('#000000')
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
        .backgroundColor('#F0F0F0')
        .borderRadius(8)
      }
      .width('100%')
      .margin({ bottom: 16 })

      // 简化的趋势显示（用条形代替折线图）
      Row() {
        ForEach(this.getWeekDays(), (day: string, index: number) => {
          Column() {
            // 条形
            Column()
              .width(20)
              .height(this.getDayHeight(index))
              .backgroundColor(this.trendTab === 0 ? '#FF9500' : '#007AFF')
              .borderRadius(4)

            Text(day)
              .fontSize(10)
              .fontColor('#999999')
              .margin({ top: 8 })
          }
          .layoutWeight(1)
          .justifyContent(FlexAlign.End)
          .height(120)
        })
      }
      .width('100%')
      .height(120)

      // 统计摘要
      Row({ space: 16 }) {
        Column() {
          Text('本周总计')
            .fontSize(12)
            .fontColor('#666666')
          Text((this.trendTab === 0 ? this.getWeeklyApplied() : this.getWeeklyInterviews()).toString())
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.trendTab === 0 ? '#FF9500' : '#007AFF')
        }
        .alignItems(HorizontalAlign.Start)

        Column() {
          Text('日均')
            .fontSize(12)
            .fontColor('#666666')
          Text(((this.trendTab === 0 ? this.getWeeklyApplied() : this.getWeeklyInterviews()) / 7).toFixed(0))
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor('#666666')
        }
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .margin({ top: 16 })
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .margin({ bottom: 12 })
    .alignItems(HorizontalAlign.Start)
  }

  getWeekDays(): string[] {
    const days = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
    const today = new Date().getDay();
    const result: string[] = [];
    for (let i = 6; i >= 0; i--) {
      result.push(days[(today - i + 7) % 7]);
    }
    return result;
  }

  getDayHeight(index: number): number {
    // 简化实现：返回随机高度用于演示
    const baseHeight = 20;
    const data = this.trendTab === 0 ? this.getWeeklyApplied() : this.getWeeklyInterviews();
    if (data === 0) return baseHeight;
    return baseHeight + (index % 3) * 20;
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
          .fontColor('#000000')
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
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .margin({ bottom: 12 })
    .alignItems(HorizontalAlign.Start)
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
          .fontColor('#000000')

        Text(desc)
          .fontSize(13)
          .fontColor('#666666')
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
          .fontColor('#000000')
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
          .fontColor('#000000')
          .margin({ left: 12 })
          .layoutWeight(1)

        Text('>')
          .fontSize(16)
          .fontColor('#CCCCCC')
      }
      .width('100%')
      .padding(12)
      .onClick(() => {
        router.pushUrl({ url: 'pages/dashboard/AddJobPage' });
      })
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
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
}
