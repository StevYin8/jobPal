import { router } from '@kit.ArkUI';
import { Job, JobStatus, JobStatusUtil } from '../../models/Job';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct DashboardPageEntry {
  @Prop @Watch('onRefreshTriggerChange') refreshTrigger: number = 0;
  @State jobs: Job[] = [];
  @State selectedStatus: string = 'all';
  @State searchText: string = '';
  @State isRefreshing: boolean = false;
  @State hasSampleData: boolean = false;
  @State showUpgradePrompt: boolean = false;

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

  // 检查是否有示例数据
  checkSampleData(): void {
    const allJobs = dataManager.getAllJobs();
    this.hasSampleData = allJobs.some(job => job.companyName.includes('示例') || job.companyName.includes('Sample'));
  }

  // 清除示例数据
  async clearSampleData(): Promise<void> {
    const allJobs = dataManager.getAllJobs();
    for (const job of allJobs) {
      if (job.companyName.includes('示例') || job.companyName.includes('Sample')) {
        await dataManager.deleteJob(job.id);
      }
    }
    this.hasSampleData = false;
    this.loadJobs();
  }

  loadJobs(): void {
    if (this.selectedStatus === 'all') {
      this.jobs = dataManager.getJobs();
    } else {
      this.jobs = dataManager.getJobsByStatus(this.selectedStatus as JobStatus);
    }

    // 搜索过滤
    if (this.searchText.trim().length > 0) {
      const keyword = this.searchText.toLowerCase();
      this.jobs = this.jobs.filter(job =>
      job.companyName.toLowerCase().includes(keyword) ||
      job.position.toLowerCase().includes(keyword)
      );
    }

    // 排序：置顶优先，然后按创建时间
    this.jobs.sort((a, b) => {
      if (a.isPinned && !b.isPinned) return -1;
      if (!a.isPinned && b.isPinned) return 1;
      return b.createdAt.getTime() - a.createdAt.getTime();
    });
  }

  build() {
    Navigation() {
      Stack({ alignContent: Alignment.BottomEnd }) {
        Column() {
          // 示例数据横幅 - iOS风格
          if (this.hasSampleData) {
            this.SampleDataBanner()
          }

          // 搜索栏 - iOS风格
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
          .backgroundColor('#E5E5EA')
          .borderRadius(10)
          .margin({ left: 16, right: 16, top: 8, bottom: 12 })

          // 状态筛选器 - iOS风格
          Scroll() {
            Row({ space: 8 }) {
              this.StatusChip('all', '全部')
              this.StatusChip('wishlist', '意向')
              this.StatusChip('applied', '已投递')
              this.StatusChip('interviewing', '面试中')
              this.StatusChip('offer', '已录用')
              this.StatusChip('rejected', '已拒绝')
            }
            .padding({ left: 16, right: 16 })
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .margin({ bottom: 8 })

          // 职位列表
          if (this.jobs.length === 0) {
            this.EmptyState()
          } else {
            Refresh({ refreshing: $$this.isRefreshing }) {
              List({ space: 16 }) {
                ForEach(this.jobs, (job: Job) => {
                  ListItem() {
                    JobCardComponent({ job: job })
                      .onClick(() => {
                        router.pushUrl({
                          url: 'pages/dashboard/JobDetailPage',
                          params: { jobId: job.id }
                        });
                      })
                  }
                  .swipeAction({
                    end: this.SwipeActions(job)
                  })
                }, (job: Job) => job.id)
              }
              .width('100%')
              .layoutWeight(1)
              .padding({ left: 16, right: 16, bottom: 100 })
            }
            .onRefreshing(() => {
              this.loadJobs();
              this.isRefreshing = false;
            })
          }
        }
        .width('100%')
        .height('100%')

        // 浮动添加按钮 - iOS风格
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
          // 检查免费版限制
          if (!dataManager.isPro && dataManager.getJobs().length >= 5) {
            this.showUpgradePrompt = true;
            return;
          }
          router.pushUrl({ url: 'pages/dashboard/AddJobPage' });
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F2F2F7')
    }
    .title('职派')
    .titleMode(NavigationTitleMode.Full)
    .hideTitleBar(false)
  }

  @Builder
  StatusChip(status: string, name: string) {
    Text(name)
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

  // 示例数据横幅 - iOS风格
  @Builder
  SampleDataBanner() {
    Row() {
      Image($r('sys.symbol.info_circle_fill'))
        .width(16)
        .height(16)
        .fillColor('#FF9500')
        .margin({ right: 8 })

      Text('当前显示的是示例数据')
        .fontSize(14)
        .fontColor('#FF9500')
        .layoutWeight(1)

      Button('清除')
        .height(28)
        .fontSize(13)
        .fontColor('#FF9500')
        .backgroundColor('rgba(255, 149, 0, 0.15)')
        .borderRadius(14)
        .onClick(() => {
          this.clearSampleData();
        })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .backgroundColor('rgba(255, 149, 0, 0.1)')
    .border({ width: { bottom: 1 }, color: 'rgba(255, 149, 0, 0.2)' })
  }

  @Builder
  EmptyState() {
    Column() {
      // iOS风格空状态图标
      Text('💼')
        .fontSize(60)

      Text('暂无职位记录')
        .fontSize(20)
        .fontWeight(FontWeight.Medium)
        .fontColor('#000000')
        .margin({ top: 16 })

      Text('开始记录你的求职进度\n让求职更有条理')
        .fontSize(16)
        .fontColor('#8E8E93')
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

  @Builder
  SwipeActions(job: Job) {
    Row({ space: 1 }) {
      // 置顶/取消置顶
      Column() {
        Text('📌')
          .fontSize(16)
        Text(job.isPinned ? '取消置顶' : '置顶')
          .fontSize(10)
          .fontColor('#FFFFFF')
          .margin({ top: 4 })
      }
      .width(70)
      .height('100%')
      .backgroundColor('#FF9500')
      .justifyContent(FlexAlign.Center)
      .onClick(() => {
        dataManager.togglePinned(job.id);
        this.loadJobs();
      })

      // 归档
      Column() {
        Text('📦')
          .fontSize(16)
        Text('归档')
          .fontSize(10)
          .fontColor('#FFFFFF')
          .margin({ top: 4 })
      }
      .width(70)
      .height('100%')
      .backgroundColor('#5856D6')
      .justifyContent(FlexAlign.Center)
      .onClick(() => {
        dataManager.archiveJob(job.id);
        this.loadJobs();
      })

      // 删除
      Column() {
        Text('🗑️')
          .fontSize(16)
        Text('删除')
          .fontSize(10)
          .fontColor('#FFFFFF')
          .margin({ top: 4 })
      }
      .width(70)
      .height('100%')
      .backgroundColor('#FF3B30')
      .justifyContent(FlexAlign.Center)
      .onClick(() => {
        dataManager.deleteJob(job.id);
        this.loadJobs();
      })
    }
    .height('100%')
  }
}

// 职位卡片组件 - iOS风格
@Component
struct JobCardComponent {
  @Prop job: Job;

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
            Text(this.job.companyName)
              .fontSize(20)
              .fontWeight(FontWeight.Medium)
              .fontColor('#000000')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }

          Text(this.job.position)
            .fontSize(16)
            .fontColor('#8E8E93')
            .margin({ top: 4 })
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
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
