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

  openMap(): void {
    if (!this.job) return;
    const query = this.getMapQuery();
    if (query.length === 0) {
      this.showToastMsg('暂无可定位地址');
      return;
    }
    this.openUrl(`https://www.openstreetmap.org/search?query=${encodeURIComponent(query)}`);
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

                // 公司画像与位置
                this.CompanyInsightSection()
                this.LocationSection()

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
      Row({ space: 14 }) {
        this.CompanyAvatar(58)

        Column() {
          Row({ space: 8 }) {
            Text(this.job!.company)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppColors.TEXT_SECONDARY)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })

            Row({ space: 4 }) {
              Circle().width(6).height(6).fill(this.job!.sourceColor)
              Text(this.job!.sourceDisplayName)
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.job!.sourceColor)
            }
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .backgroundColor(this.hexWithAlpha(this.job!.sourceColor, 0.1))
            .borderRadius(8)
          }
          .width('100%')

          Text(this.job!.title)
            .fontSize(24)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppColors.TEXT_PRIMARY)
            .lineHeight(32)
            .margin({ top: 8 })

          Row({ space: 8 }) {
            Text(this.job!.formattedSalary)
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.PRIMARY)

            if (this.job!.pubDate.length > 0) {
              Text(this.formatDate(this.job!.pubDate))
                .fontSize(12)
                .fontColor(AppColors.TEXT_TERTIARY)
            }
          }
          .margin({ top: 10 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')

      Flex({ wrap: FlexWrap.Wrap }) {
        if (this.job!.fullLocation.length > 0) {
          this.DetailTag('location', this.job!.fullLocation)
        }
        if (this.job!.isRemote) {
          this.DetailTag('house', '远程友好')
        }
        if (this.job!.experienceRequired.length > 0) {
          this.DetailTag('briefcase', this.job!.experienceRequired)
        }
        if (this.job!.educationRequired.length > 0) {
          this.DetailTag('book', this.job!.educationRequired)
        }
        if (this.job!.jobType.length > 0) {
          this.DetailTag('clock', this.job!.jobTypeDisplayName)
        }
      }
      .width('100%')
      .margin({ top: 18 })
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 22, bottom: 22 })
    .linearGradient({
      direction: GradientDirection.RightBottom,
      colors: [[this.hexWithAlpha(AppColors.PRIMARY, 0.14), 0], [AppColors.BACKGROUND_CARD, 1]]
    })
    .borderRadius(0)
  }

  @Builder
  CompanyAvatar(size: number) {
    Column() {
      Text(this.getCompanyInitial())
        .fontSize(size >= 50 ? 22 : 16)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')
    }
    .width(size)
    .height(size)
    .justifyContent(FlexAlign.Center)
    .linearGradient({
      direction: GradientDirection.RightBottom,
      colors: [[this.getCompanyColor(), 0], [this.getCompanyAccentColor(), 1]]
    })
    .borderRadius(14)
    .shadow({ radius: 8, color: this.hexWithAlpha(this.getCompanyColor(), 0.24), offsetX: 0, offsetY: 4 })
  }

  @Builder
  DetailTag(iconName: string, text: string) {
    Row({ space: 4 }) {
      Image($r(`sys.symbol.${iconName}`))
        .width(12)
        .height(12)
        .fillColor(AppColors.TEXT_TERTIARY)
      Text(text)
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.TEXT_SECONDARY)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .padding({ left: 10, right: 10, top: 6, bottom: 6 })
    .backgroundColor(this.hexWithAlpha(AppColors.PRIMARY, 0.08))
    .borderRadius(10)
    .margin({ right: 8, bottom: 8 })
  }

  @Builder
  CompanyInsightSection() {
    Column() {
      this.SectionTitle('公司画像')

      Column() {
        Row({ space: 12 }) {
          this.CompanyAvatar(46)
          Column() {
            Text(this.job!.company)
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.TEXT_PRIMARY)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.getCompanyMetaLine())
              .fontSize(13)
              .fontColor(AppColors.TEXT_SECONDARY)
              .margin({ top: 4 })
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Text(this.getCompanyDataLabel())
            .fontSize(11)
            .fontColor(AppColors.PRIMARY)
            .padding({ left: 8, right: 8, top: 5, bottom: 5 })
            .backgroundColor(this.hexWithAlpha(AppColors.PRIMARY, 0.1))
            .borderRadius(8)
        }
        .width('100%')

        if (this.job!.companyIntro.length > 0) {
          Text(this.job!.companyIntro)
            .fontSize(14)
            .fontColor(AppColors.TEXT_SECONDARY)
            .lineHeight(22)
            .maxLines(4)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 14 })
        } else {
          Text('暂未抓取到公司简介。当前展示公司名称、职位来源和岗位侧信息，后续可由后端接入公开公司资料补全。')
            .fontSize(13)
            .fontColor(AppColors.TEXT_TERTIARY)
            .lineHeight(20)
            .margin({ top: 14 })
        }

        Row({ space: 10 }) {
          this.MetricPill('浏览', `${this.job!.viewCount}`)
          this.MetricPill('申请点击', `${this.job!.applyCount}`)
          if (this.job!.publisherName.length > 0) {
            this.MetricPill('发布者', this.job!.publisherName)
          }
        }
        .margin({ top: 14 })
      }
      .padding(16)
      .backgroundColor(AppColors.BACKGROUND_CARD)
      .borderRadius(16)
      .shadow({ radius: 10, color: 'rgba(0, 0, 0, 0.05)', offsetX: 0, offsetY: 3 })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 18 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  LocationSection() {
    Column() {
      this.SectionTitle('位置')

      Column() {
        Row({ space: 12 }) {
          Column() {
            Image($r('sys.symbol.location_fill'))
              .width(20)
              .height(20)
              .fillColor(AppColors.PRIMARY)
          }
          .width(42)
          .height(42)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.hexWithAlpha(AppColors.PRIMARY, 0.1))
          .borderRadius(12)

          Column() {
            Text(this.getLocationTitle())
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.TEXT_PRIMARY)
            Text(this.getLocationSubtitle())
              .fontSize(13)
              .fontColor(AppColors.TEXT_SECONDARY)
              .lineHeight(19)
              .margin({ top: 4 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%')

        if (this.getMapQuery().length > 0) {
          Button() {
            Row({ space: 8 }) {
              Image($r('sys.symbol.map'))
                .width(15)
                .height(15)
                .fillColor(AppColors.PRIMARY)
              Text('用 OpenStreetMap 查看')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(AppColors.PRIMARY)
            }
          }
          .height(42)
          .width('100%')
          .backgroundColor(this.hexWithAlpha(AppColors.PRIMARY, 0.08))
          .borderRadius(12)
          .margin({ top: 14 })
          .onClick(() => { this.openMap(); })
        }
      }
      .padding(16)
      .backgroundColor(AppColors.BACKGROUND_CARD)
      .borderRadius(16)
      .shadow({ radius: 10, color: 'rgba(0, 0, 0, 0.05)', offsetX: 0, offsetY: 3 })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 18 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  SectionTitle(title: string) {
    Text(title)
      .fontSize(17)
      .fontWeight(FontWeight.Bold)
      .fontColor(AppColors.TEXT_PRIMARY)
      .margin({ bottom: 12 })
  }

  @Builder
  MetricPill(label: string, value: string) {
    Column() {
      Text(value)
        .fontSize(14)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppColors.TEXT_PRIMARY)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(label)
        .fontSize(11)
        .fontColor(AppColors.TEXT_TERTIARY)
        .margin({ top: 2 })
    }
    .layoutWeight(1)
    .padding({ top: 10, bottom: 10, left: 8, right: 8 })
    .backgroundColor(AppColors.BACKGROUND_TERTIARY)
    .borderRadius(12)
  }

  @Builder
  DescriptionSection(title: string, content: string) {
    Column() {
      this.SectionTitle(title)

      Text(content)
        .fontSize(14)
        .fontColor(AppColors.TEXT_SECONDARY)
        .lineHeight(22)
        .width('100%')
        .padding(16)
        .backgroundColor(AppColors.BACKGROUND_CARD)
        .borderRadius(16)
        .shadow({ radius: 10, color: 'rgba(0, 0, 0, 0.05)', offsetX: 0, offsetY: 3 })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 20 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  SkillsSection() {
    Column() {
      this.SectionTitle('技能要求')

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
      .borderRadius(16)
      .shadow({ radius: 10, color: 'rgba(0, 0, 0, 0.05)', offsetX: 0, offsetY: 3 })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 20 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  ContactSection() {
    Column() {
      this.SectionTitle('联系与投递')

      Column() {
        if (this.job!.contactEmail.length > 0) {
          this.ContactRow('envelope', '邮箱', this.job!.contactEmail)
        }
        if (this.job!.contactPhone.length > 0) {
          Divider().color(AppColors.SEPARATOR).opacity(0.5).margin({ left: 16, right: 16 })
          this.ContactRow('phone', '电话', this.job!.contactPhone)
        }
        if (this.job!.contactWechat.length > 0) {
          Divider().color(AppColors.SEPARATOR).opacity(0.5).margin({ left: 16, right: 16 })
          this.ContactRow('message', '微信', this.job!.contactWechat)
        }
        if (this.job!.applicationUrl.length > 0) {
          Divider().color(AppColors.SEPARATOR).opacity(0.5).margin({ left: 16, right: 16 })
          this.ContactRow('link', '官方投递', this.job!.applicationUrl)
        }
      }
      .backgroundColor(AppColors.BACKGROUND_CARD)
      .borderRadius(16)
      .shadow({ radius: 10, color: 'rgba(0, 0, 0, 0.05)', offsetX: 0, offsetY: 3 })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 20 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  ContactRow(iconName: string, label: string, value: string) {
    Row() {
      Image($r(`sys.symbol.${iconName}`))
        .width(16)
        .height(16)
        .fillColor(AppColors.TEXT_TERTIARY)
        .margin({ right: 8 })
      Text(label).fontSize(14).fontColor(AppColors.TEXT_SECONDARY)
      Blank()
      Text(value).fontSize(14).fontColor(AppColors.TEXT_PRIMARY).maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .padding(16)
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

  getCompanyInitial(): string {
    if (!this.job || this.job.company.length === 0) return 'J';
    const name = this.job.company.trim();
    const first = name.charAt(0);
    if (/[a-zA-Z0-9]/.test(first)) {
      const letters = name.replace(/[^a-zA-Z0-9]/g, '');
      return (letters.length >= 2 ? letters.substring(0, 2) : first).toUpperCase();
    }
    return first;
  }

  getCompanyColor(): string {
    if (!this.job) return AppColors.PRIMARY;
    const palette: string[] = ['#0F766E', '#2563EB', '#7C3AED', '#C2410C', '#BE123C', '#047857', '#4338CA'];
    let code = 0;
    for (let i = 0; i < this.job.company.length; i++) {
      code += this.job.company.charCodeAt(i);
    }
    return palette[code % palette.length];
  }

  getCompanyAccentColor(): string {
    if (!this.job) return AppColors.PRIMARY_DARK;
    const palette: string[] = ['#14B8A6', '#60A5FA', '#A78BFA', '#FB923C', '#FB7185', '#34D399', '#818CF8'];
    let code = 0;
    for (let i = 0; i < this.job.company.length; i++) {
      code += this.job.company.charCodeAt(i) * (i + 1);
    }
    return palette[code % palette.length];
  }

  getCompanyMetaLine(): string {
    if (!this.job) return '';
    const parts: string[] = [];
    if (this.job.companyIndustry.length > 0) parts.push(this.job.companyIndustry);
    if (this.job.companySize.length > 0) parts.push(this.job.companySize);
    if (parts.length === 0) parts.push(this.job.sourceDisplayName);
    return parts.join(' · ');
  }

  getCompanyDataLabel(): string {
    if (!this.job) return '职位来源';
    if (this.job.companyIntro.length > 0 || this.job.companyIndustry.length > 0 || this.job.companySize.length > 0) {
      return '已抓取';
    }
    return '待补全';
  }

  getMapQuery(): string {
    if (!this.job) return '';
    if (this.job.companyAddress.length > 0) {
      return `${this.job.companyAddress} ${this.job.company}`;
    }
    if (this.job.fullLocation.length > 0) {
      return `${this.job.fullLocation} ${this.job.company}`;
    }
    return '';
  }

  getLocationTitle(): string {
    if (!this.job) return '暂无地点';
    if (this.job.companyAddress.length > 0) return this.job.companyAddress;
    if (this.job.fullLocation.length > 0) return this.job.fullLocation;
    if (this.job.isRemote) return '远程工作';
    return '暂无地点';
  }

  getLocationSubtitle(): string {
    if (!this.job) return '';
    if (this.job.companyAddress.length > 0) {
      return '已抓取到具体地址，可用免费 OpenStreetMap 查询周边位置。';
    }
    if (this.job.fullLocation.length > 0) {
      return '当前只有城市级位置，没有精确办公地址。';
    }
    return '原职位暂未提供地址信息。';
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
