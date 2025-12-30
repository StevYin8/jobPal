import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { Interview, InterviewStatus, InterviewStatusUtil, InterviewResult, InterviewResultUtil, InterviewTypeUtil, InterviewType, JobStatus } from '../../models/Job';
import { dataManager } from '../../services/DataManager';

interface RouterParams {
  interviewId: string;
  jobId: string;
}

@Entry
@Component
struct InterviewDetailPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @State interview: Interview | null = null;
  @State jobId: string = '';
  @State showStatusSheet: boolean = false;
  @State showResultSheet: boolean = false;
  @State showDeleteDialog: boolean = false;
  @State showFeedbackSheet: boolean = false;
  @State feedbackText: string = '';
  @State showResultConfirmDialog: boolean = false;
  @State pendingResult: InterviewResult = InterviewResult.NONE;
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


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
            // 公司和职位信息卡片
            Column() {
              Row() {
                Column() {
                  Text(this.interview.companyName)
                    .fontSize(20)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(AppColors.TEXT_PRIMARY)

                  Text(this.interview.jobTitle)
                    .fontSize(14)
                    .fontColor(AppColors.TEXT_SECONDARY)
                    .margin({ top: 4 })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                // 面试类型标签
                Row({ space: 4 }) {
                  Text(this.getInterviewTypeIcon(this.interview.type))
                    .fontSize(12)
                    .fontColor('#FFFFFF')
                  Text(this.interview.getTypeDisplayName())
                    .fontSize(13)
                    .fontColor('#FFFFFF')
                }
                .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                .backgroundColor('#9333EA')
                .borderRadius(6)
              }
              .width('100%')

              // 状态标签
              Row({ space: 4 }) {
                Text('📅')
                  .fontSize(12)
                Text(InterviewStatusUtil.getDisplayName(this.interview.status))
                  .fontSize(13)
                  .fontColor(this.getStatusColor(this.interview.status))
              }
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .borderWidth(1)
              .borderColor(this.getStatusColor(this.interview.status))
              .borderRadius(6)
              .margin({ top: 12 })
              .onClick(() => {
                this.showStatusSheet = true;
              })
            }
            .width('100%')
            .padding(16)
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
            .margin({ bottom: 16 })
            .alignItems(HorizontalAlign.Start)

            // 面试时间卡片
            Column() {
              Row() {
                Text('面试时间')
                  .fontSize(17)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AppColors.TEXT_PRIMARY)

                Blank()

                Row({ space: 4 }) {
                  Text('📅')
                    .fontSize(14)
                  Text('添加到日历')
                    .fontSize(14)
                    .fontColor('#007AFF')
                }
              }
              .width('100%')
              .margin({ bottom: 16 })

              // 日期和时间分两列
              Row() {
                Column() {
                  Text('日期')
                    .fontSize(13)
                    .fontColor(AppColors.TEXT_TERTIARY)
                    .margin({ bottom: 8 })
                  Text(this.formatDateChinese(this.interview.date))
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(AppColors.TEXT_PRIMARY)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Column() {
                  Text('时间')
                    .fontSize(13)
                    .fontColor(AppColors.TEXT_TERTIARY)
                    .margin({ bottom: 8 })
                  Text(`${this.interview.startTime} - ${this.interview.endTime}`)
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(AppColors.TEXT_PRIMARY)
                }
                .alignItems(HorizontalAlign.End)
              }
              .width('100%')

              Divider()
                .color(AppColors.SEPARATOR)
                .margin({ top: 16, bottom: 16 })

              // 地点
              Column() {
                Text('地点')
                  .fontSize(13)
                  .fontColor(AppColors.TEXT_TERTIARY)
                  .margin({ bottom: 8 })
                Text(this.interview.location ? this.interview.location : '暂无地点')
                  .fontSize(15)
                  .fontColor(this.interview.location ? '#000000' : '#999999')
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            .padding(16)
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
            .margin({ bottom: 16 })

            // 面试准备卡片
            Column() {
              Text('面试准备')
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.TEXT_PRIMARY)
                .margin({ bottom: 12 })

              Text(this.interview.notes ? this.interview.notes : '无准备事项')
                .fontSize(15)
                .fontColor(this.interview.notes ? '#333333' : '#999999')
                .lineHeight(22)
            }
            .width('100%')
            .padding(16)
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
            .margin({ bottom: 16 })
            .alignItems(HorizontalAlign.Start)

            // 面试反馈卡片
            Column() {
              Text('面试反馈')
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.TEXT_PRIMARY)
                .margin({ bottom: 12 })

              Text(this.interview.feedback ? this.interview.feedback : '暂无反馈，面试完成后可添加反馈。')
                .fontSize(15)
                .fontColor(this.interview.feedback ? '#333333' : '#999999')
                .lineHeight(22)
            }
            .width('100%')
            .padding(16)
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
            .margin({ bottom: 16 })
            .alignItems(HorizontalAlign.Start)
            .onClick(() => {
              this.feedbackText = this.interview?.feedback || '';
              this.showFeedbackSheet = true;
            })

            // 面试结果操作按钮 - 仅在面试已完成但无结果时显示
            if (this.interview.status === InterviewStatus.COMPLETED && this.interview.result === InterviewResult.NONE) {
              Column() {
                Text('设置面试结果')
                  .fontSize(13)
                  .fontColor(AppColors.TEXT_TERTIARY)
                  .margin({ bottom: 12 })

                Row({ space: 12 }) {
                  // 通过按钮
                  Button('✓ 通过')
                    .layoutWeight(1)
                    .height(44)
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#FFFFFF')
                    .backgroundColor('#34C759')
                    .borderRadius(10)
                    .onClick(() => {
                      this.showResultConfirmAlertDialog(InterviewResult.SUCCESS);
                    })

                  // 未通过按钮
                  Button('✗ 未通过')
                    .layoutWeight(1)
                    .height(44)
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#FFFFFF')
                    .backgroundColor('#FF3B30')
                    .borderRadius(10)
                    .onClick(() => {
                      this.showResultConfirmAlertDialog(InterviewResult.FAILURE);
                    })
                }
                .width('100%')
              }
              .width('100%')
              .padding(16)
              .backgroundColor(AppColors.BACKGROUND_CARD)
              .borderRadius(12)
              .margin({ bottom: 16 })
              .alignItems(HorizontalAlign.Start)
            }

            // 已有结果时显示结果卡片，可点击撤回
            if (this.interview.result !== InterviewResult.NONE) {
              Column() {
                Row() {
                  Text('面试结果')
                    .fontSize(17)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(AppColors.TEXT_PRIMARY)

                  Blank()

                  Text('撤回')
                    .fontSize(14)
                    .fontColor('#007AFF')
                    .onClick(() => {
                      this.withdrawResult();
                    })
                }
                .width('100%')
                .margin({ bottom: 12 })

                Row({ space: 8 }) {
                  Text(this.interview.result === InterviewResult.SUCCESS ? '✓' : '✗')
                    .fontSize(16)
                    .fontColor(this.interview.result === InterviewResult.SUCCESS ? '#34C759' : '#FF3B30')

                  Text(InterviewResultUtil.getDisplayName(this.interview.result))
                    .fontSize(16)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.interview.result === InterviewResult.SUCCESS ? '#34C759' : '#FF3B30')
                }
                .padding({ left: 16, right: 16, top: 10, bottom: 10 })
                .backgroundColor(this.interview.result === InterviewResult.SUCCESS ? 'rgba(52, 199, 89, 0.1)' : 'rgba(255, 59, 48, 0.1)')
                .borderRadius(8)
              }
              .width('100%')
              .padding(16)
              .backgroundColor(AppColors.BACKGROUND_CARD)
              .borderRadius(12)
              .margin({ bottom: 16 })
              .alignItems(HorizontalAlign.Start)
            }

            // 删除面试按钮
            Button('删除面试')
              .width('100%')
              .height(50)
              .fontSize(16)
              .fontColor('#FF3B30')
              .backgroundColor(AppColors.BACKGROUND_CARD)
              .borderRadius(12)
              .margin({ bottom: 40 })
              .onClick(() => {
                this.showDeleteAlertDialog();
              })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 12 })
        }
        .width('100%')
        .height('100%')
        .backgroundColor(AppColors.BACKGROUND_TERTIARY)
      } else {
        Column() {
          Text('面试记录不存在')
            .fontSize(16)
            .fontColor(AppColors.TEXT_TERTIARY)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(AppColors.BACKGROUND_TERTIARY)
      }
    }
    .title('面试详情')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
    .menus([
      {
        value: '编辑',
        action: () => {
          this.editInterview();
        }
      }
    ])
    .bindSheet($$this.showStatusSheet, this.StatusSheet(), {
      height: 320,
      showClose: true
    })
    .bindSheet($$this.showResultSheet, this.ResultSheet(), {
      height: 280,
      showClose: true
    })
    .bindSheet($$this.showDeleteDialog, this.DeleteSheet(), {
      height: SheetSize.FIT_CONTENT,
      showClose: true,
      dragBar: true
    })
    .bindSheet($$this.showFeedbackSheet, this.FeedbackSheet(), {
      height: 350,
      showClose: true
    })
    .bindSheet($$this.showResultConfirmDialog, this.ResultConfirmSheet(), {
      height: SheetSize.FIT_CONTENT,
      showClose: true,
      dragBar: true
    })
  }

  getInterviewTypeIcon(type: InterviewType): string {
    switch (type) {
      case InterviewType.VIDEO:
        return '🎥';
      case InterviewType.PHONE:
        return '📞';
      case InterviewType.ONSITE:
        return '🏢';
      default:
        return '💼';
    }
  }

  formatDateChinese(date: Date): string {
    return `${date.getFullYear()}年${(date.getMonth() + 1)}月${date.getDate()}日`;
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
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ top: 20, bottom: 20 })

      TextArea({ placeholder: '输入面试反馈...', text: this.feedbackText })
        .width('90%')
        .height(120)
        .fontSize(14)
        .backgroundColor(AppColors.BACKGROUND_TERTIARY)
        .borderRadius(8)
        .onChange((value: string) => {
          this.feedbackText = value;
        })

      Row({ space: 16 }) {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .fontSize(16)
          .fontColor(AppColors.TEXT_SECONDARY)
          .backgroundColor(AppColors.BACKGROUND_TERTIARY)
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
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ top: 20, bottom: 20 })

      ForEach(this.getAllStatuses(), (status: InterviewStatus) => {
        Row() {
          Text(InterviewStatusUtil.getDisplayName(status))
            .fontSize(16)
            .fontColor(AppColors.TEXT_PRIMARY)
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
        .fontColor(AppColors.TEXT_PRIMARY)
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
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ top: 30, bottom: 30 })

      Row({ space: 16 }) {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .fontSize(16)
          .fontColor(AppColors.TEXT_SECONDARY)
          .backgroundColor(AppColors.BACKGROUND_TERTIARY)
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
          .onClick(async () => {
            if (this.interview) {
              const jobId = this.interview.jobId || this.jobId;
              if (jobId) {
                await dataManager.deleteInterview(jobId, this.interview.id);
                router.back();
              }
            }
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20 })
    }
    .width('100%')
  }

  // 显示删除确认对话框
  showDeleteAlertDialog(): void {
    AlertDialog.show({
      title: '删除面试',
      message: '确定删除这条面试记录吗？',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        action: () => {
          // 取消操作
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: '#FF3B30',
        action: async () => {
          if (this.interview) {
            const jobId = this.interview.jobId || this.jobId;
            if (jobId) {
              await dataManager.deleteInterview(jobId, this.interview.id);
              router.back();
            }
          }
        }
      }
    });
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

  @Builder
  ResultConfirmSheet() {
    Column() {
      Text('确认面试结果')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ top: 20, bottom: 16 })

      Text(`确定将面试结果设置为「${this.pendingResult === InterviewResult.SUCCESS ? '通过' : '未通过'}」吗？`)
        .fontSize(15)
        .fontColor(AppColors.TEXT_SECONDARY)
        .margin({ bottom: 24 })

      Row({ space: 16 }) {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .fontSize(16)
          .fontColor(AppColors.TEXT_SECONDARY)
          .backgroundColor(AppColors.BACKGROUND_TERTIARY)
          .borderRadius(22)
          .onClick(() => {
            this.showResultConfirmDialog = false;
          })

        Button('确定')
          .layoutWeight(1)
          .height(44)
          .fontSize(16)
          .fontColor('#FFFFFF')
          .backgroundColor(this.pendingResult === InterviewResult.SUCCESS ? '#34C759' : '#FF3B30')
          .borderRadius(22)
          .onClick(() => {
            this.setInterviewResult(this.pendingResult);
            this.showResultConfirmDialog = false;
          })
      }
      .width('90%')
    }
    .width('100%')
  }

  // 显示面试结果确认对话框
  showResultConfirmAlertDialog(result: InterviewResult): void {
    AlertDialog.show({
      title: '确认面试结果',
      message: `确定将面试结果设置为「${result === InterviewResult.SUCCESS ? '通过' : '未通过'}」吗？`,
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        action: () => {
          // 取消操作
        }
      },
      secondaryButton: {
        value: '确定',
        fontColor: result === InterviewResult.SUCCESS ? '#34C759' : '#FF3B30',
        action: () => {
          this.setInterviewResult(result);
        }
      }
    });
  }

  async setInterviewResult(result: InterviewResult): Promise<void> {
    if (this.interview) {
      this.interview.result = result;
      this.interview.status = InterviewStatus.COMPLETED;
      await dataManager.updateInterview(this.jobId, this.interview);

      // 如果面试失败，自动更新职位状态为rejected
      if (result === InterviewResult.FAILURE) {
        const job = dataManager.getJobById(this.jobId);
        if (job) {
          job.status = JobStatus.REJECTED;
          job.statusUpdatedAt = new Date();
          await dataManager.updateJob(job);
        }
      }
    }
  }

  async withdrawResult(): Promise<void> {
    if (this.interview) {
      const previousResult = this.interview.result;
      this.interview.result = InterviewResult.NONE;
      await dataManager.updateInterview(this.jobId, this.interview);

      // 如果之前是失败状态，恢复职位状态为面试中
      if (previousResult === InterviewResult.FAILURE) {
        const job = dataManager.getJobById(this.jobId);
        if (job && job.status === JobStatus.REJECTED) {
          job.status = JobStatus.INTERVIEWING;
          job.statusUpdatedAt = new Date();
          await dataManager.updateJob(job);
        }
      }
    }
  }
}
