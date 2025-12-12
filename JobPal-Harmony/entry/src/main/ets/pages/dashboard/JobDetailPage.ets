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
  @State showMapSheet: boolean = false;

  @State jobId: string = '';

  aboutToAppear(): void {
    const params = router.getParams() as RouterParams;
    if (params && params.jobId) {
      this.jobId = params.jobId;
      this.job = dataManager.getJobById(params.jobId) ?? null;
    }
  }

  onPageShow(): void {
    // 刷新数据，确保编辑后返回能看到更新
    if (this.jobId) {
      this.job = dataManager.getJobById(this.jobId) ?? null;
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
                  Text(this.job.isFavorite ? '❤️' : '🩶')
                  .fontSize(18)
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
                  this.InfoRowText('💰', '薪资', this.job.salary)
                }
                if (this.job.location) {
                  Row({ space: 12 }) {
                    Text('📍')
                      .fontSize(16)
                    Text('地点')
                      .fontSize(14)
                      .fontColor('#666666')
                      .width(60)
                    Text(this.job.location)
                      .fontSize(14)
                      .fontColor('#0088FF')
                      .layoutWeight(1)
                      .decoration({ type: TextDecorationType.Underline })
                      .onClick(() => {
                        this.showMapSheet = true;
                      })
                  }
                  .width('100%')
                }
                if (this.job.applicationDate) {
                  this.InfoRowText('📅', '投递日期', this.formatDate(this.job.applicationDate))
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
                    Text('+')
                      .fontSize(14)
                      .fontColor('#0088FF')
                    Text('添加')
                      .fontSize(14)
                      .fontColor('#0088FF')
                  }
                }
                .backgroundColor(Color.Transparent)
                .onClick(() => {
                  if (this.job) {
                    router.pushUrl({
                      url: 'pages/dashboard/AddInterviewPage',
                      params: {
                        jobId: this.job.id,
                        companyName: this.job.companyName,
                        position: this.job.position
                      }
                    });
                  }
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
                    this.InfoRowText('👤', '姓名', this.job.contactPerson)
                  }
                  if (this.job.contactEmail) {
                    this.InfoRowText('✉️', '邮箱', this.job.contactEmail)
                  }
                  if (this.job.contactPhone) {
                    this.InfoRowText('📞', '电话', this.job.contactPhone)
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

            // AI功能入口
            if (this.job.description) {
              Column() {
                Text('AI 功能')
                  .fontSize(18)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#000000')
                  .margin({ bottom: 12 })

                Row({ space: 12 }) {
                  Button() {
                    Row({ space: 6 }) {
                      Text('✨')
                        .fontSize(16)
                      Text('JD匹配分析')
                        .fontSize(14)
                        .fontColor('#FFFFFF')
                    }
                  }
                  .layoutWeight(1)
                  .height(44)
                  .backgroundColor('#007AFF')
                  .borderRadius(22)
                  .onClick(() => {
                    if (this.job) {
                      router.pushUrl({
                        url: 'pages/ai/JDMatchPage',
                        params: {
                          jobId: this.job.id,
                          jobDescription: this.job.description
                        }
                      });
                    }
                  })

                  Button() {
                    Row({ space: 6 }) {
                      Text('🤖')
                        .fontSize(16)
                      Text('AI对话')
                        .fontSize(14)
                        .fontColor('#007AFF')
                    }
                  }
                  .layoutWeight(1)
                  .height(44)
                  .backgroundColor('#F0F8FF')
                  .borderRadius(22)
                  .onClick(() => {
                    router.pushUrl({
                      url: 'pages/ai/AIChatPage'
                    });
                  })
                }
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
                  if (this.job) {
                    router.pushUrl({
                      url: 'pages/dashboard/AddJobPage',
                      params: {
                        jobId: this.job.id,
                        isEdit: true
                      }
                    });
                  }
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
    .bindSheet($$this.showMapSheet, this.MapSelectionSheet(), {
      height: 280,
      showClose: true
    })
  }

  @Builder
  InfoRowText(iconText: string, label: string, value: string) {
    Row({ space: 12 }) {
      Text(iconText)
        .fontSize(16)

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
            Text('✓')
              .fontSize(18)
              .fontColor('#0088FF')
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

  @Builder
  MapSelectionSheet() {
    Column() {
      Text('选择地图')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor('#000000')
        .margin({ top: 20, bottom: 20 })

      Column({ space: 12 }) {
        Button('高德地图')
          .width('90%')
          .height(50)
          .fontSize(16)
          .fontColor('#FFFFFF')
          .backgroundColor('#007AFF')
          .borderRadius(25)
          .onClick(() => {
            this.openAmap();
            this.showMapSheet = false;
          })

        Button('百度地图')
          .width('90%')
          .height(50)
          .fontSize(16)
          .fontColor('#FFFFFF')
          .backgroundColor('#3385FF')
          .borderRadius(25)
          .onClick(() => {
            this.openBaiduMap();
            this.showMapSheet = false;
          })

        Button('取消')
          .width('90%')
          .height(50)
          .fontSize(16)
          .fontColor('#666666')
          .backgroundColor('#F0F0F0')
          .borderRadius(25)
          .onClick(() => {
            this.showMapSheet = false;
          })
      }
    }
    .width('100%')
  }

  openAmap(): void {
    if (this.job?.location) {
      const address = encodeURIComponent(this.job.location);
      // 鸿蒙系统打开高德地图网页版
      // TODO: 使用 want 打开高德地图App
      console.info(`Opening Amap with address: ${address}`);
    }
  }

  openBaiduMap(): void {
    if (this.job?.location) {
      const address = encodeURIComponent(this.job.location);
      // 鸿蒙系统打开百度地图网页版
      // TODO: 使用 want 打开百度地图App
      console.info(`Opening Baidu Map with address: ${address}`);
    }
  }

  formatDate(date: Date): string {
    return `${date.getFullYear()}-${(date.getMonth() + 1).toString().padStart(2, '0')}-${date.getDate().toString().padStart(2, '0')}`;
  }
}
