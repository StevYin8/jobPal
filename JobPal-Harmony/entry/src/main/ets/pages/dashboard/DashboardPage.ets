import { router } from '@kit.ArkUI';
import { Job, JobStatus, JobStatusUtil } from '../../models/Job';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct DashboardPageEntry {
  @State jobs: Job[] = [];
  @State selectedStatus: string = 'all';
  @State searchText: string = '';
  @State isRefreshing: boolean = false;

  aboutToAppear(): void {
    this.loadJobs();
  }

  onPageShow(): void {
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
      Column() {
        // 搜索栏
        Row() {
          Image($r('sys.symbol.magnifyingglass'))
            .width(16)
            .height(16)
            .fillColor('#999999')
            .margin({ left: 12 })

          TextInput({ placeholder: '搜索公司或职位', text: this.searchText })
            .layoutWeight(1)
            .height(36)
            .backgroundColor(Color.Transparent)
            .fontSize(14)
            .placeholderColor('#999999')
            .onChange((value: string) => {
              this.searchText = value;
              this.loadJobs();
            })

          if (this.searchText.length > 0) {
            Image($r('sys.symbol.xmark_circle_fill'))
              .width(16)
              .height(16)
              .fillColor('#CCCCCC')
              .margin({ right: 12 })
              .onClick(() => {
                this.searchText = '';
                this.loadJobs();
              })
          }
        }
        .width('100%')
        .height(40)
        .backgroundColor('#F5F5F5')
        .borderRadius(20)
        .margin({ left: 16, right: 16, top: 8, bottom: 12 })

        // 状态筛选器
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
        .margin({ bottom: 12 })

        // 职位列表
        if (this.jobs.length === 0) {
          this.EmptyState()
        } else {
          Refresh({ refreshing: $$this.isRefreshing }) {
            List({ space: 12 }) {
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
            .padding({ left: 16, right: 16, bottom: 16 })
          }
          .onRefreshing(() => {
            this.loadJobs();
            this.isRefreshing = false;
          })
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F7F7F7')
    }
    .title('职派')
    .titleMode(NavigationTitleMode.Full)
    .menus([
      {
        value: '',
        icon: $r('sys.symbol.plus'),
        action: () => {
          router.pushUrl({ url: 'pages/dashboard/AddJobPage' });
        }
      }
    ])
  }

  @Builder
  StatusChip(status: string, name: string) {
    Text(name)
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

  @Builder
  EmptyState() {
    Column() {
      Image($r('sys.symbol.briefcase'))
        .width(80)
        .height(80)
        .fillColor('#CCCCCC')

      Text('暂无职位记录')
        .fontSize(16)
        .fontColor('#999999')
        .margin({ top: 16 })

      Text('点击右上角 + 添加你的第一个职位')
        .fontSize(14)
        .fontColor('#CCCCCC')
        .margin({ top: 8 })

      Button('添加职位')
        .width(140)
        .height(44)
        .fontSize(15)
        .fontColor('#FFFFFF')
        .backgroundColor('#0088FF')
        .borderRadius(22)
        .margin({ top: 24 })
        .onClick(() => {
          router.pushUrl({ url: 'pages/dashboard/AddJobPage' });
        })
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  SwipeActions(job: Job) {
    Row({ space: 1 }) {
      // 置顶/取消置顶
      Column() {
        Image($r('sys.symbol.pin'))
          .width(20)
          .height(20)
          .fillColor('#FFFFFF')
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
        Image($r('sys.symbol.archivebox'))
          .width(20)
          .height(20)
          .fillColor('#FFFFFF')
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
        Image($r('sys.symbol.trash'))
          .width(20)
          .height(20)
          .fillColor('#FFFFFF')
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

// 职位卡片组件
@Component
struct JobCardComponent {
  @Prop job: Job;

  build() {
    Column() {
      Row() {
        // 左侧：公司名和职位
        Column() {
          Row({ space: 8 }) {
            if (this.job.isPinned) {
              Image($r('sys.symbol.pin_fill'))
                .width(12)
                .height(12)
                .fillColor('#FF9500')
            }
            Text(this.job.companyName)
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor('#000000')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }

          Text(this.job.position)
            .fontSize(14)
            .fontColor('#666666')
            .margin({ top: 4 })
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        // 右侧：状态和收藏
        Column() {
          Text(JobStatusUtil.getDisplayName(this.job.status))
            .fontSize(12)
            .fontColor('#FFFFFF')
            .padding({ left: 10, right: 10, top: 4, bottom: 4 })
            .backgroundColor(JobStatusUtil.getColor(this.job.status))
            .borderRadius(12)

          if (this.job.isFavorite) {
            Image($r('sys.symbol.heart_fill'))
              .width(16)
              .height(16)
              .fillColor('#FF3B30')
              .margin({ top: 8 })
          }
        }
        .alignItems(HorizontalAlign.End)
      }
      .width('100%')

      // 薪资、地点和面试数
      Row({ space: 16 }) {
        if (this.job.salary) {
          Row({ space: 4 }) {
            Image($r('sys.symbol.yuan_sign_circle'))
              .width(14)
              .height(14)
              .fillColor('#999999')
            Text(this.job.salary)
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
            Text(this.job.location)
              .fontSize(13)
              .fontColor('#999999')
          }
        }

        if (this.job.interviews.length > 0) {
          Row({ space: 4 }) {
            Image($r('sys.symbol.calendar'))
              .width(14)
              .height(14)
              .fillColor('#999999')
            Text(`${this.job.interviews.length}场面试`)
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
}
