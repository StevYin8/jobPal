import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { Job, JobStatus, Interview, InterviewStatus, InterviewResult, InterviewType, InterviewTypeUtil, InterviewResultUtil } from '../../models/Job';
import { dataManager } from '../../services/DataManager';

// 面试统计数据模型
interface InterviewStats {
  totalInterviews: number;
  passCount: number;
  failCount: number;
  passRate: number;
  recentInterview: Interview | null;
  typeStats: TypeStat[];
  companyStats: CompanyStat[];
  jobTitleStats: JobTitleStat[];
  stageStats: StageStat[];
  monthlyStats: MonthStat[];
}

interface TypeStat {
  type: string;
  count: number;
}

interface CompanyStat {
  company: string;
  interviewCount: number;
  passCount: number;
  hasOffer: boolean;
}

interface JobTitleStat {
  jobTitle: string;
  interviewCount: number;
  passCount: number;
}

interface StageStat {
  stage: string;
  totalCount: number;
  passCount: number;
  order: number;
}

interface MonthStat {
  month: number;
  year: number;
  interviewCount: number;
  passCount: number;
}

@Entry
@Component
struct InterviewStatsPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @State stats: InterviewStats | null = null;
  @State showAllCompanies: boolean = false;
  @State showAllJobTitles: boolean = false;
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


  aboutToAppear(): void {
    this.calculateStats();
  }

  onPageShow(): void {
    this.calculateStats();
  }

  calculateStats(): void {
    const jobs = dataManager.getJobs().filter(j => !j.isArchived);
    const interviews = dataManager.getAllInterviews();

    // 总面试次数
    const totalInterviews = interviews.length;

    // 通过次数
    const passCount = interviews.filter(i => i.result === InterviewResult.SUCCESS).length;

    // 失败次数
    const failCount = interviews.filter(i => i.result === InterviewResult.FAILURE).length;

    // 通过率
    const completedInterviews = interviews.filter(i =>
      i.result === InterviewResult.SUCCESS || i.result === InterviewResult.FAILURE
    );
    const passRate = completedInterviews.length === 0 ? 0 : (passCount / completedInterviews.length) * 100;

    // 最近一次面试
    const sortedInterviews = [...interviews].sort((a, b) => b.date.getTime() - a.date.getTime());
    const recentInterview = sortedInterviews.length > 0 ? sortedInterviews[0] : null;

    // 按类型统计
    const typeMap = new Map<string, number>();
    interviews.forEach(interview => {
      const typeName = InterviewTypeUtil.getDisplayName(interview.type);
      typeMap.set(typeName, (typeMap.get(typeName) ?? 0) + 1);
    });
    const typeStats: TypeStat[] = [];
    typeMap.forEach((count, type) => {
      typeStats.push({ type, count });
    });
    typeStats.sort((a, b) => b.count - a.count);

    // 按公司统计
    const companyMap = new Map<string, CompanyStat>();
    interviews.forEach(interview => {
      const company = interview.companyName;
      if (!companyMap.has(company)) {
        companyMap.set(company, { company, interviewCount: 0, passCount: 0, hasOffer: false });
      }
      const stat = companyMap.get(company)!;
      stat.interviewCount += 1;
      if (interview.result === InterviewResult.SUCCESS) {
        stat.passCount += 1;
      }
    });
    // 检查是否有录用
    jobs.filter(j => j.status === JobStatus.OFFER).forEach(job => {
      if (companyMap.has(job.companyName)) {
        companyMap.get(job.companyName)!.hasOffer = true;
      }
    });
    const companyStats: CompanyStat[] = [];
    companyMap.forEach(stat => companyStats.push(stat));
    companyStats.sort((a, b) => b.interviewCount - a.interviewCount);

    // 按岗位统计
    const jobTitleMap = new Map<string, JobTitleStat>();
    interviews.forEach(interview => {
      const title = interview.jobTitle;
      if (!jobTitleMap.has(title)) {
        jobTitleMap.set(title, { jobTitle: title, interviewCount: 0, passCount: 0 });
      }
      const stat = jobTitleMap.get(title)!;
      stat.interviewCount += 1;
      if (interview.result === InterviewResult.SUCCESS) {
        stat.passCount += 1;
      }
    });
    const jobTitleStats: JobTitleStat[] = [];
    jobTitleMap.forEach(stat => jobTitleStats.push(stat));
    jobTitleStats.sort((a, b) => b.interviewCount - a.interviewCount);

    // 面试轮次统计
    const stageNames = ['一面', '二面', '三面', '四面', '五面'];
    const stageMap = new Map<string, StageStat>();

    // 按职位分组面试记录
    const interviewsByJob = new Map<string, Interview[]>();
    interviews.forEach(interview => {
      const jobId = interview.jobId;
      if (!interviewsByJob.has(jobId)) {
        interviewsByJob.set(jobId, []);
      }
      interviewsByJob.get(jobId)!.push(interview);
    });

    // 对每个职位的面试按日期排序，并分配轮次
    interviewsByJob.forEach(jobInterviews => {
      const sorted = [...jobInterviews].sort((a, b) => a.date.getTime() - b.date.getTime());
      sorted.forEach((interview, index) => {
        const stageName = index < stageNames.length ? stageNames[index] : `第${index + 1}面`;
        if (!stageMap.has(stageName)) {
          stageMap.set(stageName, { stage: stageName, totalCount: 0, passCount: 0, order: index });
        }
        const stat = stageMap.get(stageName)!;
        stat.totalCount += 1;
        if (interview.result === InterviewResult.SUCCESS) {
          stat.passCount += 1;
        }
      });
    });
    const stageStats: StageStat[] = [];
    stageMap.forEach(stat => stageStats.push(stat));
    stageStats.sort((a, b) => a.order - b.order);

    // 按月份统计趋势（最近6个月）
    const monthlyStats: MonthStat[] = [];
    const now = new Date();
    for (let i = 5; i >= 0; i--) {
      const monthDate = new Date(now.getFullYear(), now.getMonth() - i, 1);
      const month = monthDate.getMonth() + 1;
      const year = monthDate.getFullYear();

      const monthInterviews = interviews.filter(interview => {
        const interviewMonth = interview.date.getMonth() + 1;
        const interviewYear = interview.date.getFullYear();
        return interviewMonth === month && interviewYear === year;
      });

      const monthPassCount = monthInterviews.filter(i => i.result === InterviewResult.SUCCESS).length;

      monthlyStats.push({
        month,
        year,
        interviewCount: monthInterviews.length,
        passCount: monthPassCount
      });
    }

    this.stats = {
      totalInterviews,
      passCount,
      failCount,
      passRate,
      recentInterview,
      typeStats,
      companyStats,
      jobTitleStats,
      stageStats,
      monthlyStats
    };
  }

  build() {
    Navigation() {
      Scroll() {
        Column() {
          if (this.stats && this.stats.totalInterviews > 0) {
            // 模块1：面试概览
            this.SummaryCard()

            // 模块2：面试类型统计
            this.TypeStatsCard()

            // 模块3：按公司统计
            this.CompanyStatsCard()

            // 模块4：按岗位统计
            this.JobTitleStatsCard()

            // 模块5：面试轮次表现
            this.StagePerformanceCard()

            // 模块6：时间趋势分析
            this.TrendCard()
          } else {
            // 空状态
            this.EmptyState()
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 40 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.BACKGROUND_SECONDARY)
    }
    .title('面试统计')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  // 模块1：面试概览
  @Builder
  SummaryCard() {
    Column() {
      Row({ space: 8 }) {
        Text('📊')
          .fontSize(18)
        Text('面试概览')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
      }
      .width('100%')
      .margin({ bottom: 16 })

      // 统计数据
      Row() {
        this.StatItem(this.stats?.totalInterviews.toString() ?? '0', '总面试', '#007AFF')
        this.StatItem(this.stats?.passCount.toString() ?? '0', '已通过', '#34C759')
        this.StatItem((this.stats?.passRate ?? 0).toFixed(0) + '%', '通过率', '#FF9500')
        this.StatItem(this.stats?.failCount.toString() ?? '0', '未通过', '#FF3B30')
      }
      .width('100%')

      // 最近一次面试
      if (this.stats?.recentInterview) {
        Divider()
          .color(AppColors.SEPARATOR)
          .margin({ top: 16, bottom: 12 })

        Row({ space: 8 }) {
          Text('🕐')
            .fontSize(14)
          Text('最近面试')
            .fontSize(14)
            .fontColor(AppColors.TEXT_SECONDARY)

          Blank()

          Text(`${this.formatDate(this.stats.recentInterview.date)} - ${this.stats.recentInterview.companyName}`)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.TEXT_PRIMARY)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(16)
    .margin({ bottom: 12 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  StatItem(value: string, label: string, color: string) {
    Column() {
      Text(value)
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor(color)

      Text(label)
        .fontSize(11)
        .fontColor(AppColors.TEXT_SECONDARY)
        .margin({ top: 4 })
    }
    .layoutWeight(1)
  }

  // 模块2：面试类型统计
  @Builder
  TypeStatsCard() {
    Column() {
      Row({ space: 8 }) {
        Text('📋')
          .fontSize(18)
        Text('面试类型')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
      }
      .width('100%')
      .margin({ bottom: 16 })

      if (this.stats?.typeStats && this.stats.typeStats.length > 0) {
        ForEach(this.stats.typeStats.slice(0, 6), (typeStat: TypeStat, index: number) => {
          this.TypeBarItem(typeStat, this.stats?.typeStats[0].count ?? 1, this.getTypeColor(index))
        }, (typeStat: TypeStat) => typeStat.type)
      } else {
        Text('暂无数据')
          .fontSize(14)
          .fontColor(AppColors.TEXT_TERTIARY)
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: 20, bottom: 20 })
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(16)
    .margin({ bottom: 12 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  TypeBarItem(typeStat: TypeStat, maxCount: number, color: string) {
    Row({ space: 12 }) {
      Text(typeStat.type)
        .fontSize(14)
        .fontColor(AppColors.TEXT_PRIMARY)
        .width(80)

      Stack({ alignContent: Alignment.Start }) {
        Row()
          .width('100%')
          .height(24)
          .backgroundColor(AppColors.BACKGROUND_TERTIARY)
          .borderRadius(4)

        Row()
          .width(((typeStat.count / Math.max(maxCount, 1)) * 100).toString() + '%')
          .height(24)
          .backgroundColor(color)
          .borderRadius(4)
      }
      .layoutWeight(1)
      .height(24)

      Text(typeStat.count.toString())
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(color)
        .width(30)
        .textAlign(TextAlign.End)
    }
    .width('100%')
    .margin({ bottom: 12 })
  }

  getTypeColor(index: number): string {
    const colors = ['#007AFF', '#FF9500', '#34C759', '#AF52DE', '#FF3B30', '#5856D6'];
    return colors[index % colors.length];
  }

  // 模块3：按公司统计
  @Builder
  CompanyStatsCard() {
    Column() {
      Row({ space: 8 }) {
        Text('🏢')
          .fontSize(18)
        Text('按公司统计')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
      }
      .width('100%')
      .margin({ bottom: 16 })

      if (this.stats?.companyStats && this.stats.companyStats.length > 0) {
        Column() {
          ForEach(this.getDisplayCompanyStats(), (stat: CompanyStat, index: number) => {
            Column() {
              this.CompanyStatRow(stat)
              if (index < this.getDisplayCompanyStats().length - 1) {
                Divider()
                  .color(AppColors.SEPARATOR)
                  .margin({ left: 16 })
              }
            }
          }, (stat: CompanyStat) => stat.company)
        }
        .backgroundColor('#F8F8F8')
        .borderRadius(10)

        if (this.stats.companyStats.length > 5) {
          Row() {
            Blank()
            Text(this.showAllCompanies ? '收起' : '显示更多')
              .fontSize(14)
              .fontColor('#007AFF')
            Text(this.showAllCompanies ? '↑' : '↓')
              .fontSize(12)
              .fontColor('#007AFF')
              .margin({ left: 4 })
            Blank()
          }
          .width('100%')
          .margin({ top: 12 })
          .onClick(() => {
            this.showAllCompanies = !this.showAllCompanies;
          })
        }
      } else {
        Text('暂无数据')
          .fontSize(14)
          .fontColor(AppColors.TEXT_TERTIARY)
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: 20, bottom: 20 })
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(16)
    .margin({ bottom: 12 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  CompanyStatRow(stat: CompanyStat) {
    Row() {
      Column() {
        Text(stat.company)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.TEXT_PRIMARY)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Row({ space: 8 }) {
          Text(`${stat.interviewCount} 次面试`)
            .fontSize(12)
            .fontColor(AppColors.TEXT_SECONDARY)

          if (stat.hasOffer) {
            Row({ space: 2 }) {
              Text('✓')
                .fontSize(10)
                .fontColor('#34C759')
              Text('已录用')
                .fontSize(11)
                .fontColor('#34C759')
            }
          }
        }
        .margin({ top: 4 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Text(this.getPassRate(stat.passCount, stat.interviewCount).toFixed(0) + '%')
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.getPassRate(stat.passCount, stat.interviewCount) >= 50 ? '#34C759' : '#FF9500')
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
  }

  // 获取显示的公司统计数据
  getDisplayCompanyStats(): CompanyStat[] {
    if (!this.stats?.companyStats) return [];
    return this.showAllCompanies ?
      this.stats.companyStats : this.stats.companyStats.slice(0, 5);
  }

  // 获取显示的岗位统计数据
  getDisplayJobTitleStats(): JobTitleStat[] {
    if (!this.stats?.jobTitleStats) return [];
    return this.showAllJobTitles ?
      this.stats.jobTitleStats : this.stats.jobTitleStats.slice(0, 5);
  }

  getPassRate(passCount: number, totalCount: number): number {
    if (totalCount === 0) return 0;
    return (passCount / totalCount) * 100;
  }

  // 模块4：按岗位统计
  @Builder
  JobTitleStatsCard() {
    Column() {
      Row({ space: 8 }) {
        Text('💼')
          .fontSize(18)
        Text('按岗位统计')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
      }
      .width('100%')
      .margin({ bottom: 16 })

      if (this.stats?.jobTitleStats && this.stats.jobTitleStats.length > 0) {
        Column() {
          ForEach(this.getDisplayJobTitleStats(), (stat: JobTitleStat, index: number) => {
            Column() {
              this.JobTitleStatRow(stat)
              if (index < this.getDisplayJobTitleStats().length - 1) {
                Divider()
                  .color(AppColors.SEPARATOR)
                  .margin({ left: 16 })
              }
            }
          }, (stat: JobTitleStat) => stat.jobTitle)
        }
        .backgroundColor('#F8F8F8')
        .borderRadius(10)

        if (this.stats.jobTitleStats.length > 5) {
          Row() {
            Blank()
            Text(this.showAllJobTitles ? '收起' : '显示更多')
              .fontSize(14)
              .fontColor('#007AFF')
            Text(this.showAllJobTitles ? '↑' : '↓')
              .fontSize(12)
              .fontColor('#007AFF')
              .margin({ left: 4 })
            Blank()
          }
          .width('100%')
          .margin({ top: 12 })
          .onClick(() => {
            this.showAllJobTitles = !this.showAllJobTitles;
          })
        }
      } else {
        Text('暂无数据')
          .fontSize(14)
          .fontColor(AppColors.TEXT_TERTIARY)
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: 20, bottom: 20 })
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(16)
    .margin({ bottom: 12 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  JobTitleStatRow(stat: JobTitleStat) {
    Row() {
      Column() {
        Text(stat.jobTitle)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.TEXT_PRIMARY)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Text(`${stat.interviewCount} 次面试 / ${stat.passCount} 次通过`)
          .fontSize(12)
          .fontColor(AppColors.TEXT_SECONDARY)
          .margin({ top: 4 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Text(this.getPassRate(stat.passCount, stat.interviewCount).toFixed(0) + '%')
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.getPassRate(stat.passCount, stat.interviewCount) >= 50 ? '#34C759' : '#FF9500')
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
  }

  // 模块5：面试轮次表现
  @Builder
  StagePerformanceCard() {
    Column() {
      Row({ space: 8 }) {
        Text('📈')
          .fontSize(18)
        Text('面试轮次表现')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
      }
      .width('100%')
      .margin({ bottom: 16 })

      if (this.stats?.stageStats && this.stats.stageStats.length > 0) {
        ForEach(this.stats.stageStats, (stat: StageStat) => {
          this.StageBarItem(stat)
        }, (stat: StageStat) => stat.stage)
      } else {
        Text('暂无数据')
          .fontSize(14)
          .fontColor(AppColors.TEXT_TERTIARY)
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: 20, bottom: 20 })
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(16)
    .margin({ bottom: 12 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  StageBarItem(stat: StageStat) {
    Column() {
      Row() {
        Text(stat.stage)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.TEXT_PRIMARY)

        Blank()

        Text(this.getPassRate(stat.passCount, stat.totalCount).toFixed(0) + '%')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.getStageColor(stat))

        Text(`(${stat.passCount}/${stat.totalCount})`)
          .fontSize(12)
          .fontColor(AppColors.TEXT_SECONDARY)
          .margin({ left: 8 })
      }
      .width('100%')

      Stack({ alignContent: Alignment.Start }) {
        Row()
          .width('100%')
          .height(8)
          .backgroundColor(AppColors.BACKGROUND_TERTIARY)
          .borderRadius(4)

        Row()
          .width((this.getPassRate(stat.passCount, stat.totalCount)).toString() + '%')
          .height(8)
          .backgroundColor(this.getStageColor(stat))
          .borderRadius(4)
      }
      .width('100%')
      .height(8)
      .margin({ top: 6 })
    }
    .width('100%')
    .margin({ bottom: 12 })
  }

  getStageColor(stat: StageStat): string {
    const rate = this.getPassRate(stat.passCount, stat.totalCount);
    if (rate >= 60) return '#34C759';
    if (rate >= 30) return '#FF9500';
    return '#FF3B30';
  }

  // 模块6：时间趋势分析
  @Builder
  TrendCard() {
    Column() {
      Row({ space: 8 }) {
        Text('📅')
          .fontSize(18)
        Text('趋势分析')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
      }
      .width('100%')
      .margin({ bottom: 16 })

      if (this.stats?.monthlyStats && this.stats.monthlyStats.some(m => m.interviewCount > 0)) {
        // 图例
        Row({ space: 16 }) {
          Row({ space: 4 }) {
            Circle()
              .width(8)
              .height(8)
              .fill('#007AFF')
            Text('面试')
              .fontSize(12)
              .fontColor(AppColors.TEXT_SECONDARY)
          }

          Row({ space: 4 }) {
            Circle()
              .width(8)
              .height(8)
              .fill('#34C759')
            Text('通过')
              .fontSize(12)
              .fontColor(AppColors.TEXT_SECONDARY)
          }
        }
        .width('100%')
        .margin({ bottom: 12 })

        // 柱状图
        Row() {
          ForEach(this.stats.monthlyStats, (monthStat: MonthStat) => {
            Column() {
              // 数值
              if (monthStat.interviewCount > 0) {
                Text(monthStat.interviewCount.toString())
                  .fontSize(10)
                  .fontColor('#007AFF')
              }

              // 柱状图
              Stack({ alignContent: Alignment.Bottom }) {
                Row()
                  .width(36)
                  .height(this.getBarHeight(monthStat.interviewCount))
                  .backgroundColor('#007AFF30')
                  .borderRadius(4)

                Row()
                  .width(36)
                  .height(this.getBarHeight(monthStat.passCount))
                  .backgroundColor('#34C759')
                  .borderRadius(4)
              }
              .height(100)

              // 月份标签
              Text(this.getMonthLabel(monthStat.month))
                .fontSize(10)
                .fontColor(AppColors.TEXT_SECONDARY)
                .margin({ top: 8 })
            }
            .layoutWeight(1)
          }, (monthStat: MonthStat) => `${monthStat.year}-${monthStat.month}`)
        }
        .width('100%')
        .height(140)
      } else {
        Text('暂无数据')
          .fontSize(14)
          .fontColor(AppColors.TEXT_TERTIARY)
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: 20, bottom: 20 })
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(16)
    .margin({ bottom: 12 })
    .alignItems(HorizontalAlign.Start)
  }

  getBarHeight(count: number): number {
    if (!this.stats) return 0;
    const maxCount = Math.max(...this.stats.monthlyStats.map(m => m.interviewCount), 1);
    const ratio = count / maxCount;
    return Math.max(ratio * 100, count > 0 ? 8 : 0);
  }

  getMonthLabel(month: number): string {
    const labels = ['', '1月', '2月', '3月', '4月', '5月', '6月', '7月', '8月', '9月', '10月', '11月', '12月'];
    return labels[month] ?? `${month}月`;
  }

  // 空状态
  @Builder
  EmptyState() {
    Column() {
      Text('📅')
        .fontSize(60)

      Text('暂无面试记录')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ top: 16 })

      Text('添加面试记录后，这里会显示详细的统计分析')
        .fontSize(14)
        .fontColor(AppColors.TEXT_SECONDARY)
        .margin({ top: 8 })
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .padding({ top: 80, bottom: 80 })
  }

  formatDate(date: Date): string {
    return `${date.getMonth() + 1}月${date.getDate()}日`;
  }
}
