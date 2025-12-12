import { router } from '@kit.ArkUI';
import { Interview, InterviewStatus, InterviewStatusUtil, InterviewResult, InterviewResultUtil, InterviewTypeUtil } from '../../models/Job';
import { dataManager } from '../../services/DataManager';

interface RouterParams {
  interviewId: string;
  jobId: string;
}

@Entry
@Component
struct InterviewDetailPageEntry {
  @State interview: Interview | null = null;
  @State jobId: string = '';
  @State showStatusSheet: boolean = false;
  @State showResultSheet: boolean = false;
  @State showDeleteDialog: boolean = false;
  @State showFeedbackSheet: boolean = false;
  @State feedbackText: string = '';

  aboutToAppear(): void {
    const params = router.getParams() as RouterParams;
    if (params) {
      this.jobId = params.jobId || '';
      if (params.interviewId) {
        this.interview = dataManager.getInterviewById(params.interviewId) ?? null;
      }
    }
  }

  build() {
    Navigation() {
      if (this.interview) {
        Scroll() {
          Column() {
            // 面试信息卡片
            Column() {
              Row() {
                Column() {
                  Text(this.interview.companyName)
                    .fontSize(22)
                    .fontWeight(FontWeight.Bold)
                    .fontColor('#000000')

                  Text(this.interview.jobTitle)
                    .fontSize(15)
                    .fontColor('#666666')
                    .margin({ top: 4 })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Text(InterviewStatusUtil.getDisplayName(this.interview.status))
                  .fontSize(13)
                  .fontColor('#FFFFFF')
                  .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                  .backgroundColor(this.getStatusColor(this.interview.status))
                  .borderRadius(14)
                  .onClick(() => {
                    this.showStatusSheet = true;
                  })
              }
              .width('100%')

              // 面试类型
              Row({ space: 12 }) {
                Text('🎯')
                  .fontSize(16)
                Text('类型')
                  .fontSize(14)
                  .fontColor('#666666')
                  .width(60)
                Text(this.interview.getTypeDisplayName())
                  .fontSize(14)
                  .fontColor('#000000')
                  .layoutWeight(1)
              }
              .width('100%')
              .margin({ top: 20 })

              // 面试时间
              Row({ space: 12 }) {
                Text('📅')
                  .fontSize(16)
                Text('时间')
                  .fontSize(14)
                  .fontColor('#666666')
                  .width(60)
                Text(`${this.formatDate(this.interview.date)} ${this.interview.startTime} - ${this.interview.endTime}`)
                  .fontSize(14)
                  .fontColor('#000000')
                  .layoutWeight(1)
              }
              .width('100%')
              .margin({ top: 12 })

              // 面试地点
              if (this.interview.location) {
                Row({ space: 12 }) {
                  Text('📍')
                    .fontSize(16)
                  Text('地点')
                    .fontSize(14)
                    .fontColor('#666666')
                    .width(60)
                  Text(this.interview.location)
                    .fontSize(14)
                    .fontColor('#0088FF')
                    .layoutWeight(1)
                }
                .width('100%')
                .margin({ top: 12 })
              }

              // 面试结果
              Row({ space: 12 }) {
                Text('📊')
                  .fontSize(16)
                Text('结果')
                  .fontSize(14)
                  .fontColor('#666666')
                  .width(60)
                Text(InterviewResultUtil.getDisplayName(this.interview.result))
                  .fontSize(14)
                  .fontColor(this.getResultColor(this.interview.result))
                  .layoutWeight(1)
                  .onClick(() => {
                    this.showResultSheet = true;
                  })
              }
              .width('100%')
              .margin({ top: 12 })
            }
            .width('100%')
            .padding(20)
            .backgroundColor('#FFFFFF')
            .borderRadius(16)
            .margin({ bottom: 16 })

            // 备注
            if (this.interview.notes) {
              Column() {
                Text('备注')
                  .fontSize(18)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#000000')
                  .margin({ bottom: 12 })

                Text(this.interview.notes)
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

            // 面试反馈
            Column() {
              Row() {
                Text('面试反馈')
                  .fontSize(18)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#000000')

                Blank()

                Text('编辑')
                  .fontSize(14)
                  .fontColor('#007AFF')
                  .onClick(() => {
                    this.feedbackText = this.interview?.feedback || '';
                    this.showFeedbackSheet = true;
                  })
              }
              .width('100%')
              .margin({ bottom: 12 })

              if (this.interview.feedback) {
                Text(this.interview.feedback)
                  .fontSize(14)
                  .fontColor('#333333')
                  .lineHeight(22)
              } else {
                Text('暂无反馈，点击编辑添加')
                  .fontSize(14)
                  .fontColor('#999999')
              }
            }
            .width('100%')
            .padding(20)
            .backgroundColor('#FFFFFF')
            .borderRadius(16)
            .margin({ bottom: 16 })
            .alignItems(HorizontalAlign.Start)

            // 操作按钮
            Column({ space: 12 }) {
              // 编辑面试按钮
              Button('编辑面试')
                .width('100%')
                .height(50)
                .fontSize(16)
                .fontColor('#FFFFFF')
                .backgroundColor('#007AFF')
                .borderRadius(25)
                .onClick(() => {
                  this.editInterview();
                })

              // 更新状态按钮
              Button('更新状态')
                .width('100%')
                .height(50)
                .fontSize(16)
                .fontColor('#007AFF')
                .backgroundColor('#F0F8FF')
                .borderRadius(25)
                .onClick(() => {
                  this.showStatusSheet = true;
                })

              // 设置结果按钮
              Button('设置面试结果')
                .width('100%')
                .height(50)
                .fontSize(16)
                .fontColor('#FF9500')
                .backgroundColor('#FFF8F0')
                .borderRadius(25)
                .onClick(() => {
                  this.showResultSheet = true;
                })

              // 删除按钮
              Button('删除面试')
                .width('100%')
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
          Text('面试记录不存在')
            .fontSize(16)
            .fontColor('#999999')
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#F7F7F7')
      }
    }
    .title('面试详情')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
    .bindSheet($$this.showStatusSheet, this.StatusSheet(), {
      height: 320,
      showClose: true
    })
    .bindSheet($$this.showResultSheet, this.ResultSheet(), {
      height: 280,
      showClose: true
    })
    .bindSheet($$this.showDeleteDialog, this.DeleteSheet(), {
      height: 200,
      showClose: true
    })
    .bindSheet($$this.showFeedbackSheet, this.FeedbackSheet(), {
      height: 350,
      showClose: true
    })
  }

  editInterview(): void {
    if (this.interview) {
      router.pushUrl({
        url: 'pages/dashboard/AddInterviewPage',
        params: {
          jobId: this.jobId,
          companyName: this.interview.companyName,
          position: this.interview.jobTitle,
          interviewId: this.interview.id,
          isEdit: true
        }
      });
    }
  }

  @Builder
  FeedbackSheet() {
    Column() {
      Text('编辑面试反馈')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor('#000000')
        .margin({ top: 20, bottom: 20 })

      TextArea({ placeholder: '输入面试反馈...', text: this.feedbackText })
        .width('90%')
        .height(120)
        .fontSize(14)
        .backgroundColor('#F5F5F5')
        .borderRadius(8)
        .onChange((value: string) => {
          this.feedbackText = value;
        })

      Row({ space: 16 }) {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .fontSize(16)
          .fontColor('#666666')
          .backgroundColor('#F0F0F0')
          .borderRadius(22)
          .onClick(() => {
            this.showFeedbackSheet = false;
          })

        Button('保存')
          .layoutWeight(1)
          .height(44)
          .fontSize(16)
          .fontColor('#FFFFFF')
          .backgroundColor('#007AFF')
          .borderRadius(22)
          .onClick(() => {
            this.saveFeedback();
          })
      }
      .width('90%')
      .margin({ top: 20 })
    }
    .width('100%')
  }

  async saveFeedback(): Promise<void> {
    if (this.interview) {
      this.interview.feedback = this.feedbackText;
      await dataManager.updateInterview(this.jobId, this.interview);
      this.showFeedbackSheet = false;
    }
  }

  @Builder
  StatusSheet() {
    Column() {
      Text('更新面试状态')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor('#000000')
        .margin({ top: 20, bottom: 20 })

      ForEach(this.getAllStatuses(), (status: InterviewStatus) => {
        Row() {
          Text(InterviewStatusUtil.getDisplayName(status))
            .fontSize(16)
            .fontColor('#000000')
            .layoutWeight(1)

          if (this.interview?.status === status) {
            Text('✓')
              .fontSize(18)
              .fontColor('#007AFF')
          }
        }
        .width('100%')
        .height(50)
        .padding({ left: 20, right: 20 })
        .onClick(() => {
          if (this.interview) {
            this.interview.status = status;
            dataManager.updateInterview(this.jobId, this.interview);
            this.showStatusSheet = false;
          }
        })
      })
    }
    .width('100%')
  }

  @Builder
  ResultSheet() {
    Column() {
      Text('设置面试结果')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor('#000000')
        .margin({ top: 20, bottom: 20 })

      ForEach(this.getAllResults(), (result: InterviewResult) => {
        Row() {
          Text(InterviewResultUtil.getDisplayName(result))
            .fontSize(16)
            .fontColor(this.getResultColor(result))
            .layoutWeight(1)

          if (this.interview?.result === result) {
            Text('✓')
              .fontSize(18)
              .fontColor('#007AFF')
          }
        }
        .width('100%')
        .height(50)
        .padding({ left: 20, right: 20 })
        .onClick(() => {
          if (this.interview) {
            this.interview.result = result;
            dataManager.updateInterview(this.jobId, this.interview);
            this.showResultSheet = false;
          }
        })
      })
    }
    .width('100%')
  }

  @Builder
  DeleteSheet() {
    Column() {
      Text('确定删除这条面试记录吗？')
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
            if (this.interview) {
              dataManager.deleteInterview(this.jobId, this.interview.id);
              router.back();
            }
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20 })
    }
    .width('100%')
  }

  getAllStatuses(): InterviewStatus[] {
    return [
      InterviewStatus.SCHEDULED,
      InterviewStatus.COMPLETED,
      InterviewStatus.CANCELED,
      InterviewStatus.RESCHEDULED
    ];
  }

  getAllResults(): InterviewResult[] {
    return [
      InterviewResult.NONE,
      InterviewResult.PENDING,
      InterviewResult.SUCCESS,
      InterviewResult.FAILURE
    ];
  }

  getStatusColor(status: InterviewStatus): string {
    switch (status) {
      case InterviewStatus.SCHEDULED:
        return '#007AFF';
      case InterviewStatus.COMPLETED:
        return '#34C759';
      case InterviewStatus.CANCELED:
        return '#FF3B30';
      case InterviewStatus.RESCHEDULED:
        return '#FF9500';
      default:
        return '#999999';
    }
  }

  getResultColor(result: InterviewResult): string {
    switch (result) {
      case InterviewResult.SUCCESS:
        return '#34C759';
      case InterviewResult.FAILURE:
        return '#FF3B30';
      case InterviewResult.PENDING:
        return '#FF9500';
      default:
        return '#999999';
    }
  }

  formatDate(date: Date): string {
    const year = date.getFullYear();
    const month = (date.getMonth() + 1).toString().padStart(2, '0');
    const day = date.getDate().toString().padStart(2, '0');
    const weekDays = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
    const weekDay = weekDays[date.getDay()];
    return `${year}-${month}-${day} ${weekDay}`;
  }
}
