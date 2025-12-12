import { router } from '@kit.ArkUI';
import { Job, JobStatus, JobStatusUtil } from '../../models/Job';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct JobArchivePageEntry {
  @State archivedJobs: Job[] = [];
  @State selectedFilter: string = 'all';

  aboutToAppear(): void {
    this.loadData();
  }

  loadData(): void {
    const jobs = dataManager.getJobs();
    this.archivedJobs = jobs.filter(j =>
      j.isArchived || j.status === JobStatus.OFFER || j.status === JobStatus.REJECTED
    );
  }

  getFilteredJobs(): Job[] {
    if (this.selectedFilter === 'all') {
      return this.archivedJobs;
    } else if (this.selectedFilter === 'offer') {
      return this.archivedJobs.filter(j => j.status === JobStatus.OFFER);
    } else {
      return this.archivedJobs.filter(j => j.status === JobStatus.REJECTED);
    }
  }

  build() {
    Navigation() {
      Column() {
        // 筛选标签
        Row({ space: 12 }) {
          this.FilterTag('全部', 'all', this.archivedJobs.length)
          this.FilterTag('已录用', 'offer', this.archivedJobs.filter(j => j.status === JobStatus.OFFER).length)
          this.FilterTag('已中止', 'rejected', this.archivedJobs.filter(j => j.status === JobStatus.REJECTED).length)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })

        // 职位列表
        if (this.getFilteredJobs().length === 0) {
          Column() {
            Text('📦')
              .fontSize(48)
              .margin({ bottom: 16 })

            Text('暂无归档职位')
              .fontSize(16)
              .fontColor('#999999')
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else {
          List({ space: 12 }) {
            ForEach(this.getFilteredJobs(), (job: Job) => {
              ListItem() {
                this.JobCard(job)
              }
            }, (job: Job) => job.id)
          }
          .width('100%')
          .padding({ left: 16, right: 16 })
          .layoutWeight(1)
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F7F7F7')
    }
    .title('归档职位')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  FilterTag(title: string, filter: string, count: number) {
    Row({ space: 4 }) {
      Text(title)
        .fontSize(14)
        .fontColor(this.selectedFilter === filter ? '#FFFFFF' : '#666666')

      Text(count.toString())
        .fontSize(12)
        .fontColor(this.selectedFilter === filter ? '#FFFFFF' : '#999999')
    }
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
    .backgroundColor(this.selectedFilter === filter ? '#007AFF' : '#FFFFFF')
    .borderRadius(20)
    .onClick(() => {
      this.selectedFilter = filter;
    })
  }

  @Builder
  JobCard(job: Job) {
    Row() {
      Column() {
        Row({ space: 8 }) {
          Text(job.companyName)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor('#000000')

          Text(JobStatusUtil.getDisplayName(job.status))
            .fontSize(12)
            .fontColor(JobStatusUtil.getColor(job.status))
            .padding({ left: 8, right: 8, top: 2, bottom: 2 })
            .backgroundColor(JobStatusUtil.getColor(job.status) + '20')
            .borderRadius(10)
        }

        Text(job.position)
          .fontSize(14)
          .fontColor('#666666')
          .margin({ top: 4 })

        if (job.applicationDate) {
          Text(`投递于 ${this.formatDate(job.applicationDate)}`)
            .fontSize(12)
            .fontColor('#999999')
            .margin({ top: 8 })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Text('>')
        .fontSize(16)
        .fontColor('#CCCCCC')
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(12)
    .onClick(() => {
      router.pushUrl({
        url: 'pages/dashboard/JobDetailPage',
        params: { jobId: job.id }
      });
    })
  }

  formatDate(date: Date): string {
    return `${date.getFullYear()}-${(date.getMonth() + 1).toString().padStart(2, '0')}-${date.getDate().toString().padStart(2, '0')}`;
  }
}
