import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { SavedJobItem } from '../../models/JobListing';
import { jobListingService } from '../../services/JobListingService';
import { authService } from '../../services/AuthService';

@Entry
@Component
struct SavedJobsPage {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;
  @State savedJobs: SavedJobItem[] = [];
  @State isLoading: boolean = true;
  @State errorMessage: string = '';
  @State showToast: boolean = false;
  @State toastMessage: string = '';

  onThemeChange(): void {}

  aboutToAppear(): void {
    this.loadSavedJobs();
  }

  async loadSavedJobs(): Promise<void> {
    this.isLoading = true;
    this.errorMessage = '';
    try {
      if (!authService.isLoggedIn || !authService.token) {
        this.errorMessage = '请先登录';
        this.isLoading = false;
        return;
      }
      const result = await jobListingService.fetchSavedJobs(authService.token);
      this.savedJobs = result.items;
    } catch (error) {
      this.errorMessage = '加载失败，请重试';
      console.error('[SavedJobsPage] loadSavedJobs error:', JSON.stringify(error));
    }
    this.isLoading = false;
  }

  async unsaveJob(jobId: number): Promise<void> {
    try {
      if (!authService.token) return;
      await jobListingService.unsaveJob(jobId, authService.token);
      this.savedJobs = this.savedJobs.filter((j: SavedJobItem) => j.jobId !== jobId);
      this.showToastMsg('已取消收藏');
    } catch (e) {
      this.showToastMsg('操作失败');
    }
  }

  showToastMsg(msg: string): void {
    this.toastMessage = msg;
    this.showToast = true;
    setTimeout(() => {
      this.showToast = false;
    }, 1500);
  }

  build() {
    Navigation() {
      Stack() {
        if (this.isLoading) {
          Column() {
            LoadingProgress().width(40).height(40).color(AppColors.PRIMARY)
            Text('加载中...').fontSize(14).fontColor(AppColors.TEXT_SECONDARY).margin({ top: 16 })
          }
          .width('100%').height('100%').justifyContent(FlexAlign.Center)
        } else if (this.errorMessage.length > 0) {
          Column() {
            Text('⚠️').fontSize(48)
            Text(this.errorMessage).fontSize(14).fontColor(AppColors.TEXT_SECONDARY).margin({ top: 16 })
            Button('重试').fontSize(14).fontColor('#FFFFFF').backgroundColor(AppColors.PRIMARY)
              .borderRadius(20).padding({ left: 24, right: 24, top: 10, bottom: 10 })
              .margin({ top: 16 }).onClick(() => { this.loadSavedJobs(); })
          }
          .width('100%').height('100%').justifyContent(FlexAlign.Center).padding(32)
        } else if (this.savedJobs.length === 0) {
          Column() {
            Text('📭').fontSize(48)
            Text('暂无收藏的职位').fontSize(16).fontColor(AppColors.TEXT_SECONDARY).margin({ top: 16 })
            Text('在发现页面浏览并收藏感兴趣的职位吧').fontSize(13).fontColor(AppColors.TEXT_TERTIARY).margin({ top: 8 })
          }
          .width('100%').height('100%').justifyContent(FlexAlign.Center).padding(32)
        } else {
          List({ space: 12 }) {
            ForEach(this.savedJobs, (item: SavedJobItem) => {
              ListItem() {
                this.SavedJobCard(item)
              }
            }, (item: SavedJobItem) => item.id.toString())
          }
          .width('100%')
          .height('100%')
          .padding({ left: 16, right: 16, top: 12, bottom: 12 })
        }

        // Toast提示
        if (this.showToast) {
          Column() {
            Text(this.toastMessage)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF')
              .padding({ left: 20, right: 20, top: 12, bottom: 12 })
              .backgroundColor('rgba(0, 0, 0, 0.75)')
              .borderRadius(25)
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
          .hitTestBehavior(HitTestMode.None)
        }
      }
    }
    .title('收藏的职位')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  SavedJobCard(item: SavedJobItem) {
    Column() {
      // 职位名 + 取消收藏
      Row() {
        Column() {
          Text(item.title)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.TEXT_PRIMARY)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Text(item.company)
            .fontSize(14)
            .fontColor(AppColors.TEXT_SECONDARY)
            .margin({ top: 4 })
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Column() {
          Text('❤️').fontSize(18)
        }
        .width(36).height(36)
        .justifyContent(FlexAlign.Center)
        .backgroundColor('rgba(255, 59, 48, 0.1)')
        .borderRadius(8)
        .onClick(() => { this.unsaveJob(item.jobId); })
      }
      .width('100%')

      // 薪资和位置
      Row({ space: 12 }) {
        if (item.formattedSalary.length > 0 && item.formattedSalary !== '面议') {
          Text(item.formattedSalary)
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.PRIMARY)
        }
        if (item.formattedCity.length > 0) {
          Row({ space: 4 }) {
            Text('📍').fontSize(11)
            Text(item.formattedCity)
              .fontSize(12)
              .fontColor(AppColors.TEXT_TERTIARY)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
      }
      .width('100%')
      .margin({ top: 10 })

      // 来源和收藏时间
      Row() {
        Row({ space: 4 }) {
          Circle().width(6).height(6).fill(item.sourceColor)
          Text(item.sourceDisplayName)
            .fontSize(11).fontWeight(FontWeight.Medium).fontColor(item.sourceColor)
        }
        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
        .backgroundColor(this.hexWithAlpha(item.sourceColor, 0.1))
        .borderRadius(4)

        Blank()

        Text(this.formatSavedDate(item.savedAt))
          .fontSize(11).fontColor(AppColors.TEXT_TERTIARY)
      }
      .width('100%')
      .margin({ top: 10 })
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(12)
    .onClick(() => {
      router.pushUrl({
        url: 'pages/explore/JobListingDetailPage',
        params: { jobId: item.jobId }
      });
    })
  }

  // 将hex颜色转为rgba
  hexWithAlpha(hex: string, alpha: number): string {
    const r = parseInt(hex.slice(1, 3), 16);
    const g = parseInt(hex.slice(3, 5), 16);
    const b = parseInt(hex.slice(5, 7), 16);
    return `rgba(${r}, ${g}, ${b}, ${alpha})`;
  }

  formatSavedDate(dateStr: string): string {
    if (!dateStr || dateStr.length === 0) return '';
    try {
      const date = new Date(dateStr);
      const now = new Date();
      const diffMs = now.getTime() - date.getTime();
      const diffDays = Math.floor(diffMs / (1000 * 60 * 60 * 24));
      if (diffDays === 0) return '今天收藏';
      if (diffDays === 1) return '昨天收藏';
      if (diffDays < 7) return `${diffDays}天前收藏`;
      const month = (date.getMonth() + 1).toString().padStart(2, '0');
      const day = date.getDate().toString().padStart(2, '0');
      return `${month}-${day} 收藏`;
    } catch (e) {
      return '';
    }
  }
}
