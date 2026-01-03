import { router, promptAction } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { common, Want, bundleManager } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Job, JobStatus, JobStatusUtil, Interview, InterviewTypeUtil, InterviewStatusUtil, InterviewStatus, InterviewResult, InterviewResultUtil } from '../../models/Job';
import { Resume } from '../../models/Resume';
import { dataManager } from '../../services/DataManager';

interface RouterParams {
  jobId: string;
}

// 进度节点类型
interface ProgressNode {
  type: 'wishlist' | 'applied' | 'interview' | 'interview_placeholder' | 'offer';
  label: string;
  index: number;
  interview?: Interview;
}

@Entry
@Component
struct JobDetailPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @State job: Job | null = null;
  @State showStatusPicker: boolean = false;
  @State showDeleteDialog: boolean = false;
  @State showMapSheet: boolean = false;
  @State showResultConfirmDialog: boolean = false;
  @State pendingResult: InterviewResult = InterviewResult.NONE;
  @State showResumePickerSheet: boolean = false;
  @State selectedResume: Resume | null = null;
  @State allResumes: Resume[] = [];

  @State jobId: string = '';
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


  aboutToAppear(): void {
    const params = router.getParams() as RouterParams;
    if (params && params.jobId) {
      this.jobId = params.jobId;
      this.job = dataManager.getJobById(params.jobId) ?? null;
    }
    this.loadResumes();
  }

  loadResumes(): void {
    this.allResumes = dataManager.getResumes();
    // 获取默认简历或第一个简历
    if (this.allResumes.length > 0) {
      const defaultResume = this.allResumes.find(r => r.isDefault);
      this.selectedResume = defaultResume ?? this.allResumes[0];
    }
  }

  onPageShow(): void {
    // 刷新数据，确保编辑后返回能看到更新
    if (this.jobId) {
      this.job = dataManager.getJobById(this.jobId) ?? null;
    }
    this.loadResumes();
  }

  build() {
    Navigation() {
      if (this.job) {
        Scroll() {
          Column() {
            // 公司信息卡片 - iOS风格
            Column() {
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
                    .fontColor(AppColors.TEXT_PRIMARY)

                  Text(this.job.position)
                    .fontSize(16)
                    .fontColor(AppColors.TEXT_SECONDARY)
                    .margin({ top: 4 })
                }
                .alignItems(HorizontalAlign.Start)
                .margin({ left: 16 })
                .layoutWeight(1)

                // TODO: 下个版本恢复 AI分析按钮 - 简历匹配分析
                // Column() {
                //   Text('✨')
                //     .fontSize(20)
                // }
                // .width(44)
                // .height(44)
                // .linearGradient({
                //   direction: GradientDirection.RightBottom,
                //   colors: [['#A78BFA', 0], ['#EC4899', 1]]
                // })
                // .borderRadius(12)
                // .justifyContent(FlexAlign.Center)
                // .onClick(() => {
                //   router.pushUrl({
                //     url: 'pages/ai/JDMatchPage',
                //     params: {
                //       jobId: this.job?.id,
                //       jobDescription: this.job?.description || ''
                //     }
                //   });
                // })
              }
              .width('100%')

              // 状态标签 - 动态显示当前状态（移到卡片内部）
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
              .margin({ top: 12 })
              .onClick(() => {
                this.showStatusPicker = true;
              })
            }
            .width('100%')
            .padding(16)
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
            .margin({ bottom: 16 })
            .alignItems(HorizontalAlign.Start)

            // 申请进度 - 动态面试节点
            Column() {
              Text('申请进度')
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.TEXT_PRIMARY)
                .margin({ bottom: 16 })

              // 动态进度节点
              this.DynamicProgressTrack()

              Text('点击圆点或文字可更改状态')
                .fontSize(12)
                .fontColor(AppColors.TEXT_TERTIARY)
                .margin({ top: 12 })
            }
            .width('100%')
            .padding(16)
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
            .margin({ bottom: 16 })
            .alignItems(HorizontalAlign.Start)

            // 薪资范围 - iOS风格（仅在有薪资时显示）
            if (this.job.salary && this.job.salary.length > 0) {
              Column() {
                Text('薪资范围')
                  .fontSize(17)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AppColors.TEXT_PRIMARY)
                  .margin({ bottom: 12 })

                Text(this.job.salary)
                  .fontSize(24)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#007AFF')
              }
              .width('100%')
              .padding(16)
              .backgroundColor(AppColors.BACKGROUND_CARD)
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
                    .fontColor(AppColors.TEXT_PRIMARY)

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
                    .fontColor(AppColors.TEXT_PRIMARY)
                    .layoutWeight(1)
                }
              }
              .width('100%')
              .padding(16)
              .backgroundColor(AppColors.BACKGROUND_CARD)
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
                  .fontColor(AppColors.TEXT_PRIMARY)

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
                    .fontColor(AppColors.TEXT_SECONDARY)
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
            .backgroundColor(AppColors.BACKGROUND_CARD)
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

            // 简历卡片 - iOS风格
            Column() {
              Row() {
                Text('简历')
                  .fontSize(17)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AppColors.TEXT_PRIMARY)

                Blank()

                Text('更换')
                  .fontSize(15)
                  .fontColor('#007AFF')
                  .onClick(() => {
                    this.showResumePickerSheet = true;
                  })
              }
              .width('100%')
              .margin({ bottom: 16 })

              if (this.selectedResume) {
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
                    Row({ space: 6 }) {
                      Text(this.selectedResume.name)
                        .fontSize(16)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(AppColors.TEXT_PRIMARY)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      if (this.selectedResume.isDefault) {
                        Text('默认')
                          .fontSize(10)
                          .fontColor('#007AFF')
                          .padding({ left: 4, right: 4, top: 2, bottom: 2 })
                          .backgroundColor('#E1F0FF')
                          .borderRadius(4)
                      }
                    }
                    Text(`最后更新：${this.selectedResume.getFormattedDate()}`)
                      .fontSize(13)
                      .fontColor(AppColors.TEXT_SECONDARY)
                      .margin({ top: 4 })
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)

                  Text('预览')
                    .fontSize(15)
                    .fontColor('#007AFF')
                    .onClick(() => {
                      // TODO: 预览简历文件
                      if (this.selectedResume?.filePath) {
                        console.info('Preview resume: ' + this.selectedResume.filePath);
                      }
                    })
                }
                .width('100%')
                .onClick(() => {
                  // 点击整个简历卡片也可以预览
                  if (this.selectedResume?.filePath) {
                    console.info('Preview resume: ' + this.selectedResume.filePath);
                  }
                })
              } else {
                // 无简历时显示空状态
                Column() {
                  Text('📄')
                    .fontSize(32)
                  Text('暂无简历')
                    .fontSize(14)
                    .fontColor(AppColors.TEXT_SECONDARY)
                    .margin({ top: 8 })
                  Text('请先在简历管理中上传简历')
                    .fontSize(12)
                    .fontColor(AppColors.TEXT_TERTIARY)
                    .margin({ top: 4 })
                }
                .width('100%')
                .padding({ top: 16, bottom: 16 })
              }
            }
            .width('100%')
            .padding(16)
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
            .margin({ bottom: 16 })

            // 职位描述
            Column() {
              Text('职位描述')
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.TEXT_PRIMARY)
                .margin({ bottom: 16 })

              if (this.job.description) {
                Text(this.job.description)
                  .fontSize(15)
                  .fontColor(AppColors.TEXT_PRIMARY)
                  .lineHeight(24)
              } else {
                Text('暂无职位描述')
                  .fontSize(15)
                  .fontColor(AppColors.TEXT_SECONDARY)
              }
            }
            .width('100%')
            .padding(16)
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
            .margin({ bottom: 16 })
            .alignItems(HorizontalAlign.Start)

            // 职位链接 - iOS风格
            Column() {
              Text('职位链接')
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.TEXT_PRIMARY)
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
                .backgroundColor(AppColors.BACKGROUND_SECONDARY)
                .borderRadius(10)
              } else {
                Text('暂无链接')
                  .fontSize(15)
                  .fontColor(AppColors.TEXT_SECONDARY)
              }
            }
            .width('100%')
            .padding(16)
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
            .margin({ bottom: 16 })
            .alignItems(HorizontalAlign.Start)

            // 备注
            Column() {
              Text('备注')
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.TEXT_PRIMARY)
                .margin({ bottom: 12 })

              Text(this.job.notes ? this.job.notes : '无备注')
                .fontSize(15)
                .fontColor(this.job.notes ? '#333333' : '#8E8E93')
                .lineHeight(22)
            }
            .width('100%')
            .padding(16)
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
            .margin({ bottom: 16 })
            .alignItems(HorizontalAlign.Start)

            // 删除按钮
            Column() {
              Text('删除职位')
                .fontSize(16)
                .fontColor('#FF3B30')
                .fontWeight(FontWeight.Medium)
                .textAlign(TextAlign.Center)
            }
            .width('100%')
            .height(50)
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
            .margin({ bottom: 40 })
            .justifyContent(FlexAlign.Center)
            .border({ width: 1, color: '#FF3B30' })
            .onClick(() => {
              AlertDialog.show({
                title: '确认删除',
                message: '确定要删除这个职位吗？此操作无法撤销。',
                autoCancel: true,
                alignment: DialogAlignment.Center,
                primaryButton: {
                  value: '取消',
                  fontColor: '#666666',
                  action: () => {
                    console.info('用户取消删除');
                  }
                },
                secondaryButton: {
                  value: '删除',
                  fontColor: '#FF3B30',
                  action: async () => {
                    if (this.job) {
                      console.info('开始删除职位:', this.job.id);
                      await dataManager.deleteJob(this.job.id);
                      promptAction.showToast({ message: '职位已删除', duration: 2000 });
                      
                      // 触发首页刷新
                      AppStorage.setOrCreate('dashboardRefreshTrigger', Date.now());
                      
                      // 返回首页
                      router.back();
                    }
                  }
                }
              });
            })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 12 })
        }
        .width('100%')
        .backgroundColor(AppColors.BACKGROUND_SECONDARY)
      } else {
        Column() {
          Text('职位不存在')
            .fontSize(16)
            .fontColor(AppColors.TEXT_SECONDARY)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(AppColors.BACKGROUND_SECONDARY)
      }
    }
    .title('职位详情')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
    .menus(this.NavigationMenus())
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
      height: SheetSize.FIT_CONTENT,
      showClose: true,
      dragBar: true
    })
    .bindSheet($$this.showResumePickerSheet, this.ResumePickerSheet(), {
      height: 400,
      showClose: true
    })
  }

  @Builder
  NavigationMenus() {
    Row() {
      Text('编辑')
        .fontSize(16)
        .fontColor('#007AFF')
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
    }
    .margin({ right: 16 })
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

  // 获取动态进度节点数据
  getProgressNodes(): ProgressNode[] {
    const nodes: ProgressNode[] = [];
    nodes.push({ type: 'wishlist', label: '意愿', index: 0 });
    nodes.push({ type: 'applied', label: '申请', index: 1 });

    // 动态添加面试节点
    if (this.job && this.job.interviews.length > 0) {
      const sortedInterviews = [...this.job.interviews].sort((a, b) => a.date.getTime() - b.date.getTime());
      sortedInterviews.forEach((interview, i) => {
        nodes.push({
          type: 'interview',
          label: i === 0 ? '面试' : `${i + 1}面`,
          index: 2 + i,
          interview: interview
        });
      });
    } else {
      // 没有面试时显示占位节点
      nodes.push({ type: 'interview_placeholder', label: '面试', index: 2 });
    }

    nodes.push({ type: 'offer', label: '录用', index: nodes.length });
    return nodes;
  }

  // 获取当前进度索引
  getCurrentProgressIndex(): number {
    if (!this.job) return 0;

    const nodes = this.getProgressNodes();
    const status = this.job.status;

    // 如果是rejected状态
    if (status === JobStatus.REJECTED) {
      // 找到最后一个面试节点
      for (let i = nodes.length - 1; i >= 0; i--) {
        if (nodes[i].type === 'interview') {
          return i;
        }
      }
      return 1; // 申请节点
    }

    // 如果是interviewing状态，返回最后一个面试节点
    if (status === JobStatus.INTERVIEWING) {
      for (let i = nodes.length - 1; i >= 0; i--) {
        if (nodes[i].type === 'interview' || nodes[i].type === 'interview_placeholder') {
          return i;
        }
      }
      return 2;
    }

    // 如果是offer状态
    if (status === JobStatus.OFFER) {
      return nodes.length - 1;
    }

    // 如果是applied状态
    if (status === JobStatus.APPLIED) {
      return 1;
    }

    return 0; // wishlist
  }

  // 动态进度条Builder
  @Builder
  DynamicProgressTrack() {
    Column() {
      // 进度节点和连线
      Row() {
        ForEach(this.getProgressNodes(), (node: ProgressNode, index: number) => {
          Row() {
            // 节点圆点
            Column() {
              Circle()
                .width(this.getCurrentProgressIndex() >= index ? 14 : 10)
                .height(this.getCurrentProgressIndex() >= index ? 14 : 10)
                .fill(this.getNodeColor(node, index))
            }
            .onClick(() => {
              this.handleNodeClick(node, index);
            })

            // 连接线（最后一个节点不需要）
            if (index < this.getProgressNodes().length - 1) {
              Row()
                .layoutWeight(1)
                .height(3)
                .backgroundColor(this.getCurrentProgressIndex() > index ? '#4CAF50' : '#D1D1D6')
            }
          }
          .layoutWeight(index < this.getProgressNodes().length - 1 ? 1 : 0)
        }, (node: ProgressNode, index: number) => `${node.type}-${index}`)
      }
      .width('100%')

      // 节点标签 - 颜色与节点保持一致
      Row() {
        ForEach(this.getProgressNodes(), (node: ProgressNode, index: number) => {
          Text(node.label)
            .fontSize(11)
            .fontColor(this.getCurrentProgressIndex() >= index ? this.getNodeColor(node, index) : '#8E8E93')
            .fontWeight(this.getCurrentProgressIndex() === index ? FontWeight.Medium : FontWeight.Normal)
            .layoutWeight(index < this.getProgressNodes().length - 1 ? 1 : 0)
            .textAlign(TextAlign.Start)
            .onClick(() => {
              this.handleNodeClick(node, index);
            })
        }, (node: ProgressNode, index: number) => `label-${node.type}-${index}`)
      }
      .width('100%')
      .margin({ top: 8 })
    }
    .width('100%')
  }

  // 获取节点颜色 - 参考iOS实现
  getNodeColor(node: ProgressNode, index: number): string {
    const currentIndex = this.getCurrentProgressIndex();

    // 未激活的节点
    if (currentIndex < index) {
      return '#D1D1D6';
    }

    // 面试节点特殊处理
    if (node.type === 'interview' && node.interview) {
      switch (node.interview.result) {
        case InterviewResult.SUCCESS:
          return '#4CAF50'; // 绿色 - 面试通过
        case InterviewResult.FAILURE:
          return '#F44336'; // 红色 - 面试失败
        default:
          // 没有结果时根据状态显示
          if (node.interview.status === InterviewStatus.COMPLETED) {
            return '#A78BFA'; // 紫色 - 已完成等待结果
          }
          if (node.interview.status === InterviewStatus.SCHEDULED || node.interview.status === InterviewStatus.RESCHEDULED) {
            return '#2196F3'; // 蓝色 - 已安排
          }
          if (node.interview.status === InterviewStatus.CANCELED) {
            return '#9E9E9E'; // 灰色 - 已取消
          }
          return '#2196F3';
      }
    }

    // 面试占位节点
    if (node.type === 'interview_placeholder') {
      if (index <= currentIndex) {
        if (this.job?.status === JobStatus.OFFER) {
          return '#4CAF50'; // 绿色
        }
        return '#2196F3'; // 蓝色
      }
      return '#D1D1D6';
    }

    // 当前节点
    if (index === currentIndex) {
      if (node.type === 'applied') {
        // 申请被直接拒绝（没有面试记录）
        if (this.job?.status === JobStatus.REJECTED && (!this.job.interviews || this.job.interviews.length === 0)) {
          return '#F44336'; // 红色
        }
        return '#2196F3'; // 蓝色
      }
      if (node.type === 'offer') {
        return '#4CAF50'; // 绿色
      }
      return '#9E9E9E'; // 灰色 - 意愿节点
    }

    // 已通过的节点（在当前节点之前）显示绿色
    return '#4CAF50';
  }

  // 处理节点点击
  handleNodeClick(node: ProgressNode, index: number): void {
    if (!this.job) return;

    // 根据节点类型更新状态
    let newStatus: JobStatus;
    if (node.type === 'wishlist') {
      newStatus = JobStatus.WISHLIST;
    } else if (node.type === 'applied') {
      newStatus = JobStatus.APPLIED;
    } else if (node.type === 'interview' || node.type === 'interview_placeholder') {
      newStatus = JobStatus.INTERVIEWING;
    } else {
      newStatus = JobStatus.OFFER;
    }

    dataManager.updateJobStatus(this.job.id, newStatus);
    this.job = null;
    this.job = dataManager.getJobById(this.jobId) ?? null;
  }

  updateJobStatus(index: number): void {
    const statusOrder = [JobStatus.WISHLIST, JobStatus.APPLIED, JobStatus.INTERVIEWING, JobStatus.OFFER];
    if (index >= 0 && index < statusOrder.length && this.job) {
      const newStatus = statusOrder[index];
      dataManager.updateJobStatus(this.job.id, newStatus);
      // 强制刷新数据
      this.job = null;
      this.job = dataManager.getJobById(this.jobId) ?? null;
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
        .fontColor(AppColors.TEXT_SECONDARY)
        .width(60)

      Text(value)
        .fontSize(14)
        .fontColor(AppColors.TEXT_PRIMARY)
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
          .fontColor(AppColors.TEXT_PRIMARY)

        Row({ space: 8 }) {
          Text(interview.getShortDate())
            .fontSize(13)
            .fontColor(AppColors.TEXT_SECONDARY)

          Text(interview.startTime)
            .fontSize(13)
            .fontColor('#0088FF')
        }
        .margin({ top: 4 })

        if (interview.location) {
          Text(interview.location)
            .fontSize(12)
            .fontColor(AppColors.TEXT_TERTIARY)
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
        .fontColor(AppColors.TEXT_PRIMARY)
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
            .fontColor(AppColors.TEXT_PRIMARY)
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
            if (this.job) {
              await dataManager.deleteJob(this.job.id);
              this.showDeleteDialog = false;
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
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ top: 20, bottom: 20 })

      Column({ space: 12 }) {
        Button('华为地图')
          .width('90%')
          .height(50)
          .fontSize(16)
          .fontColor('#FFFFFF')
          .backgroundColor('#C7000B')
          .borderRadius(25)
          .onClick(() => {
            this.showMapSheet = false;
            setTimeout(() => {
              this.openPetalMap();
            }, 300);
          })

        Button('高德地图')
          .width('90%')
          .height(50)
          .fontSize(16)
          .fontColor('#FFFFFF')
          .backgroundColor('#007AFF')
          .borderRadius(25)
          .onClick(() => {
            this.showMapSheet = false;
            setTimeout(() => {
              this.openAmap();
            }, 300);
          })

        Button('百度地图')
          .width('90%')
          .height(50)
          .fontSize(16)
          .fontColor('#FFFFFF')
          .backgroundColor('#3385FF')
          .borderRadius(25)
          .onClick(() => {
            this.showMapSheet = false;
            setTimeout(() => {
              this.openBaiduMap();
            }, 300);
          })

        Button('取消')
          .width('90%')
          .height(50)
          .fontSize(16)
          .fontColor(AppColors.TEXT_SECONDARY)
          .backgroundColor(AppColors.BACKGROUND_TERTIARY)
          .borderRadius(25)
          .onClick(() => {
            this.showMapSheet = false;
          })
      }
    }
    .width('100%')
  }

  // 打开华为花瓣地图
  openPetalMap(): void {
    if (this.job?.location) {
      const context = getContext(this) as common.UIAbilityContext;
      const address = this.job.location;
      // 使用隐式Want打开地图
      const want: Want = {
        action: 'ohos.want.action.viewData',
        entities: ['entity.system.browsable'],
        uri: `https://maps.huawei.com/search?q=${encodeURIComponent(address)}`,
      };
      context.startAbility(want).then(() => {
        console.info('Open Petal Map success');
      }).catch((err: BusinessError) => {
        console.error('Failed to open Petal Map:', JSON.stringify(err));
        this.showMapNotInstalledTip('华为地图');
      });
    }
  }

  // 打开高德地图
  openAmap(): void {
    if (this.job?.location) {
      const context = getContext(this) as common.UIAbilityContext;
      const address = this.job.location;
      // 使用隐式Want通过网页版打开
      const want: Want = {
        action: 'ohos.want.action.viewData',
        entities: ['entity.system.browsable'],
        uri: `https://uri.amap.com/navigation?to=0,0,${encodeURIComponent(address)}&mode=car&callnative=1`,
      };
      context.startAbility(want).then(() => {
        console.info('Open Amap success');
      }).catch((err: BusinessError) => {
        console.error('Failed to open Amap:', JSON.stringify(err));
        this.showMapNotInstalledTip('高德地图');
      });
    }
  }

  // 打开百度地图
  openBaiduMap(): void {
    if (this.job?.location) {
      const context = getContext(this) as common.UIAbilityContext;
      const address = this.job.location;
      // 使用隐式Want通过网页版打开
      const want: Want = {
        action: 'ohos.want.action.viewData',
        entities: ['entity.system.browsable'],
        uri: `https://api.map.baidu.com/direction?destination=${encodeURIComponent(address)}&mode=driving&output=html`,
      };
      context.startAbility(want).then(() => {
        console.info('Open Baidu Map success');
      }).catch((err: BusinessError) => {
        console.error('Failed to open Baidu Map:', JSON.stringify(err));
        this.showMapNotInstalledTip('百度地图');
      });
    }
  }

  // 显示地图未安装提示
  showMapNotInstalledTip(mapName: string): void {
    promptAction.showToast({
      message: `打开${mapName}失败，请检查网络或安装对应应用`,
      duration: 2000
    });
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
      // 强制刷新数据 - 先置空再重新获取，确保UI更新
      this.job = null;
      this.job = dataManager.getJobById(this.jobId) ?? null;
    }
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

      // 强制刷新数据 - 先置空再重新获取，确保UI更新
      this.job = null;
      this.job = dataManager.getJobById(this.jobId) ?? null;
    }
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

  @Builder
  ResumePickerSheet() {
    Column() {
      Text('选择简历')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ top: 20, bottom: 20 })

      if (this.allResumes.length === 0) {
        Column() {
          Text('📄')
            .fontSize(40)
          Text('暂无简历')
            .fontSize(16)
            .fontColor(AppColors.TEXT_SECONDARY)
            .margin({ top: 12 })
          Text('请先在简历管理中上传简历')
            .fontSize(13)
            .fontColor(AppColors.TEXT_TERTIARY)
            .margin({ top: 4 })
        }
        .width('100%')
        .padding({ top: 40, bottom: 40 })
      } else {
        List({ space: 8 }) {
          ForEach(this.allResumes, (resume: Resume) => {
            ListItem() {
              Row() {
                Column() {
                  Image($r('sys.symbol.doc_text'))
                    .width(24)
                    .height(24)
                    .fillColor('#007AFF')
                }
                .width(48)
                .height(48)
                .backgroundColor('#E1F0FF')
                .borderRadius(10)
                .justifyContent(FlexAlign.Center)
                .margin({ right: 12 })

                Column() {
                  Row({ space: 6 }) {
                    Text(resume.name)
                      .fontSize(15)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(AppColors.TEXT_PRIMARY)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .layoutWeight(1)
                    if (resume.isDefault) {
                      Text('默认')
                        .fontSize(10)
                        .fontColor('#007AFF')
                        .padding({ left: 4, right: 4, top: 2, bottom: 2 })
                        .backgroundColor('#E1F0FF')
                        .borderRadius(4)
                    }
                  }
                  .width('100%')

                  Text(resume.getFormattedDate())
                    .fontSize(12)
                    .fontColor(AppColors.TEXT_SECONDARY)
                    .margin({ top: 4 })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                if (this.selectedResume?.id === resume.id) {
                  Text('✓')
                    .fontSize(18)
                    .fontColor('#007AFF')
                }
              }
              .width('100%')
              .padding(12)
              .backgroundColor(this.selectedResume?.id === resume.id ? '#F0F8FF' : '#FFFFFF')
              .borderRadius(10)
              .border({
                width: this.selectedResume?.id === resume.id ? 1 : 0,
                color: '#007AFF'
              })
              .onClick(() => {
                this.selectedResume = resume;
                this.showResumePickerSheet = false;
              })
            }
          }, (resume: Resume) => resume.id)
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
      }
    }
    .width('100%')
  }
}
