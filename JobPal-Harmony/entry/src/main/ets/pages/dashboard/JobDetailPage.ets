import { router } from '@kit.ArkUI';
import { Job, JobStatus, JobStatusUtil, Interview, InterviewTypeUtil, InterviewStatusUtil } from '../../models/Job';
import { dataManager } from '../../services/DataManager';

interface RouterParams {
  jobId: string;
}

@Entry
@Component
struct JobDetailPageEntry {
  @State job: Job | null = null;
  @State showStatusPicker: boolean = false;
  @State showDeleteDialog: boolean = false;

  aboutToAppear(): void {
    const params = router.getParams() as RouterParams;
    if (params && params.jobId) {
      this.job = dataManager.getJobById(params.jobId) ?? null;
    }
  }

  build() {
    Navigation() {
      if (this.job) {
        Scroll() {
          Column() {
            // 公司和职位信息卡片
            Column() {
              Row() {
                Column() {
                  Text(this.job.companyName)
                    .fontSize(24)
                    .fontWeight(FontWeight.Bold)
                    .fontColor('#000000')

                  Text(this.job.position)
                    .fontSize(16)
                    .fontColor('#666666')
                    .margin({ top: 4 })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Column() {
                  Image(this.job.isFavorite ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart'))
                    .width(24)
                    .height(24)
                    .fillColor(this.job.isFavorite ? '#FF3B30' : '#CCCCCC')
                    .onClick(() => {
                      if (this.job) {
                        dataManager.toggleFavorite(this.job.id);
                        this.job.isFavorite = !this.job.isFavorite;
                      }
                    })
                }
              }
              .width('100%')

              // 状态标签
              Row() {
                Text(JobStatusUtil.getDisplayName(this.job.status))
                  .fontSize(14)
                  .fontColor('#FFFFFF')
                  .padding({ left: 16, right: 16, top: 8, bottom: 8 })
                  .backgroundColor(JobStatusUtil.getColor(this.job.status))
                  .borderRadius(16)
                  .onClick(() => {
                    this.showStatusPicker = true;
                  })
              }
              .width('100%')
              .margin({ top: 16 })

              // 基本信息
              Column({ space: 12 }) {
                if (this.job.salary) {
                  this.InfoRow($r('sys.symbol.yuan_sign_circle'), '薪资', this.job.salary)
                }
                if (this.job.location) {
                  this.InfoRow($r('sys.symbol.location'), '地点', this.job.location)
                }
                if (this.job.applicationDate) {
                  this.InfoRow($r('sys.symbol.calendar'), '投递日期', this.formatDate(this.job.applicationDate))
                }
              }
              .width('100%')
              .margin({ top: 20 })
            }
            .width('100%')
            .padding(20)
            .backgroundColor('#FFFFFF')
            .borderRadius(16)
            .margin({ bottom: 16 })

            // 面试记录
            Column() {
              Row() {
                Text('面试记录')
                  .fontSize(18)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#000000')

                Blank()

                Button() {
                  Row({ space: 4 }) {
                    Image($r('sys.symbol.plus'))
                      .width(14)
                      .height(14)
                      .fillColor('#0088FF')
                    Text('添加')
                      .fontSize(14)
                      .fontColor('#0088FF')
                  }
                }
                .backgroundColor(Color.Transparent)
                .onClick(() => {
                  // TODO: 添加面试
                })
              }
              .width('100%')
              .margin({ bottom: 12 })

              if (this.job.interviews.length === 0) {
                Column() {
                  Text('暂无面试记录')
                    .fontSize(14)
                    .fontColor('#999999')
                }
                .width('100%')
                .height(80)
                .justifyContent(FlexAlign.Center)
              } else {
                ForEach(this.job.interviews, (interview: Interview) => {
                  this.InterviewCard(interview)
                }, (interview: Interview) => interview.id)
              }
            }
            .width('100%')
            .padding(20)
            .backgroundColor('#FFFFFF')
            .borderRadius(16)
            .margin({ bottom: 16 })

            // 职位描述
            if (this.job.description) {
              Column() {
                Text('职位描述')
                  .fontSize(18)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#000000')
                  .margin({ bottom: 12 })

                Text(this.job.description)
                  .fontSize(14)
                  .fontColor('#333333')
                  .lineHeight(22)
              }
              .width('100%')
              .padding(20)
              .backgroundColor('#FFFFFF')
              .borderRadius(16)
              .margin({ bottom: 16 })
              .alignItems(HorizontalAlign.Start)
            }

            // 联系人信息
            if (this.job.contactPerson || this.job.contactEmail || this.job.contactPhone) {
              Column() {
                Text('联系人')
                  .fontSize(18)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#000000')
                  .margin({ bottom: 12 })

                Column({ space: 8 }) {
                  if (this.job.contactPerson) {
                    this.InfoRow($r('sys.symbol.person'), '姓名', this.job.contactPerson)
                  }
                  if (this.job.contactEmail) {
                    this.InfoRow($r('sys.symbol.envelope'), '邮箱', this.job.contactEmail)
                  }
                  if (this.job.contactPhone) {
                    this.InfoRow($r('sys.symbol.phone'), '电话', this.job.contactPhone)
                  }
                }
              }
              .width('100%')
              .padding(20)
              .backgroundColor('#FFFFFF')
              .borderRadius(16)
              .margin({ bottom: 16 })
              .alignItems(HorizontalAlign.Start)
            }

            // 备注
            if (this.job.notes) {
              Column() {
                Text('备注')
                  .fontSize(18)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#000000')
                  .margin({ bottom: 12 })

                Text(this.job.notes)
                  .fontSize(14)
                  .fontColor('#333333')
                  .lineHeight(22)
              }
              .width('100%')
              .padding(20)
              .backgroundColor('#FFFFFF')
              .borderRadius(16)
              .margin({ bottom: 16 })
              .alignItems(HorizontalAlign.Start)
            }

            // 操作按钮
            Row({ space: 12 }) {
              Button('编辑')
                .layoutWeight(1)
                .height(50)
                .fontSize(16)
                .fontColor('#0088FF')
                .backgroundColor('#F0F8FF')
                .borderRadius(25)
                .onClick(() => {
                  // TODO: 编辑职位
                })

              Button('删除')
                .layoutWeight(1)
                .height(50)
                .fontSize(16)
                .fontColor('#FF3B30')
                .backgroundColor('#FFF0F0')
                .borderRadius(25)
                .onClick(() => {
                  this.showDeleteDialog = true;
                })
            }
            .width('100%')
            .margin({ top: 8, bottom: 40 })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 12 })
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#F7F7F7')
      } else {
        Column() {
          Text('职位不存在')
            .fontSize(16)
            .fontColor('#999999')
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#F7F7F7')
      }
    }
    .title('职位详情')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
    .bindSheet($$this.showStatusPicker, this.StatusPickerSheet(), {
      height: 300,
      showClose: true
    })
    .bindSheet($$this.showDeleteDialog, this.DeleteConfirmSheet(), {
      height: 200,
      showClose: true
    })
  }

  @Builder
  InfoRow(icon: Resource, label: string, value: string) {
    Row({ space: 12 }) {
      Image(icon)
        .width(18)
        .height(18)
        .fillColor('#999999')

      Text(label)
        .fontSize(14)
        .fontColor('#666666')
        .width(60)

      Text(value)
        .fontSize(14)
        .fontColor('#000000')
        .layoutWeight(1)
    }
    .width('100%')
  }

  @Builder
  InterviewCard(interview: Interview) {
    Row() {
      Column() {
        Text(interview.getTypeDisplayName())
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#000000')

        Row({ space: 8 }) {
          Text(interview.getShortDate())
            .fontSize(13)
            .fontColor('#666666')

          Text(interview.startTime)
            .fontSize(13)
            .fontColor('#0088FF')
        }
        .margin({ top: 4 })

        if (interview.location) {
          Text(interview.location)
            .fontSize(12)
            .fontColor('#999999')
            .margin({ top: 4 })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Text(InterviewStatusUtil.getDisplayName(interview.status))
        .fontSize(12)
        .fontColor('#666666')
        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
        .backgroundColor('#F0F0F0')
        .borderRadius(10)
    }
    .width('100%')
    .padding(12)
    .backgroundColor('#F8F8F8')
    .borderRadius(10)
    .margin({ bottom: 8 })
  }

  @Builder
  StatusPickerSheet() {
    Column() {
      Text('更改状态')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor('#000000')
        .margin({ top: 20, bottom: 20 })

      ForEach(JobStatusUtil.getAllStatuses(), (status: JobStatus) => {
        Row() {
          Circle()
            .width(12)
            .height(12)
            .fill(JobStatusUtil.getColor(status))
            .margin({ right: 12 })

          Text(JobStatusUtil.getDisplayName(status))
            .fontSize(16)
            .fontColor('#000000')
            .layoutWeight(1)

          if (this.job?.status === status) {
            Image($r('sys.symbol.checkmark'))
              .width(18)
              .height(18)
              .fillColor('#0088FF')
          }
        }
        .width('100%')
        .height(50)
        .padding({ left: 20, right: 20 })
        .onClick(() => {
          if (this.job) {
            dataManager.updateJobStatus(this.job.id, status);
            this.job.status = status;
            this.showStatusPicker = false;
          }
        })
      })
    }
    .width('100%')
  }

  @Builder
  DeleteConfirmSheet() {
    Column() {
      Text('确定删除这个职位吗？')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor('#000000')
        .margin({ top: 30, bottom: 30 })

      Row({ space: 16 }) {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .fontSize(16)
          .fontColor('#666666')
          .backgroundColor('#F0F0F0')
          .borderRadius(22)
          .onClick(() => {
            this.showDeleteDialog = false;
          })

        Button('删除')
          .layoutWeight(1)
          .height(44)
          .fontSize(16)
          .fontColor('#FFFFFF')
          .backgroundColor('#FF3B30')
          .borderRadius(22)
          .onClick(() => {
            if (this.job) {
              dataManager.deleteJob(this.job.id);
              router.back();
            }
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20 })
    }
    .width('100%')
  }

  formatDate(date: Date): string {
    return `${date.getFullYear()}-${(date.getMonth() + 1).toString().padStart(2, '0')}-${date.getDate().toString().padStart(2, '0')}`;
  }
}
