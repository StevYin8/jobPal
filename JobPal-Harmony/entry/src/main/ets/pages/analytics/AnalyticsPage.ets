import { router } from '@kit.ArkUI';
import { Job, JobStatus, JobStatusUtil, Interview } from '../../models/Job';
import { dataManager, JobStats } from '../../services/DataManager';

@Entry
@Component
struct AnalyticsPageEntry {
  @State stats: JobStats | null = null;
  @State jobs: Job[] = [];
  @State recentInterviews: Interview[] = [];
  @State selectedTab: number = 0;

  aboutToAppear(): void {
    this.loadData();
  }

  onPageShow(): void {
    this.loadData();
  }

  loadData(): void {
    this.stats = dataManager.getJobStats();
    this.jobs = dataManager.getJobs();
    this.recentInterviews = dataManager.getAllInterviews().slice(0, 10);
  }

  build() {
    Navigation() {
      Scroll() {
        Column() {
          // 概览卡片
          this.OverviewSection()

          // 状态分布
          this.StatusDistributionSection()

          // 面试统计
          this.InterviewStatsSection()

          // 近期活动
          this.RecentActivitySection()
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 40 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F7F7F7')
    }
    .title('数据分析')
    .titleMode(NavigationTitleMode.Full)
  }

  @Builder
  OverviewSection() {
    Column() {
      Text('求职概览')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor('#000000')
        .margin({ bottom: 16 })

      Row({ space: 12 }) {
        this.StatCard('投递总数', (this.stats?.total ?? 0).toString(), '#0088FF', $r('sys.symbol.paperplane_fill'))
        this.StatCard('面试数', (this.stats?.interviewCount ?? 0).toString(), '#5856D6', $r('sys.symbol.person_2'))
      }
      .width('100%')

      Row({ space: 12 }) {
        this.StatCard('录用数', (this.stats?.offerCount ?? 0).toString(), '#34C759', $r('sys.symbol.checkmark_seal_fill'))
        this.StatCard('面试率', `${(this.stats?.interviewRate ?? 0).toFixed(1)}%`, '#FF9500', $r('sys.symbol.chart_line_uptrend_xyaxis'))
      }
      .width('100%')
      .margin({ top: 12 })
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .margin({ bottom: 16 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  StatCard(title: string, value: string, color: string, icon: Resource) {
    Row() {
      Column() {
        Image(icon)
          .width(24)
          .height(24)
          .fillColor(color)
      }
      .width(48)
      .height(48)
      .backgroundColor(color + '20')
      .borderRadius(12)
      .justifyContent(FlexAlign.Center)
      .margin({ right: 12 })

      Column() {
        Text(value)
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor(color)

        Text(title)
          .fontSize(12)
          .fontColor('#666666')
          .margin({ top: 2 })
      }
      .alignItems(HorizontalAlign.Start)
    }
    .layoutWeight(1)
    .padding(12)
    .backgroundColor('#FAFAFA')
    .borderRadius(12)
  }

  @Builder
  StatusDistributionSection() {
    Column() {
      Text('状态分布')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor('#000000')
        .margin({ bottom: 16 })

      // 状态条形图
      ForEach(JobStatusUtil.getAllStatuses(), (status: JobStatus) => {
        this.StatusBar(status)
      })
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .margin({ bottom: 16 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  StatusBar(status: JobStatus) {
    Column() {
      Row() {
        Row({ space: 8 }) {
          Circle()
            .width(10)
            .height(10)
            .fill(JobStatusUtil.getColor(status))

          Text(JobStatusUtil.getDisplayName(status))
            .fontSize(14)
            .fontColor('#333333')
        }

        Blank()

        Text((this.stats?.byStatus.get(status) ?? 0).toString())
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor('#000000')
      }
      .width('100%')
      .margin({ bottom: 8 })

      // 进度条
      Row() {
        Row()
          .width(this.getStatusPercentage(status) + '%')
          .height(8)
          .backgroundColor(JobStatusUtil.getColor(status))
          .borderRadius(4)
      }
      .width('100%')
      .height(8)
      .backgroundColor('#F0F0F0')
      .borderRadius(4)
    }
    .width('100%')
    .margin({ bottom: 12 })
  }

  getStatusPercentage(status: JobStatus): number {
    const total = this.stats?.total ?? 0;
    if (total === 0) return 0;
    const count = this.stats?.byStatus.get(status) ?? 0;
    return (count / total) * 100;
  }

  @Builder
  InterviewStatsSection() {
    Column() {
      Text('面试统计')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor('#000000')
        .margin({ bottom: 16 })

      Row({ space: 16 }) {
        // 今日面试
        Column() {
          Text(dataManager.getTodayInterviews().length.toString())
            .fontSize(32)
            .fontWeight(FontWeight.Bold)
            .fontColor('#007AFF')

          Text('今日面试')
            .fontSize(12)
            .fontColor('#666666')
            .margin({ top: 4 })
        }
        .layoutWeight(1)
        .padding(16)
        .backgroundColor('#F0F8FF')
        .borderRadius(12)

        // 即将面试
        Column() {
          Text(dataManager.getUpcomingInterviews().length.toString())
            .fontSize(32)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FF9500')

          Text('即将面试')
            .fontSize(12)
            .fontColor('#666666')
            .margin({ top: 4 })
        }
        .layoutWeight(1)
        .padding(16)
        .backgroundColor('#FFF8F0')
        .borderRadius(12)
      }
      .width('100%')

      // 面试成功率
      if (this.recentInterviews.length > 0) {
        Row() {
          Text('面试通过率')
            .fontSize(14)
            .fontColor('#666666')

          Blank()

          Text(`${this.getInterviewSuccessRate().toFixed(1)}%`)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor('#34C759')
        }
        .width('100%')
        .margin({ top: 16 })
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .margin({ bottom: 16 })
    .alignItems(HorizontalAlign.Start)
  }

  getInterviewSuccessRate(): number {
    const completed = this.recentInterviews.filter(i => i.result === 'success' || i.result === 'failure');
    if (completed.length === 0) return 0;
    const success = completed.filter(i => i.result === 'success').length;
    return (success / completed.length) * 100;
  }

  @Builder
  RecentActivitySection() {
    Column() {
      Row() {
        Text('近期活动')
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor('#000000')

        Blank()

        Text('查看全部')
          .fontSize(13)
          .fontColor('#0088FF')
      }
      .width('100%')
      .margin({ bottom: 16 })

      if (this.jobs.length === 0) {
        Column() {
          Text('暂无活动记录')
            .fontSize(14)
            .fontColor('#999999')
        }
        .width('100%')
        .height(80)
        .justifyContent(FlexAlign.Center)
      } else {
        ForEach(this.jobs.slice(0, 5), (job: Job) => {
          this.ActivityItem(job)
        }, (job: Job) => job.id)
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  ActivityItem(job: Job) {
    Row() {
      // 状态点
      Circle()
        .width(10)
        .height(10)
        .fill(JobStatusUtil.getColor(job.status))
        .margin({ right: 12, top: 6 })

      Column() {
        Text(job.companyName)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#000000')

        Text(job.position)
          .fontSize(13)
          .fontColor('#666666')
          .margin({ top: 2 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Text(this.formatDate(job.createdAt))
        .fontSize(12)
        .fontColor('#999999')
    }
    .width('100%')
    .padding({ top: 12, bottom: 12 })
    .border({
      width: { bottom: 0.5 },
      color: '#F0F0F0'
    })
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
