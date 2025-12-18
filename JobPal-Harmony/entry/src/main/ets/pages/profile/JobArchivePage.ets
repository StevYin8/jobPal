import { router } from '@kit.ArkUI';
import { Job, JobStatus, JobStatusUtil } from '../../models/Job';
import { dataManager } from '../../services/DataManager';
import { promptAction } from '@kit.ArkUI';

@Entry
@Component
struct JobArchivePageEntry {
  @State finalStatusJobs: Job[] = [];
  @State expandedYears: Set<number> = new Set();
  @State jobsByYear: Map<number, Job[]> = new Map();
  @State sortedYears: number[] = [];

  aboutToAppear(): void {
    this.loadData();
  }

  loadData(): void {
    // 获取所有已归档的职位（只有 isArchived = true 的职位）
    const allJobs = dataManager.getAllJobs();
    this.finalStatusJobs = allJobs.filter(j => j.isArchived);

    // 按年份分组
    this.jobsByYear.clear();
    for (const job of this.finalStatusJobs) {
      const date = job.applicationDate ?? job.createdAt;
      const year = date.getFullYear();
      if (!this.jobsByYear.has(year)) {
        this.jobsByYear.set(year, []);
      }
      this.jobsByYear.get(year)!.push(job);
    }

    // 按年份排序（从新到旧）
    this.sortedYears = Array.from(this.jobsByYear.keys()).sort((a, b) => b - a);

    // 默认展开当前年份
    const currentYear = new Date().getFullYear();
    if (this.sortedYears.includes(currentYear)) {
      this.expandedYears.add(currentYear);
    }
  }

  // 获取不同状态的职位数量 - 与ProfilePage保持一致
  getOfferCount(): number {
    // 只统计已归档的职位
    const allJobs = dataManager.getAllJobs();
    const archivedJobs = allJobs.filter(j => j.isArchived);
    return archivedJobs.filter(j => j.status === JobStatus.OFFER).length;
  }

  getRejectedCount(): number {
    // 只统计已归档的职位
    const allJobs = dataManager.getAllJobs();
    const archivedJobs = allJobs.filter(j => j.isArchived);
    return archivedJobs.filter(j => j.status === JobStatus.REJECTED).length;
  }

  getInProgressCount(): number {
    // 只统计已归档的职位
    const allJobs = dataManager.getAllJobs();
    const archivedJobs = allJobs.filter(j => j.isArchived);
    return archivedJobs.filter(j =>
      j.status !== JobStatus.OFFER && j.status !== JobStatus.REJECTED
    ).length;
  }

  build() {
    Navigation() {
      Column() {
        if (this.finalStatusJobs.length === 0) {
          // 空状态 - 与iOS对齐
          Column({ space: 16 }) {
            Text('📦')
              .fontSize(48)
              .margin({ bottom: 8 })

            Text('暂无归档职位')
              .fontSize(18)
              .fontWeight(FontWeight.Medium)
              .fontColor('#000000')

            Text('归档的职位会显示在这里')
              .fontSize(14)
              .fontColor('#8E8E93')
              .textAlign(TextAlign.Center)
              .padding({ left: 32, right: 32 })
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Start)
          .padding({ top: 100 })
        } else {
          Scroll() {
            Column() {
              // 统计信息 - 与iOS样式对齐
              Row({ space: 12 }) {
                this.StatItem(this.finalStatusJobs.length, '总计')
                this.StatItem(this.getOfferCount(), '已录用')
                this.StatItem(this.getRejectedCount(), '已中止')
                this.StatItem(this.getInProgressCount(), '进行中')
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 16, bottom: 12 })

              // 按年份分组的职位列表
              Column() {
                ForEach(this.sortedYears, (year: number) => {
                  this.YearSection(year, this.jobsByYear.get(year) ?? [])
                }, (year: number) => year.toString())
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
      .backgroundColor('#F2F2F7')
      .alignItems(HorizontalAlign.Start)
    }
    .title('历史档案')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  StatItem(count: number, label: string) {
    Column({ space: 4 }) {
      Text(count.toString())
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor('#000000')

      Text(label)
        .fontSize(12)
        .fontColor('#8E8E93')
    }
    .layoutWeight(1)
    .padding({ top: 12, bottom: 12 })
    .backgroundColor('#FFFFFF')
    .borderRadius(12)
    .shadow({
      radius: 2,
      color: 'rgba(0, 0, 0, 0.05)',
      offsetX: 0,
      offsetY: 1
    })
  }

  @Builder
  YearSection(year: number, jobs: Job[]) {
    Column() {
      // 年份标题（可点击折叠/展开）- 与iOS样式对齐
      Row() {
        Text(year.toString())
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#000000')

        Blank()

        Text(`(${jobs.length})`)
          .fontSize(14)
          .fontColor('#8E8E93')
          .margin({ right: 8 })

        Image($r(this.expandedYears.has(year) ? 'sys.symbol.chevron_down' : 'sys.symbol.chevron_right'))
          .width(12)
          .height(12)
          .fillColor('#8E8E93')
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })
      .backgroundColor('#FFFFFF')
      .onClick(() => {
        if (this.expandedYears.has(year)) {
          this.expandedYears.delete(year);
        } else {
          this.expandedYears.add(year);
        }
        // 强制刷新
        this.expandedYears = new Set(this.expandedYears);
      })

      // 职位列表（展开时显示）
      if (this.expandedYears.has(year)) {
        Column() {
          ForEach(
            jobs.sort((a, b) => {
              const dateA = a.applicationDate ?? a.createdAt;
              const dateB = b.applicationDate ?? b.createdAt;
              return dateB.getTime() - dateA.getTime();
            }),
            (job: Job, index: number) => {
              Column() {
                SwipeableJobRow({ job: job, onDataChange: () => this.loadData() })
                if (index < jobs.length - 1) {
                  Divider()
                    .color('#E5E5EA')
                    .strokeWidth(0.5)
                    .margin({ left: 16 })
                }
              }
            },
            (job: Job) => job.id
          )
        }
        .backgroundColor('#FFFFFF')
      }
    }
    .width('100%')
    .borderRadius(12)
    .margin({ bottom: 12 })
    .clip(true)
    .shadow({
      radius: 2,
      color: 'rgba(0, 0, 0, 0.05)',
      offsetX: 0,
      offsetY: 1
    })
  }
}

// 可滑动的职位行组件
@Component
struct SwipeableJobRow {
  @Prop job: Job;
  onDataChange: () => void = () => {};
  @State offsetX: number = 0;
  @State showingActionButtons: boolean = false;
  private buttonWidth: number = 70;
  private totalButtonsWidth: number = 140; // 2个按钮

  build() {
    Stack({ alignContent: Alignment.End }) {
      // 背景按钮层
      Row({ space: 0 }) {
        // 恢复按钮
        Column({ space: 4 }) {
          Text('↶')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
          Text('恢复')
            .fontSize(10)
            .fontColor('#FFFFFF')
        }
        .width(this.buttonWidth)
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#34C759')
        .onClick(() => {
          this.showRestoreAlert();
        })

        // 删除按钮
        Column({ space: 4 }) {
          Text('🗑')
            .fontSize(16)
            .fontColor('#FFFFFF')
          Text('删除')
            .fontSize(10)
            .fontColor('#FFFFFF')
        }
        .width(this.buttonWidth)
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#FF3B30')
        .onClick(() => {
          this.showDeleteAlert();
        })
      }
      .width(this.totalButtonsWidth)
      .height(70)

      // 主内容层 - 与iOS样式对齐
      Row({ space: 12 }) {
        // 状态指示器 - 降低饱和度
        Circle()
          .fill(JobStatusUtil.getColor(this.job.status))
          .width(8)
          .height(8)

        // 公司和职位信息
        Column({ space: 4 }) {
          Text(this.job.companyName)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor('#000000')

          Text(this.job.position)
            .fontSize(14)
            .fontColor('#8E8E93')
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        // 申请日期和状态
        Column({ space: 4 }) {
          // 状态标签 - 使用更柔和的颜色
          Text(JobStatusUtil.getDisplayName(this.job.status))
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(JobStatusUtil.getColor(this.job.status))
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .backgroundColor(this.getStatusBackgroundColor(this.job.status))
            .borderRadius(8)

          // 申请日期
          Text(this.formatDate(this.job.applicationDate ?? this.job.createdAt))
            .fontSize(12)
            .fontColor('#C7C7CC')
        }
        .alignItems(HorizontalAlign.End)

        // 右箭头
        Image($r('sys.symbol.chevron_right'))
          .width(12)
          .height(12)
          .fillColor('#C7C7CC')
      }
      .width('100%')
      .height(70)
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })
      .backgroundColor('#FFFFFF')
      .translate({ x: this.offsetX, y: 0 })
      .gesture(
        PanGesture({ direction: PanDirection.Horizontal })
          .onActionStart(() => {
            // 开始滑动
          })
          .onActionUpdate((event: GestureEvent) => {
            if (event && event.offsetX !== undefined) {
              const horizontalAmount = Math.abs(event.offsetX);
              const verticalAmount = Math.abs(event.offsetY ?? 0);

              // 只有当水平滑动距离是垂直滑动距离的2倍以上时，才认为是水平滑动
              if (event.offsetX < -20 && horizontalAmount > verticalAmount * 2) {
                const newOffset = Math.min(0, Math.max(-this.totalButtonsWidth, event.offsetX));
                this.offsetX = newOffset;
              }
            }
          })
          .onActionEnd((event: GestureEvent) => {
            if (event && event.offsetX !== undefined) {
              if (event.offsetX < -50 && this.offsetX < -this.totalButtonsWidth / 3) {
                // 滑动超过阈值，显示按钮
                animateTo({ duration: 250, curve: Curve.EaseOut }, () => {
                  this.offsetX = -this.totalButtonsWidth;
                  this.showingActionButtons = true;
                });
              } else {
                // 未超过阈值，恢复原位
                this.resetPosition();
              }
            }
          })
      )
      .onClick(() => {
        if (this.showingActionButtons) {
          // 如果操作按钮显示中，收起按钮
          this.resetPosition();
        } else {
          // 否则跳转到详情页
          router.pushUrl({
            url: 'pages/dashboard/JobDetailPage',
            params: { jobId: this.job.id }
          });
        }
      })
    }
    .width('100%')
    .height(70)
    .clip(true)
  }

  // 重置位置
  resetPosition(): void {
    animateTo({ duration: 250, curve: Curve.EaseOut }, () => {
      this.offsetX = 0;
      this.showingActionButtons = false;
    });
  }

  // 显示恢复确认对话框
  showRestoreAlert(): void {
    AlertDialog.show({
      title: '恢复职位',
      message: '确定要恢复此职位吗？',
      primaryButton: {
        value: '取消',
        fontColor: '#007AFF',
        action: () => {
          this.resetPosition();
        }
      },
      secondaryButton: {
        value: '恢复',
        fontColor: '#34C759',
        action: () => {
          this.restoreJob();
        }
      }
    });
  }

  // 显示删除确认对话框
  showDeleteAlert(): void {
    AlertDialog.show({
      title: '确认删除',
      message: '确定要删除此职位吗？此操作无法撤销。',
      primaryButton: {
        value: '取消',
        fontColor: '#007AFF',
        action: () => {
          this.resetPosition();
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: '#FF3B30',
        action: () => {
          this.deleteJob();
        }
      }
    });
  }

  // 恢复职位
  async restoreJob(): Promise<void> {
    await dataManager.unarchiveJob(this.job.id);
    this.resetPosition();
    promptAction.showToast({
      message: '已恢复职位',
      duration: 2000
    });
    this.onDataChange();
  }

  // 删除职位
  async deleteJob(): Promise<void> {
    await dataManager.deleteJob(this.job.id);
    promptAction.showToast({
      message: '已删除职位',
      duration: 2000
    });
    this.onDataChange();
  }

  formatDate(date: Date): string {
    const month = (date.getMonth() + 1).toString().padStart(2, '0');
    const day = date.getDate().toString().padStart(2, '0');
    return `${month}月${day}日`;
  }

  // 获取状态背景颜色 - 与iOS视觉效果对齐
  getStatusBackgroundColor(status: JobStatus): string {
    // iOS使用 color.opacity(0.15) + saturation(0.4) + brightness(-0.05)
    // 为了在鸿蒙中实现相同的视觉效果，使用预计算的颜色值
    switch (status) {
      case JobStatus.OFFER:
        // 绿色 #4CAF50 降低饱和度后的效果
        return 'rgba(76, 175, 80, 0.12)'; // 更柔和的绿色背景
      case JobStatus.REJECTED:
        // 红色 #F44336 降低饱和度后的效果
        return 'rgba(244, 67, 54, 0.12)'; // 更柔和的红色背景
      case JobStatus.WISHLIST:
        return 'rgba(33, 150, 243, 0.15)'; // 蓝色
      case JobStatus.APPLIED:
        return 'rgba(255, 152, 0, 0.15)'; // 橙色
      case JobStatus.INTERVIEWING:
        return 'rgba(156, 39, 176, 0.15)'; // 紫色
      default:
        return 'rgba(153, 153, 153, 0.15)';
    }
  }
}
