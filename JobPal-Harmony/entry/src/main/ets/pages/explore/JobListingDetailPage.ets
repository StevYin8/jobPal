import { router, promptAction } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { AppColors } from '../../constants/Colors';
import { JobListingDetail } from '../../models/JobListing';
import { jobListingService } from '../../services/JobListingService';
import { dataManager } from '../../services/DataManager';
import { authService } from '../../services/AuthService';
import { Job, JobStatus } from '../../models/Job';

interface DetailParams {
  jobId: number;
}

@Entry
@Component
struct JobListingDetailPage {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;
  @State job: JobListingDetail | null = null;
  @State isLoading: boolean = true;
  @State errorMessage: string = '';
  @State isLiked: boolean = false;
  @State isInWishlist: boolean = false;
  @State showToast: boolean = false;
  @State toastMessage: string = '';

  private jobId: number = 0;

  onThemeChange(): void {}

  aboutToAppear(): void {
    const params = router.getParams() as DetailParams;
    if (params && params.jobId) {
      this.jobId = params.jobId;
      this.loadJobDetail();
    }
  }

  async loadJobDetail(): Promise<void> {
    this.isLoading = true;
    this.errorMessage = '';
    try {
      this.job = await jobListingService.fetchJobDetail(this.jobId);
      this.checkWishlistStatus();
      this.checkSavedStatus();
    } catch (error) {
      this.errorMessage = '加载失败，请重试';
      console.error('[JobListingDetailPage] loadJobDetail error:', JSON.stringify(error));
    }
    this.isLoading = false;
  }

  checkWishlistStatus(): void {
    if (!this.job) return;
    const jobs = dataManager.getJobs();
    this.isInWishlist = jobs.some((j: Job) => {
      return j.jobUrl === this.job!.url && j.jobUrl !== undefined && j.jobUrl!.length > 0;
    });
  }

  async checkSavedStatus(): Promise<void> {
    try {
      if (authService.isLoggedIn && authService.token) {
        const ids = await jobListingService.fetchSavedIds(authService.token);
        this.isLiked = ids.includes(this.jobId);
      }
    } catch (e) {
      // ignore
    }
  }

  async toggleSave(): Promise<void> {
    if (!authService.isLoggedIn || !authService.token) {
      this.showToastMsg('请先登录');
      return;
    }
    try {
      if (this.isLiked) {
        await jobListingService.unsaveJob(this.jobId, authService.token);
        this.isLiked = false;
        this.showToastMsg('已取消收藏');
      } else {
        await jobListingService.saveJob(this.jobId, authService.token);
        this.isLiked = true;
        this.showToastMsg('已收藏');
      }
      // 通知发现页面刷新收藏数
      AppStorage.setOrCreate('savedCountRefreshTrigger', Date.now());
    } catch (e) {
      this.showToastMsg('操作失败');
    }
  }

  toggleWishlist(): void {
    if (!this.job) return;
    if (this.isInWishlist) {
      // 从意愿清单移除
      const jobs = dataManager.getJobs();
      const existingJob = jobs.find((j: Job) => j.jobUrl === this.job!.url);
      if (existingJob) {
        dataManager.deleteJob(existingJob.id);
        this.isInWishlist = false;
        this.showToastMsg('已从意愿清单移除');
      }
    } else {
      // 添加到意愿清单
      let salaryStr = '';
      if (this.job.salaryMin > 0 && this.job.salaryMax > 0) {
        salaryStr = `${Math.floor(this.job.salaryMin / 1000)}K-${Math.floor(this.job.salaryMax / 1000)}K`;
      } else if (this.job.salaryRaw.length > 0) {
        salaryStr = this.job.salaryRaw;
      }

      const newJob = new Job(
        this.job.company,
        this.job.title,
        salaryStr,
        undefined, // auto-generate id
        'wishlist' as JobStatus,
        [],
        undefined,
        this.job.fullLocation.length > 0 ? this.job.fullLocation : undefined,
        this.job.description.length > 0 ? this.job.description : undefined,
        undefined, undefined, undefined, undefined,
        false, false, undefined, false,
        this.job.url
      );
      dataManager.addJob(newJob);
      this.isInWishlist = true;
      this.showToastMsg('已添加到意愿清单');
      AppStorage.setOrCreate('dashboardRefreshTrigger', Date.now());
    }
  }

  async applyJob(): Promise<void> {
    if (!this.job) return;
    let urlToOpen = this.job.url;
    try {
      const redirectUrl = await jobListingService.trackApplyClick(this.jobId);
      if (redirectUrl.length > 0) {
        urlToOpen = redirectUrl;
      }
    } catch (e) {
      // 追踪失败也继续打开原始链接
    }
    this.openUrl(urlToOpen);
  }

  openUrl(url: string): void {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      context.openLink(url, {
        appLinkingOnly: false
      });
    } catch (error) {
      console.error('Open URL error:', JSON.stringify(error));
      try {
        const ctx = getContext(this) as common.UIAbilityContext;
        ctx.startAbility({
          action: 'ohos.want.action.viewData',
          entities: ['entity.system.browsable'],
          uri: url
        });
      } catch (e) {
        console.error('Start browser error:', JSON.stringify(e));
        promptAction.showToast({
          message: '无法打开链接',
          duration: 2000
        });
      }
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
              .margin({ top: 16 }).onClick(() => { this.loadJobDetail(); })
          }
          .width('100%').height('100%').justifyContent(FlexAlign.Center).padding(32)
        } else if (this.job) {
          Column() {
            Scroll() {
              Column() {
                // 头部信息卡片
                this.HeaderCard()

                // 基本信息
                this.InfoSection()

                // 职位描述
                if (this.job!.jobResponsibilities.length > 0) {
                  this.DescriptionSection('岗位职责', this.job!.jobResponsibilities)
                }
                if (this.job!.jobRequirements.length > 0 || this.job!.requirements.length > 0) {
                  this.DescriptionSection('任职要求', this.job!.jobRequirements.length > 0 ?
                    this.job!.jobRequirements : this.job!.requirements)
                }
                if (this.job!.description.length > 0 &&
                  this.job!.jobResponsibilities.length === 0 && this.job!.jobRequirements.length === 0) {
                  this.DescriptionSection('职位描述', this.job!.description)
                }

                // 技能要求
                if (this.job!.skills.length > 0) {
                  this.SkillsSection()
                }

                // 福利待遇
                if (this.job!.benefits.length > 0) {
                  this.DescriptionSection('福利待遇', this.job!.benefits)
                }

                // 联系方式
                if (this.job!.hasContactInfo) {
                  this.ContactSection()
                }

                // 公司信息
                this.CompanySection()
              }
              .padding({ bottom: 120 })
            }
            .layoutWeight(1)

            // 底部操作栏
            this.BottomBar()
          }
          .width('100%')
          .height('100%')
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
    .title('职位详情')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  HeaderCard() {
    Column() {
      // 职位名称和薪资
      Row() {
        Column() {
          Text(this.job!.title)
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.TEXT_PRIMARY)
          Text(this.job!.company)
            .fontSize(16)
            .fontColor(AppColors.TEXT_SECONDARY)
            .margin({ top: 6 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Text(this.job!.formattedSalary)
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppColors.PRIMARY)
      }
      .width('100%')

      // 标签
      Row({ space: 8 }) {
        if (this.job!.fullLocation.length > 0) {
          this.DetailTag('📍', this.job!.fullLocation)
        }
        if (this.job!.isRemote) {
          Text('远程')
            .fontSize(12)
            .fontColor('#4CAF50')
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor('rgba(76, 175, 80, 0.15)')
            .borderRadius(6)
        }
        if (this.job!.experienceRequired.length > 0) {
          this.DetailTag('💼', this.job!.experienceRequired)
        }
        if (this.job!.educationRequired.length > 0) {
          this.DetailTag('🎓', this.job!.educationRequired)
        }
      }
      .width('100%')
      .margin({ top: 16 })

      // 来源和发布时间
      Row() {
        Row({ space: 4 }) {
          Circle().width(6).height(6).fill(this.job!.sourceColor)
          Text(this.job!.sourceDisplayName)
            .fontSize(11).fontWeight(FontWeight.Medium).fontColor(this.job!.sourceColor)
        }
        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
        .backgroundColor(this.hexWithAlpha(this.job!.sourceColor, 0.1))
        .borderRadius(4)

        Blank()

        if (this.job!.pubDate.length > 0) {
          Row({ space: 4 }) {
            Text('🕐').fontSize(12)
            Text(this.formatDate(this.job!.pubDate)).fontSize(12).fontColor(AppColors.TEXT_TERTIARY)
          }
        }
      }
      .width('100%')
      .margin({ top: 16 })
    }
    .width('100%')
    .padding(20)
    .backgroundColor(AppColors.BACKGROUND_CARD)
  }

  @Builder
  DetailTag(icon: string, text: string) {
    Row({ space: 4 }) {
      Text(icon).fontSize(11)
      Text(text).fontSize(12).fontColor(AppColors.TEXT_SECONDARY)
    }
    .padding({ left: 10, right: 10, top: 5, bottom: 5 })
    .backgroundColor(AppColors.BACKGROUND_TERTIARY)
    .borderRadius(6)
  }

  @Builder
  InfoSection() {
    Column() {
      Text('基本信息')
        .fontSize(16).fontWeight(FontWeight.Bold).fontColor(AppColors.TEXT_PRIMARY)
        .margin({ bottom: 12 })

      Column() {
        if (this.job!.jobType.length > 0) {
          this.InfoRow('工作类型', this.job!.jobTypeDisplayName)
          Divider().color(AppColors.SEPARATOR).opacity(0.5).margin({ left: 16, right: 16 })
        }
        this.InfoRow('浏览次数', `${this.job!.viewCount}`)
      }
      .backgroundColor(AppColors.BACKGROUND_CARD)
      .borderRadius(12)
      .shadow({ radius: 4, color: 'rgba(0, 0, 0, 0.04)', offsetX: 0, offsetY: 1 })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 20 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  InfoRow(label: string, value: string) {
    Row() {
      Text(label).fontSize(14).fontColor(AppColors.TEXT_SECONDARY)
      Blank()
      Text(value).fontSize(14).fontColor(AppColors.TEXT_PRIMARY)
    }
    .width('100%')
    .padding(16)
  }

  @Builder
  DescriptionSection(title: string, content: string) {
    Column() {
      Text(title)
        .fontSize(16).fontWeight(FontWeight.Bold).fontColor(AppColors.TEXT_PRIMARY)
        .margin({ bottom: 12 })

      Text(content)
        .fontSize(14)
        .fontColor(AppColors.TEXT_SECONDARY)
        .lineHeight(22)
        .width('100%')
        .padding(16)
        .backgroundColor(AppColors.BACKGROUND_CARD)
        .borderRadius(12)
        .shadow({ radius: 4, color: 'rgba(0, 0, 0, 0.04)', offsetX: 0, offsetY: 1 })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 20 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  SkillsSection() {
    Column() {
      Text('技能要求')
        .fontSize(16).fontWeight(FontWeight.Bold).fontColor(AppColors.TEXT_PRIMARY)
        .margin({ bottom: 12 })

      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.job!.skills, (skill: string) => {
          Text(skill)
            .fontSize(13)
            .fontColor(AppColors.PRIMARY)
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .backgroundColor('rgba(0, 136, 255, 0.1)')
            .borderRadius(6)
            .margin({ right: 8, bottom: 8 })
        })
      }
      .padding(16)
      .backgroundColor(AppColors.BACKGROUND_CARD)
      .borderRadius(12)
      .shadow({ radius: 4, color: 'rgba(0, 0, 0, 0.04)', offsetX: 0, offsetY: 1 })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 20 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  ContactSection() {
    Column() {
      Text('联系方式')
        .fontSize(16).fontWeight(FontWeight.Bold).fontColor(AppColors.TEXT_PRIMARY)
        .margin({ bottom: 12 })

      Column() {
        if (this.job!.contactEmail.length > 0) {
          this.ContactRow('📧', '邮箱', this.job!.contactEmail)
        }
        if (this.job!.contactPhone.length > 0) {
          Divider().color(AppColors.SEPARATOR).opacity(0.5).margin({ left: 16, right: 16 })
          this.ContactRow('📱', '电话', this.job!.contactPhone)
        }
        if (this.job!.contactWechat.length > 0) {
          Divider().color(AppColors.SEPARATOR).opacity(0.5).margin({ left: 16, right: 16 })
          this.ContactRow('💬', '微信', this.job!.contactWechat)
        }
        if (this.job!.companyAddress.length > 0) {
          Divider().color(AppColors.SEPARATOR).opacity(0.5).margin({ left: 16, right: 16 })
          this.ContactRow('📍', '地址', this.job!.companyAddress)
        }
      }
      .backgroundColor(AppColors.BACKGROUND_CARD)
      .borderRadius(12)
      .shadow({ radius: 4, color: 'rgba(0, 0, 0, 0.04)', offsetX: 0, offsetY: 1 })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 20 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  ContactRow(icon: string, label: string, value: string) {
    Row() {
      Text(icon).fontSize(14).width(24)
      Text(label).fontSize(14).fontColor(AppColors.TEXT_SECONDARY)
      Blank()
      Text(value).fontSize(14).fontColor(AppColors.TEXT_PRIMARY).maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .padding(16)
  }

  @Builder
  CompanySection() {
    Column() {
      Text('公司信息')
        .fontSize(16).fontWeight(FontWeight.Bold).fontColor(AppColors.TEXT_PRIMARY)
        .margin({ bottom: 12 })

      Column() {
        this.InfoRow('公司名称', this.job!.company)
        if (this.job!.companyIndustry.length > 0) {
          Divider().color(AppColors.SEPARATOR).opacity(0.5).margin({ left: 16, right: 16 })
          this.InfoRow('所属行业', this.job!.companyIndustry)
        }
        if (this.job!.companySize.length > 0) {
          Divider().color(AppColors.SEPARATOR).opacity(0.5).margin({ left: 16, right: 16 })
          this.InfoRow('公司规模', this.job!.companySize)
        }
        if (this.job!.companyIntro.length > 0) {
          Divider().color(AppColors.SEPARATOR).opacity(0.5).margin({ left: 16, right: 16 })
          Column() {
            Text('公司简介').fontSize(14).fontColor(AppColors.TEXT_SECONDARY)
            Text(this.job!.companyIntro)
              .fontSize(14).fontColor(AppColors.TEXT_PRIMARY).lineHeight(20).margin({ top: 8 })
          }
          .width('100%')
          .padding(16)
          .alignItems(HorizontalAlign.Start)
        }
      }
      .backgroundColor(AppColors.BACKGROUND_CARD)
      .borderRadius(12)
      .shadow({ radius: 4, color: 'rgba(0, 0, 0, 0.04)', offsetX: 0, offsetY: 1 })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 20 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  BottomBar() {
    Row({ space: 12 }) {
      // 收藏按钮
      Column() {
        Text(this.isLiked ? '❤️' : '🤍')
          .fontSize(20)
      }
      .width(48).height(48)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.isLiked ? 'rgba(255, 59, 48, 0.1)' : AppColors.BACKGROUND_TERTIARY)
      .borderRadius(10)
      .onClick(() => { this.toggleSave(); })

      // 添加到意愿清单
      Column() {
        Text(this.isInWishlist ? '✅' : '📋')
          .fontSize(18)
      }
      .width(48).height(48)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.isInWishlist ? 'rgba(52, 199, 89, 0.1)' : 'rgba(0, 136, 255, 0.1)')
      .borderRadius(10)
      .onClick(() => { this.toggleWishlist(); })

      // 访问原站
      Column() {
        Button() {
          Row({ space: 8 }) {
            Text('🌐').fontSize(15)
            Text('访问原站').fontSize(15).fontWeight(FontWeight.Bold).fontColor('#FFFFFF')
          }
        }
        .width('100%')
        .height(48)
        .backgroundColor(AppColors.PRIMARY)
        .borderRadius(10)
        .onClick(() => { this.applyJob(); })

        // V2EX 提示
        if (this.job !== null && this.job!.isV2EX) {
          Text('V2EX 原站需要梯子')
            .fontSize(10)
            .fontColor(AppColors.TEXT_TERTIARY)
            .margin({ top: 2 })
        }
      }
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .shadow({ radius: 4, color: 'rgba(0, 0, 0, 0.08)', offsetX: 0, offsetY: -2 })
  }

  // 将hex颜色转为rgba（ArkUI的8位hex是#AARRGGBB格式，直接拼接会导致颜色错误）
  hexWithAlpha(hex: string, alpha: number): string {
    const r = parseInt(hex.slice(1, 3), 16);
    const g = parseInt(hex.slice(3, 5), 16);
    const b = parseInt(hex.slice(5, 7), 16);
    return `rgba(${r}, ${g}, ${b}, ${alpha})`;
  }

  formatDate(dateStr: string): string {
    if (!dateStr) return '';
    try {
      const date = new Date(dateStr);
      const year = date.getFullYear();
      const month = (date.getMonth() + 1).toString().padStart(2, '0');
      const day = date.getDate().toString().padStart(2, '0');
      return `${year}-${month}-${day}`;
    } catch (e) {
      return dateStr;
    }
  }
}
