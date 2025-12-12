import { router } from '@kit.ArkUI';
import { Job, JobStatus, JobStatusUtil } from '../../models/Job';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct SavedJobsPageEntry {
  @State savedJobs: Job[] = [];
  @State isLoading: boolean = true;

  aboutToAppear(): void {
    this.loadSavedJobs();
  }

  onPageShow(): void {
    this.loadSavedJobs();
  }

  loadSavedJobs(): void {
    this.savedJobs = dataManager.getSavedJobs();
    this.isLoading = false;
  }

  build() {
    Navigation() {
      if (this.isLoading) {
        Column() {
          LoadingProgress()
            .width(40)
            .height(40)
            .color('#007AFF')
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
      } else if (this.savedJobs.length === 0) {
        // 空状态
        Column() {
          Text('⭐')
            .fontSize(60)
            .margin({ bottom: 16 })

          Text('暂无收藏职位')
            .fontSize(18)
            .fontWeight(FontWeight.Medium)
            .fontColor('#333333')
            .margin({ bottom: 8 })

          Text('在职位详情页点击收藏按钮，收藏感兴趣的职位')
            .fontSize(14)
            .fontColor('#999999')
            .textAlign(TextAlign.Center)
            .padding({ left: 40, right: 40 })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        // 职位列表
        List() {
          ForEach(this.savedJobs, (job: Job) => {
            ListItem() {
              this.JobCard(job)
            }
          })
        }
        .width('100%')
        .height('100%')
        .padding({ left: 16, right: 16, top: 12 })
        .backgroundColor('#F7F7F7')
      }
    }
    .title('收藏职位')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  JobCard(job: Job) {
    Row() {
      // 公司首字母
      Column() {
        Text(job.companyName.charAt(0).toUpperCase())
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
      }
      .width(50)
      .height(50)
      .backgroundColor(JobStatusUtil.getColor(job.status))
      .borderRadius(12)
      .justifyContent(FlexAlign.Center)

      // 职位信息
      Column() {
        Text(job.position)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor('#333333')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Text(job.companyName)
          .fontSize(14)
          .fontColor('#666666')
          .margin({ top: 4 })
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Row({ space: 8 }) {
          // 状态标签
          Text(JobStatusUtil.getDisplayName(job.status))
            .fontSize(12)
            .fontColor(JobStatusUtil.getColor(job.status))
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .backgroundColor(JobStatusUtil.getColor(job.status) + '20')
            .borderRadius(10)

          // 薪资
          if (job.salary) {
            Text(job.salary)
              .fontSize(12)
              .fontColor('#FF6B35')
          }
        }
        .margin({ top: 8 })
      }
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 12 })
      .layoutWeight(1)

      // 取消收藏按钮
      Column() {
        Text('⭐')
          .fontSize(20)
      }
      .width(40)
      .height(40)
      .justifyContent(FlexAlign.Center)
      .onClick((event) => {
        event.stopPropagation();
        this.toggleFavorite(job.id);
      })
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(12)
    .margin({ bottom: 12 })
    .onClick(() => {
      router.pushUrl({
        url: 'pages/dashboard/JobDetailPage',
        params: { jobId: job.id }
      });
    })
  }

  async toggleFavorite(jobId: string): Promise<void> {
    await dataManager.toggleFavorite(jobId);
    this.loadSavedJobs();
  }
}
