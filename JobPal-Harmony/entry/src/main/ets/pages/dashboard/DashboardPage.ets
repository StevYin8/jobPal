import { router } from '@kit.ArkUI';
import { Job, JobStatus, JobStatusUtil } from '../../models/Job';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct DashboardPageEntry {
  @Prop @Watch('onRefreshTriggerChange') refreshTrigger: number = 0;
  @StorageLink('dashboardRefreshTrigger') @Watch('onDashboardRefresh') dashboardRefreshTrigger: number = 0;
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

  onDashboardRefresh(): void {
    // 直接重新加载，不清空
    this.loadJobs();
  }

  // 检查是否有示例数据
  checkSampleData(): void {
    this.hasSampleData = dataManager.hasSampleData();
  }

  // 清除示例数据
  async clearSampleData(): Promise<void> {
    await dataManager.clearSampleData();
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

    // 排序：置顶优先 > 状态节点排序 > 创建时间（对齐iOS）
    this.jobs.sort((a, b) => {
      // 1. 首先按置顶状态排序
      if (a.isPinned !== b.isPinned) {
        return a.isPinned ? -1 : 1;
      }

      // 2. 按状态节点排序（进度越高越靠前）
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

      // 3. 相同状态按创建时间排序（先添加的在前）
      return a.createdAt.getTime() - b.createdAt.getTime();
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

          // 状态筛选器 - iOS风格横向滚动
          List({ space: 10 }) {
            ListItem() {
              Text('全部')
                .fontSize(14)
                .fontColor(this.selectedStatus === 'all' ? '#FFFFFF' : '#000000')
                .padding({ left: 16, right: 16, top: 8, bottom: 8 })
                .backgroundColor(this.selectedStatus === 'all' ? '#007AFF' : '#FFFFFF')
                .borderRadius(16)
                .border({ width: this.selectedStatus === 'all' ? 0 : 1, color: '#E5E5EA' })
                .onClick(() => { this.selectedStatus = 'all'; this.loadJobs(); })
            }
            ListItem() {
              Text('意愿清单')
                .fontSize(14)
                .fontColor(this.selectedStatus === 'wishlist' ? '#FFFFFF' : '#000000')
                .padding({ left: 16, right: 16, top: 8, bottom: 8 })
                .backgroundColor(this.selectedStatus === 'wishlist' ? '#007AFF' : '#FFFFFF')
                .borderRadius(16)
                .border({ width: this.selectedStatus === 'wishlist' ? 0 : 1, color: '#E5E5EA' })
                .onClick(() => { this.selectedStatus = 'wishlist'; this.loadJobs(); })
            }
            ListItem() {
              Text('已申请')
                .fontSize(14)
                .fontColor(this.selectedStatus === 'applied' ? '#FFFFFF' : '#000000')
                .padding({ left: 16, right: 16, top: 8, bottom: 8 })
                .backgroundColor(this.selectedStatus === 'applied' ? '#007AFF' : '#FFFFFF')
                .borderRadius(16)
                .border({ width: this.selectedStatus === 'applied' ? 0 : 1, color: '#E5E5EA' })
                .onClick(() => { this.selectedStatus = 'applied'; this.loadJobs(); })
            }
            ListItem() {
              Text('面试中')
                .fontSize(14)
                .fontColor(this.selectedStatus === 'interviewing' ? '#FFFFFF' : '#000000')
                .padding({ left: 16, right: 16, top: 8, bottom: 8 })
                .backgroundColor(this.selectedStatus === 'interviewing' ? '#007AFF' : '#FFFFFF')
                .borderRadius(16)
                .border({ width: this.selectedStatus === 'interviewing' ? 0 : 1, color: '#E5E5EA' })
                .onClick(() => { this.selectedStatus = 'interviewing'; this.loadJobs(); })
            }
            ListItem() {
              Text('已录用')
                .fontSize(14)
                .fontColor(this.selectedStatus === 'offer' ? '#FFFFFF' : '#000000')
                .padding({ left: 16, right: 16, top: 8, bottom: 8 })
                .backgroundColor(this.selectedStatus === 'offer' ? '#007AFF' : '#FFFFFF')
                .borderRadius(16)
                .border({ width: this.selectedStatus === 'offer' ? 0 : 1, color: '#E5E5EA' })
                .onClick(() => { this.selectedStatus = 'offer'; this.loadJobs(); })
            }
            ListItem() {
              Text('已拒绝')
                .fontSize(14)
                .fontColor(this.selectedStatus === 'rejected' ? '#FFFFFF' : '#000000')
                .padding({ left: 16, right: 16, top: 8, bottom: 8 })
                .backgroundColor(this.selectedStatus === 'rejected' ? '#007AFF' : '#FFFFFF')
                .borderRadius(16)
                .border({ width: this.selectedStatus === 'rejected' ? 0 : 1, color: '#E5E5EA' })
                .onClick(() => { this.selectedStatus = 'rejected'; this.loadJobs(); })
            }
          }
          .width('100%')
          .height(40)
          .listDirection(Axis.Horizontal)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .alignListItem(ListItemAlign.Center)
          .contentStartOffset(16)
          .contentEndOffset(16)
          .margin({ bottom: 12 })
          .hitTestBehavior(HitTestMode.Block)

          // 职位列表
          if (this.jobs.length === 0) {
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
                      }
                    })
                  }
                }, (job: Job) => job.id)
              }
              .width('100%')
              .layoutWeight(1)
              .padding({ left: 16, right: 16, bottom: 100 })
              .backgroundColor('#F2F2F7')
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
    .title('JobPal求职记')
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
      .borderRadius(16)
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
    Row({ space: 10 }) {
      Image($r('sys.symbol.info_circle_fill'))
        .width(16)
        .height(16)
        .fillColor('#FF9500')

      Text('您正在查看示例数据')
        .fontSize(14)
        .fontColor('#333333')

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
    Row({ space: 0 }) {
      // 归档按钮
      Column() {
        Image($r('sys.symbol.archivebox_fill'))
          .width(16)
          .height(16)
          .fillColor('#FFFFFF')
        Text('归档')
          .fontSize(10)
          .fontColor('#FFFFFF')
          .margin({ top: 4 })
      }
      .width(80)
      .height('100%')
      .backgroundColor('#8E8E93')
      .justifyContent(FlexAlign.Center)
      .onClick(() => {
        AlertDialog.show({
          title: '归档职位',
          message: '归档后的职位将移至归档列表，不会显示在首页',
          autoCancel: true,
          alignment: DialogAlignment.Center,
          primaryButton: {
            value: '取消',
            action: () => {}
          },
          secondaryButton: {
            value: '确认归档',
            action: () => {
              dataManager.archiveJob(job.id);
              // 直接重新加载
              this.loadJobs();
              // 触发ProfilePage刷新
              AppStorage.setOrCreate('profileRefreshTrigger', Date.now());
            }
          }
        });
      })

      // 置顶/取消置顶按钮
      Column() {
        Image($r(job.isPinned ? 'sys.symbol.pin_slash_fill' : 'sys.symbol.pin_fill'))
          .width(16)
          .height(16)
          .fillColor('#FFFFFF')
        Text(job.isPinned ? '取消置顶' : '置顶')
          .fontSize(10)
          .fontColor('#FFFFFF')
          .margin({ top: 4 })
      }
      .width(80)
      .height('100%')
      .backgroundColor('#FF9500')
      .justifyContent(FlexAlign.Center)
      .onClick(() => {
        dataManager.togglePinned(job.id);
        // 直接重新加载
        this.loadJobs();
      })

      // 编辑按钮
      Column() {
        Image($r('sys.symbol.square_and_pencil'))
          .width(16)
          .height(16)
          .fillColor('#FFFFFF')
        Text('编辑')
          .fontSize(10)
          .fontColor('#FFFFFF')
          .margin({ top: 4 })
      }
      .width(80)
      .height('100%')
      .backgroundColor('#007AFF')
      .justifyContent(FlexAlign.Center)
      .onClick(() => {
        router.pushUrl({
          url: 'pages/dashboard/AddJobPage',
          params: { jobId: job.id, isEdit: true }
        });
      })

      // 删除按钮
      Column() {
        Image($r('sys.symbol.trash_fill'))
          .width(16)
          .height(16)
          .fillColor('#FFFFFF')
        Text('删除')
          .fontSize(10)
          .fontColor('#FFFFFF')
          .margin({ top: 4 })
      }
      .width(80)
      .height('100%')
      .backgroundColor('#FF3B30')
      .justifyContent(FlexAlign.Center)
      .onClick(() => {
        AlertDialog.show({
          title: '删除职位',
          message: `确定要删除「${job.companyName} - ${job.position}」吗？此操作无法撤销。`,
          autoCancel: true,
          alignment: DialogAlignment.Center,
          primaryButton: {
            value: '取消',
            action: () => {}
          },
          secondaryButton: {
            value: '删除',
            fontColor: '#FF3B30',
            action: () => {
              dataManager.deleteJob(job.id);
              // 直接重新加载
              this.loadJobs();
              // 触发ProfilePage刷新
              AppStorage.setOrCreate('profileRefreshTrigger', Date.now());
            }
          }
        });
      })
    }
    .height('100%')
  }
}

// 职位卡片组件 - iOS风格
@Component
struct JobCardComponent {
  @ObjectLink job: Job;
  onTap?: () => void;
  @State showActionSheet: boolean = false;

  build() {
    Column() {
      Row() {
        // 公司名和职位
        Column() {
          Row({ space: 6 }) {
            if (this.job.isPinned) {
              Text('📌')
                .fontSize(12)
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
        Image($r('sys.symbol.ellipsis_circle'))
          .width(20)
          .height(20)
          .fillColor('#8E8E93')
          .onClick(() => {
            this.showActionSheet = true;
          })
      }
      .width('100%')
      .onClick(() => {
        if (this.onTap) {
          this.onTap();
        }
      })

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
    .bindSheet($$this.showActionSheet, this.ActionSheet(), {
      height: 300,
      showClose: false
    })
  }

  // 操作菜单
  @Builder
  ActionSheet() {
    Column() {
      Text(`${this.job.companyName} - ${this.job.position}`)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor('#000000')
        .margin({ top: 20, bottom: 20 })

      // 置顶/取消置顶
      Row() {
        Image($r(this.job.isPinned ? 'sys.symbol.pin_slash_fill' : 'sys.symbol.pin_fill'))
          .width(20)
          .height(20)
          .fillColor('#007AFF')
          .margin({ right: 12 })
        Text(this.job.isPinned ? '取消置顶' : '置顶')
          .fontSize(17)
          .fontColor('#007AFF')
      }
      .width('100%')
      .height(50)
      .padding({ left: 20, right: 20 })
      .onClick(() => {
        dataManager.togglePinned(this.job.id);
        this.showActionSheet = false;
        // 通知父组件刷新
        AppStorage.setOrCreate('dashboardRefreshTrigger', Date.now());
      })

      Divider()
        .color('#E5E5EA')

      // 编辑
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
        this.showActionSheet = false;
        router.pushUrl({
          url: 'pages/dashboard/AddJobPage',
          params: { jobId: this.job.id, isEdit: true }
        });
      })

      Divider()
        .color('#E5E5EA')

      // 归档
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
        this.showActionSheet = false;
        AlertDialog.show({
          title: '归档职位',
          message: '归档后的职位将移至归档列表，不会显示在首页',
          autoCancel: true,
          alignment: DialogAlignment.Center,
          primaryButton: {
            value: '取消',
            action: () => {}
          },
          secondaryButton: {
            value: '确认归档',
            action: () => {
              dataManager.archiveJob(this.job.id);
              // 通知父组件刷新
              AppStorage.setOrCreate('dashboardRefreshTrigger', Date.now());
              AppStorage.setOrCreate('profileRefreshTrigger', Date.now());
            }
          }
        });
      })

      Divider()
        .color('#E5E5EA')

      // 删除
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
        this.showActionSheet = false;
        AlertDialog.show({
          title: '删除职位',
          message: `确定要删除「${this.job.companyName} - ${this.job.position}」吗？此操作无法撤销。`,
          autoCancel: true,
          alignment: DialogAlignment.Center,
          primaryButton: {
            value: '取消',
            action: () => {}
          },
          secondaryButton: {
            value: '删除',
            fontColor: '#FF3B30',
            action: () => {
              dataManager.deleteJob(this.job.id);
              // 通知父组件刷新
              AppStorage.setOrCreate('dashboardRefreshTrigger', Date.now());
              AppStorage.setOrCreate('profileRefreshTrigger', Date.now());
            }
          }
        });
      })
    }
    .width('100%')
    .backgroundColor('#FFFFFF')
    .borderRadius({ topLeft: 16, topRight: 16 })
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
