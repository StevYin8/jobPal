import { router } from '@kit.ArkUI';
import { Job, JobStatus, JobStatusUtil, Interview, InterviewTypeUtil, InterviewStatusUtil, InterviewStatus, InterviewResult, InterviewResultUtil } from '../../models/Job';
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
  @State showResultConfirmDialog: boolean = false;
  @State pendingResult: InterviewResult = InterviewResult.NONE;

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
            // 公司信息卡片 - iOS风格
            Row() {
              // 公司首字母头像
              Column() {
                Text(this.job.companyName.slice(0, 1).toUpperCase())
                  .fontSize(28)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
              }
              .width(60)
              .height(60)
              .backgroundColor('#34C759')
              .borderRadius(16)
              .justifyContent(FlexAlign.Center)

              Column() {
                Text(this.job.companyName)
                  .fontSize(22)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#000000')

                Text(this.job.position)
                  .fontSize(16)
                  .fontColor('#8E8E93')
                  .margin({ top: 4 })
              }
              .alignItems(HorizontalAlign.Start)
              .margin({ left: 16 })
              .layoutWeight(1)

              // AI分析按钮 - 简历匹配分析
              Column() {
                Text('✨')
                  .fontSize(20)
              }
              .width(44)
              .height(44)
              .linearGradient({
                direction: GradientDirection.RightBottom,
                colors: [['#A78BFA', 0], ['#EC4899', 1]]
              })
              .borderRadius(12)
              .justifyContent(FlexAlign.Center)
              .onClick(() => {
                router.pushUrl({
                  url: 'pages/ai/JDMatchPage',
                  params: {
                    jobId: this.job?.id,
                    jobDescription: this.job?.description || ''
                  }
                });
              })
            }
            .width('100%')
            .padding(16)
            .backgroundColor('#FFFFFF')
            .borderRadius(12)
            .margin({ bottom: 16 })

            // 状态标签 - 动态显示当前状态
            Row() {
              Text(this.getStatusIcon(this.job.status))
                .fontSize(14)
                .fontColor(this.getStatusColor(this.job.status))
              Text(` ${JobStatusUtil.getDisplayName(this.job.status)}`)
                .fontSize(14)
                .fontColor(this.getStatusColor(this.job.status))
            }
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .backgroundColor(this.getStatusBgColor(this.job.status))
            .borderRadius(12)
            .margin({ bottom: 16 })
            .onClick(() => {
              this.showStatusPicker = true;
            })

            // 申请进度 - iOS风格可交互滑块
            Column() {
              Text('申请进度')
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor('#000000')
                .margin({ bottom: 16 })

              Row() {
                ForEach(['意愿', '申请', '面试', '录用'], (label: string, index: number) => {
                  Row() {
                    // 可点击的圆点
                    Circle()
                      .width(this.getStatusIndex(this.job!.status) >= index ? 14 : 10)
                      .height(this.getStatusIndex(this.job!.status) >= index ? 14 : 10)
                      .fill(this.getStatusIndex(this.job!.status) >= index ? (index === 0 ? '#FF9500' : '#007AFF') : '#D1D1D6')
                      .onClick(() => {
                        this.updateJobStatus(index);
                      })

                    if (index < 3) {
                      Row()
                        .layoutWeight(1)
                        .height(3)
                        .backgroundColor(this.getStatusIndex(this.job!.status) > index ? '#007AFF' : '#D1D1D6')
                    }
                  }
                  .layoutWeight(index < 3 ? 1 : 0)
                })
              }
              .width('100%')

              Row() {
                ForEach(['意愿', '申请', '面试', '录用'], (label: string, index: number) => {
                  Text(label)
                    .fontSize(12)
                    .fontColor(this.getStatusIndex(this.job!.status) >= index ? '#007AFF' : '#8E8E93')
                    .fontWeight(this.getStatusIndex(this.job!.status) === index ? FontWeight.Medium : FontWeight.Normal)
                    .layoutWeight(1)
                    .textAlign(index === 0 ? TextAlign.Start : (index === 3 ? TextAlign.End : TextAlign.Center))
                    .onClick(() => {
                      this.updateJobStatus(index);
                    })
                })
              }
              .width('100%')
              .margin({ top: 8 })

              Text('点击圆点或文字可更改状态')
                .fontSize(12)
                .fontColor('#C7C7CC')
                .margin({ top: 12 })
            }
            .width('100%')
            .padding(16)
            .backgroundColor('#FFFFFF')
            .borderRadius(12)
            .margin({ bottom: 16 })
            .alignItems(HorizontalAlign.Start)

            // 薪资范围 - iOS风格（仅在有薪资时显示）
            if (this.job.salary && this.job.salary.length > 0) {
              Column() {
                Text('薪资范围')
                  .fontSize(17)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#000000')
                  .margin({ bottom: 12 })

                Text(this.job.salary)
                  .fontSize(24)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#007AFF')
              }
              .width('100%')
              .padding(16)
              .backgroundColor('#FFFFFF')
              .borderRadius(12)
              .margin({ bottom: 16 })
              .alignItems(HorizontalAlign.Start)
            }

            // 工作地点 - iOS风格（仅在有地点时显示）
            if (this.job.location && this.job.location.length > 0) {
              Column() {
                Row() {
                  Text('工作地点')
                    .fontSize(17)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#000000')

                  Blank()

                  // 导航按钮 - 仅在线下地址时显示
                  if (this.isOfflineLocation()) {
                    Row({ space: 4 }) {
                      Text('📍')
                        .fontSize(12)
                      Text('导航')
                        .fontSize(14)
                        .fontColor('#007AFF')
                    }
                    .onClick(() => {
                      this.showMapSheet = true;
                    })
                  }
                }
                .width('100%')
                .margin({ bottom: 12 })

                Row({ space: 12 }) {
                  Text('📍')
                    .fontSize(16)

                  Text(this.job.location)
                    .fontSize(16)
                    .fontColor('#000000')
                    .layoutWeight(1)
                }
              }
              .width('100%')
              .padding(16)
              .backgroundColor('#FFFFFF')
              .borderRadius(12)
              .margin({ bottom: 16 })
              .alignItems(HorizontalAlign.Start)
            }

            // 面试记录 - iOS风格
            Column() {
              Row() {
                Text('面试记录')
                  .fontSize(17)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#000000')

                Blank()

                Text('添加面试')
                  .fontSize(15)
                  .fontColor('#007AFF')
                  .onClick(() => {
                    router.pushUrl({
                      url: 'pages/dashboard/AddInterviewPage',
                      params: {
                        jobId: this.job?.id,
                        companyName: this.job?.companyName,
                        position: this.job?.position
                      }
                    });
                  })
              }
              .width('100%')
              .margin({ bottom: 16 })

              if (this.job.interviews.length === 0) {
                Column() {
                  Image($r('sys.symbol.calendar_badge_plus'))
                    .width(40)
                    .height(40)
                    .fillColor('#C7C7CC')

                  Text('暂无面试记录')
                    .fontSize(15)
                    .fontColor('#8E8E93')
                    .margin({ top: 12 })
                }
                .width('100%')
                .padding({ top: 24, bottom: 24 })
              } else {
                ForEach(this.job.interviews, (interview: Interview) => {
                  this.InterviewCard(interview)
                })
              }
            }
            .width('100%')
            .padding(16)
            .backgroundColor('#FFFFFF')
            .borderRadius(12)
            .margin({ bottom: 16 })
            .alignItems(HorizontalAlign.Start)

            // 标记面试完成按钮 - 仅在有未完成面试时显示
            if (this.hasScheduledInterviews()) {
              Button('✓ 标记面试已完成')
                .width('100%')
                .height(48)
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor('#FFFFFF')
                .backgroundColor('#A78BFA')
                .borderRadius(10)
                .margin({ bottom: 16 })
                .onClick(() => {
                  this.markLatestInterviewAsCompleted();
                })
            }

            // 面试结果按钮 - 仅在有等待结果的面试时显示
            if (this.hasCompletedInterviewsAwaitingResult()) {
              Column() {
                Text('设置面试结果')
                  .fontSize(13)
                  .fontColor('#999999')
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
                      this.pendingResult = InterviewResult.SUCCESS;
                      this.showResultConfirmDialog = true;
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
                      this.pendingResult = InterviewResult.FAILURE;
                      this.showResultConfirmDialog = true;
                    })
                }
                .width('100%')
              }
              .width('100%')
              .padding(16)
              .backgroundColor('#FFFFFF')
              .borderRadius(12)
              .margin({ bottom: 16 })
              .alignItems(HorizontalAlign.Start)
            }

            // 简历卡片 - iOS风格
            Column() {
              Row() {
                Text('简历')
                  .fontSize(17)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#000000')

                Blank()

                Text('更换')
                  .fontSize(15)
                  .fontColor('#007AFF')
              }
              .width('100%')
              .margin({ bottom: 16 })

              Row() {
                // 简历头像
                Column() {
                  Image($r('sys.symbol.doc_text'))
                    .width(28)
                    .height(28)
                    .fillColor('#007AFF')
                }
                .width(56)
                .height(56)
                .backgroundColor('#E1F0FF')
                .borderRadius(12)
                .justifyContent(FlexAlign.Center)
                .margin({ right: 12 })

                Column() {
                  Text('StevYin')
                    .fontSize(16)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#000000')
                  Text(`最后更新：${this.formatDateChinese(new Date())}`)
                    .fontSize(13)
                    .fontColor('#8E8E93')
                    .margin({ top: 4 })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Text('预览')
                  .fontSize(15)
                  .fontColor('#007AFF')
              }
              .width('100%')
            }
            .width('100%')
            .padding(16)
            .backgroundColor('#FFFFFF')
            .borderRadius(12)
            .margin({ bottom: 16 })

            // 职位描述
            Column() {
              Text('职位描述')
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor('#000000')
                .margin({ bottom: 16 })

              if (this.job.description) {
                Text(this.job.description)
                  .fontSize(15)
                  .fontColor('#333333')
                  .lineHeight(24)
              } else {
                Text('暂无职位描述')
                  .fontSize(15)
                  .fontColor('#8E8E93')
              }
            }
            .width('100%')
            .padding(16)
            .backgroundColor('#FFFFFF')
            .borderRadius(12)
            .margin({ bottom: 16 })
            .alignItems(HorizontalAlign.Start)

            // 职位链接 - iOS风格
            Column() {
              Text('职位链接')
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor('#000000')
                .margin({ bottom: 12 })

              if (this.job.jobUrl) {
                Row() {
                  Column() {
                    Image($r('sys.symbol.link'))
                      .width(16)
                      .height(16)
                      .fillColor('#007AFF')
                  }
                  .width(32)
                  .height(32)
                  .backgroundColor('#E1F0FF')
                  .borderRadius(8)
                  .justifyContent(FlexAlign.Center)
                  .margin({ right: 12 })

                  Text(this.job.jobUrl)
                    .fontSize(15)
                    .fontColor('#007AFF')
                    .layoutWeight(1)
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })

                  Image($r('sys.symbol.arrow_up_right'))
                    .width(14)
                    .height(14)
                    .fillColor('#007AFF')
                    .margin({ left: 8 })
                }
                .width('100%')
                .padding(12)
                .backgroundColor('#F2F2F7')
                .borderRadius(10)
              } else {
                Text('暂无链接')
                  .fontSize(15)
                  .fontColor('#8E8E93')
              }
            }
            .width('100%')
            .padding(16)
            .backgroundColor('#FFFFFF')
            .borderRadius(12)
            .margin({ bottom: 16 })
            .alignItems(HorizontalAlign.Start)

            // 备注
            Column() {
              Text('备注')
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor('#000000')
                .margin({ bottom: 12 })

              Text(this.job.notes ? this.job.notes : '无备注')
                .fontSize(15)
                .fontColor(this.job.notes ? '#333333' : '#8E8E93')
                .lineHeight(22)
            }
            .width('100%')
            .padding(16)
            .backgroundColor('#FFFFFF')
            .borderRadius(12)
            .margin({ bottom: 16 })
            .alignItems(HorizontalAlign.Start)

            // 删除按钮
            Button('删除职位')
              .width('100%')
              .height(50)
              .fontSize(16)
              .fontColor('#FF3B30')
              .backgroundColor('#FFFFFF')
              .borderRadius(12)
              .margin({ bottom: 40 })
              .onClick(() => {
                this.showDeleteDialog = true;
              })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 12 })
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#F2F2F7')
      } else {
        Column() {
          Text('职位不存在')
            .fontSize(16)
            .fontColor('#8E8E93')
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#F2F2F7')
      }
    }
    .title('职位详情')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
    .menus([
      {
        value: '编辑',
        action: () => {
          if (this.job) {
            router.pushUrl({
              url: 'pages/dashboard/AddJobPage',
              params: {
                jobId: this.job.id,
                isEdit: true
              }
            });
          }
        }
      }
    ])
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
    .bindSheet($$this.showResultConfirmDialog, this.ResultConfirmSheet(), {
      height: 220,
      showClose: true
    })
  }

  getStatusBannerText(status: JobStatus): string {
    switch (status) {
      case JobStatus.APPLIED:
        return '已投递 · 等待回复';
      case JobStatus.INTERVIEWING:
        return '标记面试结果为已完成 · 等结果';
      case JobStatus.OFFER:
        return '已收到Offer · 待确认';
      case JobStatus.REJECTED:
        return '已被拒绝';
      default:
        return '点击更新状态';
    }
  }

  formatDateChinese(date: Date): string {
    return `${date.getFullYear()}年${(date.getMonth() + 1).toString().padStart(2, '0')}月${date.getDate().toString().padStart(2, '0')}日`;
  }

  getStatusIndex(status: JobStatus): number {
    const statusOrder = [JobStatus.WISHLIST, JobStatus.APPLIED, JobStatus.INTERVIEWING, JobStatus.OFFER];
    return statusOrder.indexOf(status);
  }

  updateJobStatus(index: number): void {
    const statusOrder = [JobStatus.WISHLIST, JobStatus.APPLIED, JobStatus.INTERVIEWING, JobStatus.OFFER];
    if (index >= 0 && index < statusOrder.length && this.job) {
      const newStatus = statusOrder[index];
      dataManager.updateJobStatus(this.job.id, newStatus);
      this.job = dataManager.getJobById(this.job.id) ?? null;
    }
  }

  getStatusIcon(status: JobStatus): string {
    switch (status) {
      case JobStatus.WISHLIST: return '☆';
      case JobStatus.APPLIED: return '📤';
      case JobStatus.INTERVIEWING: return '💬';
      case JobStatus.OFFER: return '🎉';
      case JobStatus.REJECTED: return '❌';
      default: return '•';
    }
  }

  getStatusColor(status: JobStatus): string {
    switch (status) {
      case JobStatus.WISHLIST: return '#FF9500';
      case JobStatus.APPLIED: return '#5856D6';
      case JobStatus.INTERVIEWING: return '#007AFF';
      case JobStatus.OFFER: return '#34C759';
      case JobStatus.REJECTED: return '#FF3B30';
      default: return '#8E8E93';
    }
  }

  getStatusBgColor(status: JobStatus): string {
    switch (status) {
      case JobStatus.WISHLIST: return 'rgba(255, 149, 0, 0.15)';
      case JobStatus.APPLIED: return 'rgba(88, 86, 214, 0.15)';
      case JobStatus.INTERVIEWING: return 'rgba(0, 122, 255, 0.15)';
      case JobStatus.OFFER: return 'rgba(52, 199, 89, 0.15)';
      case JobStatus.REJECTED: return 'rgba(255, 59, 48, 0.15)';
      default: return 'rgba(142, 142, 147, 0.15)';
    }
  }

  getInterviewStatusColor(status: InterviewStatus): string {
    switch (status) {
      case InterviewStatus.SCHEDULED: return '#007AFF';
      case InterviewStatus.COMPLETED: return '#34C759';
      case InterviewStatus.CANCELED: return '#FF3B30';
      case InterviewStatus.RESCHEDULED: return '#FF9500';
      default: return '#8E8E93';
    }
  }

  getInterviewStatusBgColor(status: InterviewStatus): string {
    switch (status) {
      case InterviewStatus.SCHEDULED: return 'rgba(0, 122, 255, 0.1)';
      case InterviewStatus.COMPLETED: return 'rgba(52, 199, 89, 0.1)';
      case InterviewStatus.CANCELED: return 'rgba(255, 59, 48, 0.1)';
      case InterviewStatus.RESCHEDULED: return 'rgba(255, 149, 0, 0.1)';
      default: return 'rgba(142, 142, 147, 0.1)';
    }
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
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      // 优先显示面试结果，否则显示面试状态
      if (interview.result !== InterviewResult.NONE) {
        Row({ space: 4 }) {
          Text(interview.result === InterviewResult.SUCCESS ? '✓' : '✗')
            .fontSize(12)
            .fontColor(interview.result === InterviewResult.SUCCESS ? '#34C759' : '#FF3B30')
          Text(InterviewResultUtil.getDisplayName(interview.result))
            .fontSize(12)
            .fontColor(interview.result === InterviewResult.SUCCESS ? '#34C759' : '#FF3B30')
        }
        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
        .backgroundColor(interview.result === InterviewResult.SUCCESS ? 'rgba(52, 199, 89, 0.1)' : 'rgba(255, 59, 48, 0.1)')
        .borderRadius(10)
      } else {
        Text(InterviewStatusUtil.getDisplayName(interview.status))
          .fontSize(12)
          .fontColor(this.getInterviewStatusColor(interview.status))
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .backgroundColor(this.getInterviewStatusBgColor(interview.status))
          .borderRadius(10)
      }
    }
    .width('100%')
    .padding(12)
    .backgroundColor('#F8F8F8')
    .borderRadius(10)
    .margin({ bottom: 8 })
    .onClick(() => {
      router.pushUrl({
        url: 'pages/calendar/InterviewDetailPage',
        params: {
          interviewId: interview.id,
          jobId: this.jobId
        }
      });
    })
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

  // 判断是否为线下地址（非URL）
  isOfflineLocation(): boolean {
    if (!this.job?.location || this.job.location.length === 0) return false;
    const loc = this.job.location.toLowerCase();
    return !loc.includes('http') &&
           !loc.includes('zoom') &&
           !loc.includes('线上') &&
           !loc.includes('online') &&
           !loc.includes('teams') &&
           !loc.includes('腾讯会议');
  }

  // 检查是否有未完成的面试（已安排或已改期）
  hasScheduledInterviews(): boolean {
    if (!this.job) return false;
    return this.job.interviews.some(i =>
      i.status === InterviewStatus.SCHEDULED || i.status === InterviewStatus.RESCHEDULED
    );
  }

  // 检查是否有等结果状态的面试（已完成但没有结果）
  hasCompletedInterviewsAwaitingResult(): boolean {
    if (!this.job) return false;
    return this.job.interviews.some(i =>
      i.status === InterviewStatus.COMPLETED && i.result === InterviewResult.NONE
    );
  }

  // 标记最新的未完成面试为已完成
  async markLatestInterviewAsCompleted(): Promise<void> {
    if (!this.job) return;

    // 找到最新的未完成面试
    const scheduledInterviews = this.job.interviews
      .filter(i => i.status === InterviewStatus.SCHEDULED || i.status === InterviewStatus.RESCHEDULED)
      .sort((a, b) => b.date.getTime() - a.date.getTime());

    if (scheduledInterviews.length > 0) {
      const latestInterview = scheduledInterviews[0];
      latestInterview.status = InterviewStatus.COMPLETED;
      await dataManager.updateInterview(this.job.id, latestInterview);
      // 刷新数据
      this.job = dataManager.getJobById(this.jobId) ?? null;
    }
  }

  // 设置面试结果
  async setInterviewResult(result: InterviewResult): Promise<void> {
    if (!this.job) return;

    // 找到最新的等结果面试
    const completedInterviews = this.job.interviews
      .filter(i => i.status === InterviewStatus.COMPLETED && i.result === InterviewResult.NONE)
      .sort((a, b) => b.date.getTime() - a.date.getTime());

    if (completedInterviews.length > 0) {
      const latestInterview = completedInterviews[0];
      latestInterview.result = result;
      await dataManager.updateInterview(this.job.id, latestInterview);

      // 如果面试失败，自动更新职位状态为rejected
      if (result === InterviewResult.FAILURE) {
        this.job.status = JobStatus.REJECTED;
        this.job.statusUpdatedAt = new Date();
        await dataManager.updateJob(this.job);
      }

      // 刷新数据
      this.job = dataManager.getJobById(this.jobId) ?? null;
    }
  }

  @Builder
  ResultConfirmSheet() {
    Column() {
      Text('确认面试结果')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor('#000000')
        .margin({ top: 20, bottom: 16 })

      Text(`确定将面试结果设置为「${this.pendingResult === InterviewResult.SUCCESS ? '通过' : '未通过'}」吗？`)
        .fontSize(15)
        .fontColor('#666666')
        .margin({ bottom: 24 })

      Row({ space: 16 }) {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .fontSize(16)
          .fontColor('#666666')
          .backgroundColor('#F0F0F0')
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
}
