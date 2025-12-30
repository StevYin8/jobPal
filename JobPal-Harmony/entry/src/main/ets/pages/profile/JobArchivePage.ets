import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { Job, JobStatus, JobStatusUtil } from '../../models/Job';
import { dataManager } from '../../services/DataManager';
import { promptAction } from '@kit.ArkUI';

// 统计数据接口
interface ArchiveStats {
  total: number;
  offer: number;
  rejected: number;
  inProgress: number;
}

// 年份分组数据
interface YearGroup {
  year: number;
  jobs: Job[];
}

@Entry
@Component
struct JobArchivePageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @State yearGroups: YearGroup[] = [];
  @State expandedYears: number[] = [];
  @State refreshKey: number = 0;
  @State stats: ArchiveStats = { total: 0, offer: 0, rejected: 0, inProgress: 0 };
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


  aboutToAppear(): void {
    this.loadData();
  }

  onPageShow(): void {
    this.loadData();
  }

  loadData(): void {
    const allJobs = dataManager.getAllJobs();
    const archivedJobs = allJobs.filter(j => j.isArchived);

    // 更新统计
    this.stats = {
      total: archivedJobs.length,
      offer: archivedJobs.filter(j => j.status === JobStatus.OFFER).length,
      rejected: archivedJobs.filter(j => j.status === JobStatus.REJECTED).length,
      inProgress: archivedJobs.filter(j => j.status !== JobStatus.OFFER && j.status !== JobStatus.REJECTED).length
    };

    // 按年份分组
    const yearMap = new Map<number, Job[]>();
    for (const job of archivedJobs) {
      const date = job.applicationDate ?? job.createdAt;
      const year = date.getFullYear();
      if (!yearMap.has(year)) {
        yearMap.set(year, []);
      }
      yearMap.get(year)!.push(job);
    }

    const groups: YearGroup[] = [];
    yearMap.forEach((jobs, year) => {
      groups.push({ year, jobs });
    });
    groups.sort((a, b) => b.year - a.year);
    this.yearGroups = groups;

    const currentYear = new Date().getFullYear();
    if (groups.some(g => g.year === currentYear) && !this.expandedYears.includes(currentYear)) {
      this.expandedYears = [...this.expandedYears, currentYear];
    }

    this.refreshKey = Date.now();
  }

  toggleYear(year: number): void {
    if (this.expandedYears.includes(year)) {
      this.expandedYears = this.expandedYears.filter(y => y !== year);
    } else {
      this.expandedYears = [...this.expandedYears, year];
    }
  }

  doRestore(jobId: string): void {
    dataManager.unarchiveJob(jobId).then(() => {
      promptAction.showToast({ message: '已恢复职位', duration: 2000 });
      AppStorage.setOrCreate('profileRefreshTrigger', Date.now());
      AppStorage.setOrCreate('dashboardRefreshTrigger', Date.now());
      this.loadData();
    });
  }

  doDelete(jobId: string): void {
    dataManager.deleteJob(jobId).then(() => {
      promptAction.showToast({ message: '已删除职位', duration: 2000 });
      AppStorage.setOrCreate('profileRefreshTrigger', Date.now());
      this.loadData();
    });
  }

  build() {
    Navigation() {
      Column() {
        if (this.stats.total === 0) {
          Column({ space: 16 }) {
            Text('📦').fontSize(48).margin({ bottom: 8 })
            Text('暂无归档职位').fontSize(18).fontWeight(FontWeight.Medium).fontColor(AppColors.TEXT_PRIMARY)
            Text('归档的职位会显示在这里').fontSize(14).fontColor(AppColors.TEXT_SECONDARY).textAlign(TextAlign.Center).padding({ left: 32, right: 32 })
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Start)
          .padding({ top: 100 })
        } else {
          Scroll() {
            Column() {
              Row({ space: 12 }) {
                this.StatItem(this.stats.total, '总计')
                this.StatItem(this.stats.offer, '已录用')
                this.StatItem(this.stats.rejected, '已中止')
                this.StatItem(this.stats.inProgress, '进行中')
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 16, bottom: 12 })

              Column() {
                ForEach(this.yearGroups, (group: YearGroup) => {
                  Column() {
                    Row() {
                      Text(group.year.toString()).fontSize(18).fontWeight(FontWeight.Bold).fontColor(AppColors.TEXT_PRIMARY)
                      Blank()
                      Text(`(${group.jobs.length})`).fontSize(14).fontColor(AppColors.TEXT_SECONDARY).margin({ right: 8 })
                      Image($r(this.expandedYears.includes(group.year) ? 'sys.symbol.chevron_down' : 'sys.symbol.chevron_right'))
                        .width(12).height(12).fillColor('#8E8E93')
                    }
                    .width('100%')
                    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
                    .backgroundColor(AppColors.BACKGROUND_CARD)
                    .onClick(() => this.toggleYear(group.year))

                    if (this.expandedYears.includes(group.year)) {
                      Column() {
                        ForEach(
                          group.jobs.sort((a, b) => (b.applicationDate ?? b.createdAt).getTime() - (a.applicationDate ?? a.createdAt).getTime()),
                          (job: Job, index: number) => {
                            Column() {
                              this.JobRowBuilder(job)
                              if (index < group.jobs.length - 1) {
                                Divider().color('#E5E5EA').strokeWidth(0.5).margin({ left: 16 })
                              }
                            }
                          },
                          (job: Job) => `${job.id}-${this.refreshKey}`
                        )
                      }
                      .backgroundColor(AppColors.BACKGROUND_CARD)
                    }
                  }
                  .width('100%')
                  .borderRadius(12)
                  .margin({ bottom: 12 })
                  .clip(true)
                  .shadow({ radius: 2, color: 'rgba(0, 0, 0, 0.05)', offsetX: 0, offsetY: 1 })
                }, (group: YearGroup) => `${group.year}-${this.refreshKey}-${group.jobs.length}`)
              }
              .padding({ left: 16, right: 16, bottom: 100 })
            }
          }
          .scrollBar(BarState.Off)
          .width('100%')
          .layoutWeight(1)
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.BACKGROUND_SECONDARY)
      .alignItems(HorizontalAlign.Start)
    }
    .title('历史档案')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  StatItem(count: number, label: string) {
    Column({ space: 4 }) {
      Text(count.toString()).fontSize(24).fontWeight(FontWeight.Bold).fontColor(AppColors.TEXT_PRIMARY)
      Text(label).fontSize(12).fontColor(AppColors.TEXT_SECONDARY)
    }
    .layoutWeight(1)
    .padding({ top: 12, bottom: 12 })
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(12)
    .shadow({ radius: 2, color: 'rgba(0, 0, 0, 0.05)', offsetX: 0, offsetY: 1 })
  }

  @Builder
  JobRowBuilder(job: Job) {
    JobRowItem({
      job: job,
      onRestoreClick: (id: string) => this.doRestore(id),
      onDeleteClick: (id: string) => this.doDelete(id)
    })
  }
}

@Component
struct JobRowItem {
  @Prop job: Job;
  onRestoreClick: (id: string) => void = () => {};
  onDeleteClick: (id: string) => void = () => {};
  @State offsetX: number = 0;
  @State showingButtons: boolean = false;
  private btnWidth: number = 70;
  private totalWidth: number = 140;

  build() {
    Stack({ alignContent: Alignment.End }) {
      Row({ space: 0 }) {
        Column({ space: 4 }) {
          Text('↶').fontSize(16).fontWeight(FontWeight.Medium).fontColor('#FFFFFF')
          Text('恢复').fontSize(10).fontColor('#FFFFFF')
        }
        .width(this.btnWidth)
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#34C759')
        .onClick(() => this.confirmRestore())

        Column({ space: 4 }) {
          Text('🗑').fontSize(16).fontColor('#FFFFFF')
          Text('删除').fontSize(10).fontColor('#FFFFFF')
        }
        .width(this.btnWidth)
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#FF3B30')
        .onClick(() => this.confirmDelete())
      }
      .width(this.totalWidth)
      .height(70)

      Row({ space: 12 }) {
        Circle().fill(JobStatusUtil.getColor(this.job.status)).width(8).height(8)

        Column({ space: 4 }) {
          Text(this.job.companyName).fontSize(16).fontWeight(FontWeight.Bold).fontColor(AppColors.TEXT_PRIMARY)
          Text(this.job.position).fontSize(14).fontColor(AppColors.TEXT_SECONDARY)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Column({ space: 4 }) {
          Text(JobStatusUtil.getDisplayName(this.job.status))
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(JobStatusUtil.getColor(this.job.status))
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .backgroundColor(this.getBgColor(this.job.status))
            .borderRadius(8)
          Text(this.fmtDate(this.job.applicationDate ?? this.job.createdAt)).fontSize(12).fontColor(AppColors.TEXT_TERTIARY)
        }
        .alignItems(HorizontalAlign.End)

        Image($r('sys.symbol.chevron_right')).width(12).height(12).fillColor('#C7C7CC')
      }
      .width('100%')
      .height(70)
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })
      .backgroundColor(AppColors.BACKGROUND_CARD)
      .translate({ x: this.offsetX, y: 0 })
      .gesture(
        PanGesture({ direction: PanDirection.Horizontal })
          .onActionUpdate((e: GestureEvent) => {
            if (e && e.offsetX !== undefined && e.offsetX < -20) {
              const h = Math.abs(e.offsetX);
              const v = Math.abs(e.offsetY ?? 0);
              if (h > v * 2) {
                this.offsetX = Math.min(0, Math.max(-this.totalWidth, e.offsetX));
              }
            }
          })
          .onActionEnd((e: GestureEvent) => {
            if (e && e.offsetX !== undefined && e.offsetX < -50 && this.offsetX < -this.totalWidth / 3) {
              animateTo({ duration: 250, curve: Curve.EaseOut }, () => {
                this.offsetX = -this.totalWidth;
                this.showingButtons = true;
              });
            } else {
              this.reset();
            }
          })
      )
      .onClick(() => {
        if (this.showingButtons) {
          this.reset();
        } else {
          router.pushUrl({ url: 'pages/dashboard/JobDetailPage', params: { jobId: this.job.id } });
        }
      })
    }
    .width('100%')
    .height(70)
    .clip(true)
  }

  reset(): void {
    animateTo({ duration: 250, curve: Curve.EaseOut }, () => {
      this.offsetX = 0;
      this.showingButtons = false;
    });
  }

  confirmRestore(): void {
    AlertDialog.show({
      title: '恢复职位',
      message: '确定要恢复此职位吗？',
      primaryButton: { value: '取消', fontColor: '#007AFF', action: () => this.reset() },
      secondaryButton: {
        value: '恢复',
        fontColor: '#34C759',
        action: () => {
          this.reset();
          this.onRestoreClick(this.job.id);
        }
      }
    });
  }

  confirmDelete(): void {
    AlertDialog.show({
      title: '确认删除',
      message: '确定要删除此职位吗？此操作无法撤销。',
      primaryButton: { value: '取消', fontColor: '#007AFF', action: () => this.reset() },
      secondaryButton: {
        value: '删除',
        fontColor: '#FF3B30',
        action: () => {
          this.reset();
          this.onDeleteClick(this.job.id);
        }
      }
    });
  }

  fmtDate(d: Date): string {
    return `${(d.getMonth() + 1).toString().padStart(2, '0')}月${d.getDate().toString().padStart(2, '0')}日`;
  }

  getBgColor(s: JobStatus): string {
    switch (s) {
      case JobStatus.OFFER: return 'rgba(76, 175, 80, 0.12)';
      case JobStatus.REJECTED: return 'rgba(244, 67, 54, 0.12)';
      case JobStatus.WISHLIST: return 'rgba(33, 150, 243, 0.15)';
      case JobStatus.APPLIED: return 'rgba(255, 152, 0, 0.15)';
      case JobStatus.INTERVIEWING: return 'rgba(156, 39, 176, 0.15)';
      default: return 'rgba(153, 153, 153, 0.15)';
    }
  }
}
