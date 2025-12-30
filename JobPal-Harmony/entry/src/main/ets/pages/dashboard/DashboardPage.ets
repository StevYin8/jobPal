import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { Job, JobStatus, JobStatusUtil } from '../../models/Job';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct DashboardPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @Prop @Watch('onRefreshTriggerChange') refreshTrigger: number = 0;
  @StorageLink('dashboardRefreshTrigger') @Watch('onDashboardRefresh') dashboardRefreshTrigger: number = 0;
  @State jobs: Job[] = [];
  @State selectedStatus: string = 'all';
  @State searchText: string = '';
  @State isRefreshing: boolean = false;
  @State hasSampleData: boolean = false;
  @State showUpgradePrompt: boolean = false;
  @State isLoadingJobs: boolean = false;
  @State showActionSheet: boolean = false;
  @State selectedJob: Job | null = null;
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


  aboutToAppear(): void {
    this.loadJobs();
    this.checkSampleData();
  }

  onPageShow(): void {
    this.loadJobs();
    this.checkSampleData();
  }

  onRefreshTriggerChange(): void {
    this.loadJobs();
    this.checkSampleData();
  }

  onDashboardRefresh(): void {
    this.loadJobs();
  }

  checkSampleData(): void {
    this.hasSampleData = dataManager.hasSampleData();
  }

  async clearSampleData(): Promise<void> {
    await dataManager.clearSampleData();
    this.hasSampleData = false;
    this.loadJobs();
  }

  switchStatus(status: string): void {
    if (this.selectedStatus === status) {
      return;
    }
    this.isLoadingJobs = true;
    this.selectedStatus = status;
    setTimeout(() => {
      this.loadJobs();
      this.isLoadingJobs = false;
    }, 50);
  }

  loadJobs(): void {
    if (this.selectedStatus === 'all') {
      this.jobs = dataManager.getJobs();
    } else {
      this.jobs = dataManager.getJobsByStatus(this.selectedStatus as JobStatus);
    }

    if (this.searchText.trim().length > 0) {
      const keyword = this.searchText.toLowerCase();
      this.jobs = this.jobs.filter(job =>
        job.companyName.toLowerCase().includes(keyword) ||
        job.position.toLowerCase().includes(keyword)
      );
    }

    this.jobs.sort((a, b) => {
      if (a.isPinned !== b.isPinned) {
        return a.isPinned ? -1 : 1;
      }
      const statusOrder: JobStatus[] = [
        JobStatus.OFFER,
        JobStatus.INTERVIEWING,
        JobStatus.APPLIED,
        JobStatus.WISHLIST,
        JobStatus.REJECTED
      ];
      const orderA = statusOrder.indexOf(a.status);
      const orderB = statusOrder.indexOf(b.status);
      if (orderA !== orderB) {
        return orderA - orderB;
      }
      return a.createdAt.getTime() - b.createdAt.getTime();
    });
  }

  build() {
    Navigation() {
      Stack({ alignContent: Alignment.BottomEnd }) {
        Column() {
          if (this.hasSampleData) {
            this.SampleDataBanner()
          }

          Row() {
            Image($r('sys.symbol.magnifyingglass'))
              .width(16)
              .height(16)
              .fillColor('#8E8E93')
              .margin({ left: 12 })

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
                .margin({ right: 12 })
                .onClick(() => {
                  this.searchText = '';
                  this.loadJobs();
                })
            }
          }
          .width('100%')
          .height(36)
          .backgroundColor(AppColors.BACKGROUND_TERTIARY)
          .borderRadius(10)
          .margin({ left: 16, right: 16, top: 8, bottom: 12 })

          // 状态筛选器
          Scroll() {
            Row({ space: 10 }) {
              this.StatusTag('全部', 'all')
              this.StatusTag('意愿清单', 'wishlist')
              this.StatusTag('已申请', 'applied')
              this.StatusTag('面试中', 'interviewing')
              this.StatusTag('已录用', 'offer')
              this.StatusTag('已拒绝', 'rejected')
            }
            .padding({ left: 16, right: 16 })
          }
          .width('100%')
          .height(40)
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .align(Alignment.Start)
          .margin({ bottom: 12 })

          // 职位列表
          if (this.isLoadingJobs) {
            Column()
              .width('100%')
              .layoutWeight(1)
              .backgroundColor(AppColors.BACKGROUND_SECONDARY)
          } else if (this.jobs.length === 0) {
            this.EmptyState()
          } else {
            Refresh({ refreshing: $$this.isRefreshing }) {
              List({ space: 16 }) {
                ForEach(this.jobs, (job: Job) => {
                  ListItem() {
                    JobCardComponent({
                      job: job,
                      onTap: () => {
                        router.pushUrl({
                          url: 'pages/dashboard/JobDetailPage',
                          params: { jobId: job.id }
                        });
                      },
                      onMoreTap: (selectedJob: Job) => {
                        this.selectedJob = selectedJob;
                        this.showActionSheet = true;
                      }
                    })
                  }
                }, (job: Job) => job.id)
              }
              .width('100%')
              .layoutWeight(1)
              .padding({ left: 16, right: 16, bottom: 100 })
              .backgroundColor(AppColors.BACKGROUND_SECONDARY)
            }
            .onRefreshing(() => {
              this.loadJobs();
              this.isRefreshing = false;
            })
          }
        }
        .width('100%')
        .height('100%')

        Button() {
          Text('+')
            .fontSize(28)
            .fontColor('#FFFFFF')
            .fontWeight(FontWeight.Medium)
        }
        .width(56)
        .height(56)
        .backgroundColor('#007AFF')
        .borderRadius(28)
        .shadow({
          radius: 8,
          color: 'rgba(0, 122, 255, 0.4)',
          offsetX: 0,
          offsetY: 4
        })
        .margin({ right: 20, bottom: 20 })
        .onClick(() => {
          // TODO: 下个版本恢复 Pro 会员限制
          // if (!dataManager.isPro && dataManager.getJobs().length >= 5) {
          //   this.showUpgradePrompt = true;
          //   return;
          // }
          router.pushUrl({ url: 'pages/dashboard/AddJobPage' });
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.BACKGROUND_SECONDARY)
      .id(`dashboard-stack-${this.themeVersion}`) // 添加ID以强制响应主题变化
    }
    .title('JobPal求职记')
    .titleMode(NavigationTitleMode.Full)
    .hideTitleBar(false)
    .bindSheet($$this.showActionSheet, this.JobActionSheet(), {
      height: 300,
      showClose: false
    })
  }

  @Builder
  StatusTag(name: string, status: string) {
    Text(name)
      .fontSize(14)
      .fontColor(this.selectedStatus === status ? '#FFFFFF' : '#000000')
      .padding({ left: 16, right: 16, top: 8, bottom: 8 })
      .backgroundColor(this.selectedStatus === status ? '#007AFF' : '#FFFFFF')
      .borderRadius(16)
      .border({ width: this.selectedStatus === status ? 0 : 1, color: '#E5E5EA' })
      .onClick(() => { this.switchStatus(status); })
  }

  @Builder
  JobActionSheet() {
    if (this.selectedJob) {
      Column() {
        Text(`${this.selectedJob.companyName} - ${this.selectedJob.position}`)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.TEXT_PRIMARY)
          .margin({ top: 20, bottom: 20 })

        Row() {
          Image($r(this.selectedJob.isPinned ? 'sys.symbol.pin_slash_fill' : 'sys.symbol.pin_fill'))
            .width(20)
            .height(20)
            .fillColor('#007AFF')
            .margin({ right: 12 })
          Text(this.selectedJob.isPinned ? '取消置顶' : '置顶')
            .fontSize(17)
            .fontColor('#007AFF')
        }
        .width('100%')
        .height(50)
        .padding({ left: 20, right: 20 })
        .onClick(() => {
          if (this.selectedJob) {
            dataManager.togglePinned(this.selectedJob.id);
            this.showActionSheet = false;
            this.loadJobs();
          }
        })

        Divider().color('#E5E5EA')

        Row() {
          Image($r('sys.symbol.square_and_pencil'))
            .width(20)
            .height(20)
            .fillColor('#007AFF')
            .margin({ right: 12 })
          Text('编辑')
            .fontSize(17)
            .fontColor('#007AFF')
        }
        .width('100%')
        .height(50)
        .padding({ left: 20, right: 20 })
        .onClick(() => {
          if (this.selectedJob) {
            this.showActionSheet = false;
            router.pushUrl({
              url: 'pages/dashboard/AddJobPage',
              params: { jobId: this.selectedJob.id, isEdit: true }
            });
          }
        })

        Divider().color('#E5E5EA')

        Row() {
          Image($r('sys.symbol.archivebox_fill'))
            .width(20)
            .height(20)
            .fillColor('#007AFF')
            .margin({ right: 12 })
          Text('归档')
            .fontSize(17)
            .fontColor('#007AFF')
        }
        .width('100%')
        .height(50)
        .padding({ left: 20, right: 20 })
        .onClick(() => {
          if (this.selectedJob) {
            const jobToArchive = this.selectedJob;
            this.showActionSheet = false;
            AlertDialog.show({
              title: '归档职位',
              message: '归档后的职位将移至归档列表，不会显示在首页',
              autoCancel: true,
              alignment: DialogAlignment.Center,
              primaryButton: { value: '取消', action: () => {} },
              secondaryButton: {
                value: '确认归档',
                action: () => {
                  dataManager.archiveJob(jobToArchive.id);
                  this.loadJobs();
                  AppStorage.setOrCreate('profileRefreshTrigger', Date.now());
                }
              }
            });
          }
        })

        Divider().color('#E5E5EA')

        Row() {
          Image($r('sys.symbol.trash_fill'))
            .width(20)
            .height(20)
            .fillColor('#FF3B30')
            .margin({ right: 12 })
          Text('删除')
            .fontSize(17)
            .fontColor('#FF3B30')
        }
        .width('100%')
        .height(50)
        .padding({ left: 20, right: 20 })
        .onClick(() => {
          if (this.selectedJob) {
            const jobToDelete = this.selectedJob;
            this.showActionSheet = false;
            AlertDialog.show({
              title: '删除职位',
              message: `确定要删除「${jobToDelete.companyName} - ${jobToDelete.position}」吗？此操作无法撤销。`,
              autoCancel: true,
              alignment: DialogAlignment.Center,
              primaryButton: { value: '取消', action: () => {} },
              secondaryButton: {
                value: '删除',
                fontColor: '#FF3B30',
                action: () => {
                  dataManager.deleteJob(jobToDelete.id);
                  this.loadJobs();
                  AppStorage.setOrCreate('profileRefreshTrigger', Date.now());
                }
              }
            });
          }
        })
      }
      .width('100%')
      .backgroundColor(AppColors.BACKGROUND_CARD)
      .borderRadius({ topLeft: 16, topRight: 16 })
    }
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

      Blank()

      Button('清除')
        .height(28)
        .padding({ left: 12, right: 12 })
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor('#007AFF')
        .backgroundColor(Color.Transparent)
        .onClick(() => {
          this.clearSampleData();
        })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .backgroundColor('rgba(255, 149, 0, 0.15)')
    .borderRadius(8)
    .margin({ left: 16, right: 16, top: 8 })
  }

  @Builder
  EmptyState() {
    Column() {
      Text('💼')
        .fontSize(60)

      Text('暂无职位记录')
        .fontSize(20)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ top: 16 })

      Text('开始记录你的求职进度\n让求职更有条理')
        .fontSize(16)
        .fontColor(AppColors.TEXT_SECONDARY)
        .textAlign(TextAlign.Center)
        .lineHeight(24)
        .margin({ top: 8 })

      Button() {
        Row({ space: 8 }) {
          Image($r('sys.symbol.plus_circle_fill'))
            .width(18)
            .height(18)
            .fillColor('#FFFFFF')
          Text('添加第一个职位')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
        }
      }
      .height(48)
      .padding({ left: 24, right: 24 })
      .backgroundColor('#0088FF')
      .borderRadius(24)
      .margin({ top: 24 })
      .shadow({
        radius: 8,
        color: 'rgba(0, 136, 255, 0.3)',
        offsetX: 0,
        offsetY: 4
      })
      .onClick(() => {
        router.pushUrl({ url: 'pages/dashboard/AddJobPage' });
      })
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .padding(24)
  }
}

// 职位卡片组件
@Component
struct JobCardComponent {
  @ObjectLink job: Job;
  onTap?: () => void;
  onMoreTap?: (job: Job) => void;

  build() {
    Column() {
      Row() {
        Column() {
          Row({ space: 6 }) {
            if (this.job.isPinned) {
              Text('📌')
                .fontSize(12)
            }
            Text(this.job.companyName)
              .fontSize(20)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppColors.TEXT_PRIMARY)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }

          Text(this.job.position)
            .fontSize(16)
            .fontColor(AppColors.TEXT_SECONDARY)
            .margin({ top: 4 })
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Image($r('sys.symbol.ellipsis_circle'))
          .width(20)
          .height(20)
          .fillColor('#8E8E93')
          .onClick(() => {
            if (this.onMoreTap) {
              this.onMoreTap(this.job);
            }
          })
      }
      .width('100%')
      .onClick(() => {
        if (this.onTap) {
          this.onTap();
        }
      })

      Row() {
        ForEach(['wishlist', 'applied', 'interviewing', 'offer'], (status: string, index: number) => {
          Row() {
            Circle()
              .width(this.isStatusReached(status) ? 12 : 8)
              .height(this.isStatusReached(status) ? 12 : 8)
              .fill(this.isStatusReached(status) ? (index === 0 ? '#FF9500' : '#007AFF') : '#D1D1D6')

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

      Row() {
        ForEach(['意愿', '申请', '面试', '录用'], (label: string, index: number) => {
          Text(label)
            .fontSize(11)
            .fontColor(AppColors.TEXT_SECONDARY)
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
    .backgroundColor(AppColors.BACKGROUND_CARD)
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
    const currentIndex = statusOrder.indexOf(this.job.status);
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
}
