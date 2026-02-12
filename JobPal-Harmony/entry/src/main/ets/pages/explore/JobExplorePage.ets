import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { JobListingItem, JobSearchFilter } from '../../models/JobListing';
import { JobIntention } from '../../models/JobIntention';
import { jobListingService, CitiesData } from '../../services/JobListingService';
import { dataManager } from '../../services/DataManager';
import { authService } from '../../services/AuthService';

@Entry
@Component
struct JobExplorePageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  onThemeChange(): void {}

  build() {
    Column() {
      JobExplorePage()
    }
  }
}

// 发现页面主组件（嵌入到Index.ets的Tab中使用）
@Component
export struct JobExplorePage {
  @Prop refreshTrigger: number = 0;
  @StorageLink('savedCountRefreshTrigger') @Watch('onSavedCountRefresh') savedCountRefreshTrigger: number = 0;
  @State jobs: JobListingItem[] = [];
  @State isLoading: boolean = true;
  @State isLoadingMore: boolean = false;
  @State searchText: string = '';
  @State currentPage: number = 1;
  @State totalCount: number = 0;
  @State hasMorePages: boolean = true;
  @State errorMessage: string = '';
  @State savedJobIds: Set<number> = new Set();
  @State savedCount: number = 0;
  @State showFilterSheet: boolean = false;
  @State hasJobIntention: boolean = false;
  @State jobIntention: JobIntention | null = null;

  // 筛选状态
  @State filter: JobSearchFilter = new JobSearchFilter();
  @State hotCities: string[] = [];
  @State availableSources: string[] = [];

  // 筛选面板临时状态
  @State filterCity: string = '';
  @State filterSource: string = '';
  @State filterSalaryMin: number = 0;
  @State filterSalaryMax: number = 0;
  @State filterIsRemote: number = -1;
  @State filterDays: number = 30;

  private searchTimer: number = -1;
  private pageSize: number = 20;
  private hasAppeared: boolean = false;

  aboutToAppear(): void {
    if (!this.hasAppeared) {
      this.hasAppeared = true;
      this.loadInitialData();
    }
  }

  async loadInitialData(): Promise<void> {
    this.isLoading = true;
    this.errorMessage = '';
    this.currentPage = 1;
    this.hasMorePages = true;
    this.jobs = [];

    try {
      // 加载城市和来源
      let citiesResult: CitiesData = { hotCities: [], availableCities: [] } as CitiesData;
      let sourcesResult: string[] = [];
      try {
        citiesResult = await jobListingService.fetchCities();
      } catch (e) {
        // ignore
      }
      try {
        sourcesResult = await jobListingService.fetchSources();
      } catch (e) {
        // ignore
      }
      this.hotCities = citiesResult.hotCities;
      this.availableSources = sourcesResult;

      // 加载求职意向
      this.loadJobIntention();

      // 加载职位
      await this.loadJobs(true);

      // 加载收藏
      this.loadSavedIds();
    } catch (error) {
      this.errorMessage = '加载失败，请检查网络';
      console.error('[JobExplorePage] loadInitialData error:', JSON.stringify(error));
    }
    this.isLoading = false;
  }

  onSavedCountRefresh(): void {
    this.loadSavedIds();
  }

  loadJobIntention(): void {
    const intention: JobIntention | null = dataManager.jobIntention;
    if (intention && intention.position.length > 0) {
      this.hasJobIntention = true;
      this.jobIntention = intention;
    } else {
      this.hasJobIntention = false;
      this.jobIntention = null;
    }
  }

  async loadSavedIds(): Promise<void> {
    try {
      if (authService.isLoggedIn && authService.token) {
        const ids = await jobListingService.fetchSavedIds(authService.token);
        this.savedJobIds = new Set(ids);
        this.savedCount = ids.length;
      }
    } catch (e) {
      console.error('[JobExplorePage] loadSavedIds error');
    }
  }

  async loadJobs(reset: boolean): Promise<void> {
    if (reset) {
      this.currentPage = 1;
      this.hasMorePages = true;
    }

    try {
      const response = await jobListingService.fetchJobs(
        this.filter, this.currentPage, this.pageSize, [],
        this.hasJobIntention ? (this.jobIntention ?? undefined) : undefined
      );

      const newItems = ((response.items || []) as Object[]).map((item: Object) => {
        return JobListingItem.fromJSON(item as Record<string, Object>);
      });

      if (reset) {
        this.jobs = newItems;
      } else {
        this.jobs = [...this.jobs, ...newItems];
      }

      this.totalCount = response.total || 0;
      this.hasMorePages = this.jobs.length < this.totalCount;
      this.errorMessage = '';
    } catch (error) {
      if (reset) {
        this.errorMessage = '加载失败，请检查网络';
      }
      console.error('[JobExplorePage] loadJobs error:', JSON.stringify(error));
    }
  }

  async loadMore(): Promise<void> {
    if (this.isLoadingMore || !this.hasMorePages) return;
    this.isLoadingMore = true;
    this.currentPage++;
    await this.loadJobs(false);
    this.isLoadingMore = false;
  }

  async refresh(): Promise<void> {
    await this.loadInitialData();
  }

  onSearch(keyword: string): void {
    if (this.searchTimer !== -1) {
      clearTimeout(this.searchTimer);
    }
    this.filter.keyword = keyword;
    this.searchTimer = setTimeout(async () => {
      this.isLoading = true;
      await this.loadJobs(true);
      this.isLoading = false;
    }, 300);
  }

  applyFilter(): void {
    this.filter.city = this.filterCity;
    this.filter.source = this.filterSource;
    this.filter.salaryMin = this.filterSalaryMin;
    this.filter.salaryMax = this.filterSalaryMax;
    this.filter.isRemote = this.filterIsRemote;
    this.filter.days = this.filterDays;
    this.showFilterSheet = false;
    this.isLoading = true;
    this.loadJobs(true).then(() => { this.isLoading = false; });
  }

  resetFilter(): void {
    this.filterCity = '';
    this.filterSource = '';
    this.filterSalaryMin = 0;
    this.filterSalaryMax = 0;
    this.filterIsRemote = -1;
    this.filterDays = 30;
  }

  // 匹配等级图标（对应iOS的matchScoreIcon）
  getMatchLevelIcon(level: string): string {
    switch (level) {
      case 'excellent': return '★';
      case 'good': return '✦';
      case 'fair': return '○';
      default: return '';
    }
  }

  // 匹配原因图标（对应iOS的MatchReasonTag.reasonIcon）
  getMatchReasonIcon(reason: string): string {
    if (reason === '薪资匹配' || reason === '薪资超预期') return '💰';
    if (reason === '城市匹配') return 'ℹ';
    if (reason === '远程友好') return '🏠';
    if (reason === '经验匹配' || reason === '经验不限') return '💼';
    if (reason === '技能匹配') return '✓';
    if (reason === '最近发布') return '⏱';
    return '✨';
  }

  // 将hex颜色转为rgba（ArkUI的8位hex是#AARRGGBB格式，直接拼接会导致颜色错误）
  hexWithAlpha(hex: string, alpha: number): string {
    const r = parseInt(hex.slice(1, 3), 16);
    const g = parseInt(hex.slice(3, 5), 16);
    const b = parseInt(hex.slice(5, 7), 16);
    return `rgba(${r}, ${g}, ${b}, ${alpha})`;
  }

  // 匹配原因颜色（对应iOS的MatchReasonTag.reasonColor）
  getMatchReasonColor(reason: string): string {
    if (reason === '薪资匹配' || reason === '薪资超预期') return '#34C759';
    if (reason === '城市匹配') return '#007AFF';
    if (reason === '远程友好') return '#5856D6';
    if (reason === '经验匹配' || reason === '经验不限') return '#FF9500';
    if (reason === '技能匹配') return '#30B0C7';
    if (reason === '最近发布') return '#FF2D55';
    return '#8E8E93';
  }

  getSourceDisplayName(source: string): string {
    switch (source.toLowerCase()) {
      case 'eleduck': return '电鸭';
      case 'v2ex': return 'V2EX';
      case 'boss': return 'Boss直聘';
      case 'lagou': return '拉勾';
      case 'zhipin': return '智联';
      case 'liepin': return '猎聘';
      case 'guopin': return '国聘';
      default: return source;
    }
  }

  build() {
    Column() {
      // 搜索栏
      this.SearchBar()

      // 求职意向区域
      if (this.hasJobIntention && this.jobIntention) {
        this.JobIntentionCard()
      } else {
        this.AddIntentionPrompt()
      }

      // 内容区域
      if (this.isLoading && this.jobs.length === 0) {
        this.LoadingView()
      } else if (this.errorMessage.length > 0 && this.jobs.length === 0) {
        this.ErrorView()
      } else if (this.jobs.length === 0) {
        this.EmptyView()
      } else {
        this.JobListView()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(AppColors.BACKGROUND_SECONDARY)
    .bindSheet($$this.showFilterSheet, this.FilterSheet(), {
      height: '75%',
      showClose: true
    })
  }

  @Builder
  SearchBar() {
    Row({ space: 12 }) {
      // 搜索输入框
      Row() {
        Text('🔍')
          .fontSize(14)
          .margin({ left: 12 })

        TextInput({ placeholder: '搜索职位、公司', text: this.searchText })
          .layoutWeight(1)
          .height(36)
          .backgroundColor(Color.Transparent)
          .fontSize(15)
          .placeholderColor(AppColors.TEXT_SECONDARY)
          .caretColor(AppColors.PRIMARY)
          .onChange((value: string) => {
            this.searchText = value;
            this.onSearch(value);
          })

        if (this.searchText.length > 0) {
          Image($r('sys.symbol.xmark_circle_fill'))
            .width(16)
            .height(16)
            .fillColor(AppColors.TEXT_SECONDARY)
            .margin({ right: 8 })
            .onClick(() => {
              this.searchText = '';
              this.onSearch('');
            })
        }
      }
      .layoutWeight(1)
      .height(40)
      .backgroundColor(AppColors.BACKGROUND_TERTIARY)
      .borderRadius(10)

      // 收藏按钮
      Stack({ alignContent: Alignment.TopEnd }) {
        Column() {
          Text(this.savedCount > 0 ? '❤️' : '🤍')
            .fontSize(16)
        }
        .width(40)
        .height(40)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(AppColors.BACKGROUND_TERTIARY)
        .borderRadius(10)

        if (this.savedCount > 0) {
          Text(`${Math.min(this.savedCount, 99)}`)
            .fontSize(9)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .textAlign(TextAlign.Center)
            .width(16)
            .height(16)
            .borderRadius(8)
            .backgroundColor(AppColors.TEXT_SECONDARY)
            .offset({ x: 4, y: -4 })
        }
      }
      .onClick(() => {
        router.pushUrl({ url: 'pages/explore/SavedJobsPage' });
      })

      // 筛选按钮
      Stack({ alignContent: Alignment.TopEnd }) {
        Column() {
          Text('☰')
            .fontSize(20)
            .fontColor(this.filter.activeFilterCount > 0 ? '#FFFFFF' : AppColors.TEXT_PRIMARY)
        }
        .width(40)
        .height(40)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.filter.activeFilterCount > 0 ? AppColors.PRIMARY : AppColors.BACKGROUND_TERTIARY)
        .borderRadius(10)

        if (this.filter.activeFilterCount > 0) {
          Text(`${this.filter.activeFilterCount}`)
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .textAlign(TextAlign.Center)
            .width(16)
            .height(16)
            .borderRadius(8)
            .backgroundColor('#FF3B30')
            .offset({ x: 4, y: -4 })
        }
      }
      .onClick(() => {
        this.filterCity = this.filter.city;
        this.filterSource = this.filter.source;
        this.filterSalaryMin = this.filter.salaryMin;
        this.filterSalaryMax = this.filter.salaryMax;
        this.filterIsRemote = this.filter.isRemote;
        this.filterDays = this.filter.days;
        this.showFilterSheet = true;
      })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
  }

  @Builder
  JobIntentionCard() {
    Column() {
      Row() {
        Text(this.jobIntention!.position || '未设置职位')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.TEXT_PRIMARY)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        Row({ space: 4 }) {
          Text('✨')
            .fontSize(11)
          Text('智能匹配')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.PRIMARY)
        }
        .padding({ left: 10, right: 10, top: 5, bottom: 5 })
        .backgroundColor('rgba(0, 136, 255, 0.1)')
        .borderRadius(12)
      }
      .width('100%')

      // 标签
      Row({ space: 8 }) {
        Text(this.jobIntention!.getJobTypeText())
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FF9500')
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .backgroundColor('rgba(255, 149, 0, 0.1)')
          .borderRadius(4)

        if (this.jobIntention!.salaryRange.min > 0 || this.jobIntention!.salaryRange.max > 0) {
          Text(this.jobIntention!.getSalaryText())
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor('#34C759')
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .backgroundColor('rgba(52, 199, 89, 0.1)')
            .borderRadius(4)
        }
      }
      .margin({ top: 10 })

      // 城市
      if (this.jobIntention!.workCities.length > 0) {
        Row({ space: 4 }) {
          Text('📍')
            .fontSize(11)
          Text(this.jobIntention!.getCitiesText())
            .fontSize(13)
            .fontColor(AppColors.TEXT_SECONDARY)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .margin({ top: 8 })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(12)
    .margin({ left: 16, right: 16, bottom: 8 })
    .onClick(() => {
      router.pushUrl({ url: 'pages/profile/JobIntentionPage' });
    })
  }

  @Builder
  AddIntentionPrompt() {
    Row({ space: 12 }) {
      Text('➕')
        .fontSize(20)

      Column() {
        Text('设置求职意向')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.TEXT_PRIMARY)
        Text('获取更精准的职位推荐')
          .fontSize(12)
          .fontColor(AppColors.TEXT_SECONDARY)
          .margin({ top: 2 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Image($r('sys.symbol.chevron_right'))
        .width(12)
        .height(12)
        .fillColor(AppColors.TEXT_TERTIARY)
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .borderRadius(12)
    .border({ width: 1, color: 'rgba(0, 136, 255, 0.3)', style: BorderStyle.Dashed })
    .backgroundColor('rgba(0, 136, 255, 0.03)')
    .margin({ left: 16, right: 16, bottom: 8 })
    .onClick(() => {
      router.pushUrl({ url: 'pages/profile/JobIntentionPage' });
    })
  }

  @Builder
  LoadingView() {
    Column() {
      LoadingProgress()
        .width(40)
        .height(40)
        .color(AppColors.PRIMARY)
      Text('加载中...')
        .fontSize(14)
        .fontColor(AppColors.TEXT_SECONDARY)
        .margin({ top: 16 })
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  ErrorView() {
    Column() {
      Text('📡')
        .fontSize(48)
      Text(this.errorMessage)
        .fontSize(14)
        .fontColor(AppColors.TEXT_SECONDARY)
        .textAlign(TextAlign.Center)
        .margin({ top: 16 })
      Button('重试')
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .backgroundColor(AppColors.PRIMARY)
        .borderRadius(20)
        .padding({ left: 24, right: 24, top: 10, bottom: 10 })
        .margin({ top: 16 })
        .onClick(() => {
          this.loadInitialData();
        })
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .padding(32)
  }

  @Builder
  EmptyView() {
    Column() {
      Text('💼')
        .fontSize(48)
      Text('暂无职位')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ top: 16 })
      Text('试试调整筛选条件')
        .fontSize(14)
        .fontColor(AppColors.TEXT_SECONDARY)
        .textAlign(TextAlign.Center)
        .margin({ top: 8 })

      if (this.filter.activeFilterCount > 0) {
        Button('重置筛选')
          .fontSize(14)
          .fontColor(AppColors.PRIMARY)
          .backgroundColor(Color.Transparent)
          .margin({ top: 16 })
          .onClick(() => {
            this.filter.reset();
            this.searchText = '';
            this.isLoading = true;
            this.loadJobs(true).then(() => { this.isLoading = false; });
          })
      }
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .padding(32)
  }

  @Builder
  JobListView() {
    List({ space: 12 }) {
      ForEach(this.jobs, (job: JobListingItem) => {
        ListItem() {
          this.JobListingCard(job)
        }
      }, (job: JobListingItem) => `job-${job.id}`)

      // 加载更多
      if (this.isLoadingMore) {
        ListItem() {
          Row({ space: 8 }) {
            LoadingProgress()
              .width(20)
              .height(20)
              .color(AppColors.TEXT_SECONDARY)
            Text('加载更多...')
              .fontSize(13)
              .fontColor(AppColors.TEXT_SECONDARY)
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
          .padding({ top: 16, bottom: 16 })
        }
      } else if (!this.hasMorePages && this.jobs.length > 0) {
        ListItem() {
          Text('没有更多了')
            .fontSize(13)
            .fontColor(AppColors.TEXT_TERTIARY)
            .width('100%')
            .textAlign(TextAlign.Center)
            .padding({ top: 16, bottom: 16 })
        }
      }
    }
    .width('100%')
    .layoutWeight(1)
    .padding({ left: 16, right: 16, bottom: 16 })
    .onReachEnd(() => {
      this.loadMore();
    })
  }

  @Builder
  JobListingCard(job: JobListingItem) {
    Column() {
      // 顶部：职位名称和薪资/匹配度
      Row() {
        Column() {
          Text(job.title)
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.TEXT_PRIMARY)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Text(job.company)
            .fontSize(14)
            .fontColor(AppColors.TEXT_SECONDARY)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 4 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Column() {
          Text(job.formattedSalary)
            .fontSize(16)
            .fontWeight(job.formattedSalary !== '面议' ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(job.formattedSalary !== '面议' ? AppColors.PRIMARY : AppColors.TEXT_TERTIARY)

          // 匹配度标签
          if (this.hasJobIntention && job.matchScore >= 40) {
            Row({ space: 3 }) {
              Text(this.getMatchLevelIcon(job.matchLevel))
                .fontSize(9)
                .fontColor(job.matchLevelColor)
              Text(job.matchLevelName)
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor(job.matchLevelColor)
            }
            .padding({ left: 6, right: 6, top: 3, bottom: 3 })
            .backgroundColor(this.hexWithAlpha(job.matchLevelColor, 0.08))
            .borderRadius(6)
            .margin({ top: 4 })
          }
        }
        .alignItems(HorizontalAlign.End)
      }
      .width('100%')

      // 中间：标签区域
      Row({ space: 6 }) {
        if (job.formattedCity.length > 0) {
          Row({ space: 3 }) {
            Text('📍')
              .fontSize(10)
            Text(job.formattedCity)
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor('#5B7FA3')
          }
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .backgroundColor('rgba(91, 127, 163, 0.1)')
          .borderRadius(10)
        }

        if (job.isRemote) {
          Text('远程')
            .fontSize(11)
            .fontColor('#4CAF50')
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .backgroundColor('rgba(76, 175, 80, 0.15)')
            .borderRadius(4)
        }

        if (job.experienceRequired.length > 0) {
          Text(job.experienceRequired)
            .fontSize(11)
            .fontColor(AppColors.TEXT_SECONDARY)
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .backgroundColor(AppColors.BACKGROUND_TERTIARY)
            .borderRadius(4)
        }

        if (job.educationRequired.length > 0) {
          Text(job.educationRequired)
            .fontSize(11)
            .fontColor(AppColors.TEXT_SECONDARY)
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .backgroundColor(AppColors.BACKGROUND_TERTIARY)
            .borderRadius(4)
        }
      }
      .width('100%')
      .margin({ top: 12 })

      // 底部：匹配原因 + 发布时间 + 来源
      Row({ space: 8 }) {
        // 匹配原因标签（最多2个，对应iOS MatchReasonTag）
        if (this.hasJobIntention && job.matchReasons.length > 0) {
          ForEach(job.matchReasons.slice(0, 2), (reason: string) => {
            Row({ space: 3 }) {
              Text(this.getMatchReasonIcon(reason))
                .fontSize(9)
                .fontColor(this.getMatchReasonColor(reason))
              Text(reason)
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.getMatchReasonColor(reason))
            }
            .padding({ left: 6, right: 6, top: 3, bottom: 3 })
            .backgroundColor(this.hexWithAlpha(this.getMatchReasonColor(reason), 0.1))
            .borderRadius(4)
          }, (reason: string) => reason)
        }

        // 发布时间
        if (job.formattedPubDate.length > 0) {
          Row({ space: 4 }) {
            Text('🕐')
              .fontSize(11)
            Text(job.formattedPubDate)
              .fontSize(12)
              .fontColor(AppColors.TEXT_TERTIARY)
          }
        }

        Blank()

        // 来源标签
        Row({ space: 4 }) {
          Circle()
            .width(6)
            .height(6)
            .fill(job.sourceColor)
          Text(job.sourceDisplayName)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(job.sourceColor)
        }
        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
        .backgroundColor(this.hexWithAlpha(job.sourceColor, 0.1))
        .borderRadius(4)
      }
      .width('100%')
      .margin({ top: 12 })
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(12)
    .shadow({
      radius: 8,
      color: 'rgba(0, 0, 0, 0.04)',
      offsetX: 0,
      offsetY: 2
    })
    .onClick(() => {
      router.pushUrl({
        url: 'pages/explore/JobListingDetailPage',
        params: { jobId: job.id }
      });
    })
  }

  @Builder
  FilterSheet() {
    Column() {
      // 标题栏
      Row() {
        Text('取消')
          .fontSize(16)
          .fontColor(AppColors.TEXT_SECONDARY)
          .onClick(() => { this.showFilterSheet = false; })

        Text('筛选')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.TEXT_PRIMARY)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)

        Text('重置')
          .fontSize(16)
          .fontColor(AppColors.PRIMARY)
          .onClick(() => { this.resetFilter(); })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 16, bottom: 16 })

      Scroll() {
        Column({ space: 24 }) {
          // 城市筛选
          Column() {
            Text('城市').fontSize(15).fontWeight(FontWeight.Bold).fontColor(AppColors.TEXT_PRIMARY).margin({ bottom: 12 })
            this.CitySelector()
          }.alignItems(HorizontalAlign.Start)

          // 来源筛选
          Column() {
            Text('来源').fontSize(15).fontWeight(FontWeight.Bold).fontColor(AppColors.TEXT_PRIMARY).margin({ bottom: 12 })
            this.SourceSelector()
          }.alignItems(HorizontalAlign.Start)

          // 薪资范围
          Column() {
            Text('月薪范围').fontSize(15).fontWeight(FontWeight.Bold).fontColor(AppColors.TEXT_PRIMARY).margin({ bottom: 12 })
            this.SalarySelector()
          }.alignItems(HorizontalAlign.Start)

          // 工作类型
          Column() {
            Text('工作类型').fontSize(15).fontWeight(FontWeight.Bold).fontColor(AppColors.TEXT_PRIMARY).margin({ bottom: 12 })
            this.WorkTypeSelector()
          }.alignItems(HorizontalAlign.Start)

          // 发布时间
          Column() {
            Text('发布时间').fontSize(15).fontWeight(FontWeight.Bold).fontColor(AppColors.TEXT_PRIMARY).margin({ bottom: 12 })
            this.TimeSelector()
          }.alignItems(HorizontalAlign.Start)
        }
        .padding({ left: 20, right: 20, bottom: 100 })
      }
      .layoutWeight(1)

      // 应用按钮
      Button('应用筛选')
        .width('100%')
        .height(50)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')
        .backgroundColor(AppColors.PRIMARY)
        .borderRadius(12)
        .margin({ left: 20, right: 20, bottom: 20 })
        .onClick(() => { this.applyFilter(); })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(AppColors.BACKGROUND_SECONDARY)
  }

  @Builder
  CitySelector() {
    Flex({ wrap: FlexWrap.Wrap }) {
      this.FilterChip('不限', this.filterCity.length === 0, () => { this.filterCity = ''; })

      ForEach(this.hotCities.length > 0 ? this.hotCities :
        ['北京', '上海', '广州', '深圳', '杭州', '成都', '武汉', '西安', '南京', '苏州'],
        (city: string) => {
          this.FilterChip(city, this.filterCity === city, () => { this.filterCity = city; })
        })
    }
  }

  @Builder
  SourceSelector() {
    Flex({ wrap: FlexWrap.Wrap }) {
      this.FilterChip('不限', this.filterSource.length === 0, () => { this.filterSource = ''; })

      ForEach(this.availableSources, (source: string) => {
        this.FilterChip(this.getSourceDisplayName(source), this.filterSource === source, () => {
          this.filterSource = source;
        })
      })
    }
  }

  @Builder
  SalarySelector() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Text('最低')
          .fontSize(14)
          .fontColor(AppColors.TEXT_SECONDARY)
          .width(40)

        Scroll() {
          Row({ space: 8 }) {
            ForEach([
              [0, '不限'], [5000, '5K'], [10000, '10K'], [15000, '15K'],
              [20000, '20K'], [25000, '25K'], [30000, '30K'], [40000, '40K'], [50000, '50K+']
            ] as number[][], (option: number[]) => {
              this.FilterChip(option[1].toString(), this.filterSalaryMin === option[0], () => {
                this.filterSalaryMin = option[0];
              })
            })
          }
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .layoutWeight(1)
      }

      Row({ space: 8 }) {
        Text('最高')
          .fontSize(14)
          .fontColor(AppColors.TEXT_SECONDARY)
          .width(40)

        Scroll() {
          Row({ space: 8 }) {
            ForEach([
              [0, '不限'], [5000, '5K'], [10000, '10K'], [15000, '15K'],
              [20000, '20K'], [25000, '25K'], [30000, '30K'], [40000, '40K'], [50000, '50K+']
            ] as number[][], (option: number[]) => {
              this.FilterChip(option[1].toString(), this.filterSalaryMax === option[0], () => {
                this.filterSalaryMax = option[0];
              })
            })
          }
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .layoutWeight(1)
      }
    }
  }

  @Builder
  WorkTypeSelector() {
    Flex({ wrap: FlexWrap.Wrap }) {
      this.FilterChip('不限', this.filterIsRemote === -1, () => { this.filterIsRemote = -1; })
      this.FilterChip('远程办公', this.filterIsRemote === 1, () => { this.filterIsRemote = 1; })
      this.FilterChip('坐班', this.filterIsRemote === 0, () => { this.filterIsRemote = 0; })
    }
  }

  @Builder
  TimeSelector() {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach([
        [7, '最近7天'], [15, '最近15天'], [30, '最近30天'], [60, '最近60天'], [90, '最近90天']
      ] as number[][], (option: number[]) => {
        this.FilterChip(option[1].toString(), this.filterDays === option[0], () => {
          this.filterDays = option[0];
        })
      })
    }
  }

  @Builder
  FilterChip(title: string, isSelected: boolean, action: () => void) {
    Text(title)
      .fontSize(13)
      .fontColor(isSelected ? '#FFFFFF' : AppColors.TEXT_PRIMARY)
      .padding({ left: 14, right: 14, top: 8, bottom: 8 })
      .backgroundColor(isSelected ? AppColors.PRIMARY : AppColors.BACKGROUND_CARD)
      .borderRadius(8)
      .border({ width: isSelected ? 0 : 1, color: '#E5E5EA' })
      .margin({ right: 8, bottom: 8 })
      .onClick(action)
  }
}
