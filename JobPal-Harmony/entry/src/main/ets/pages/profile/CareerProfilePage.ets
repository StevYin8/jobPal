import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { dataManager } from '../../services/DataManager';
import { CareerProfile, Skill, Education, Experience, Project, JobPreference } from '../../models/CareerProfile';

@Entry
@Component
struct CareerProfilePageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;
  @State profile: CareerProfile = new CareerProfile();
  @State isLoading: boolean = true;
  @State isSaving: boolean = false;

  onThemeChange(): void {}

  aboutToAppear(): void {
    this.loadProfile();
  }

  async loadProfile(): Promise<void> {
    this.isLoading = true;
    try {
      const saved = await dataManager.getCareerProfile();
      if (saved) {
        this.profile = saved;
      }
      this.profile.calculateCompleteness();
    } catch (error) {
      console.error('Load career profile error:', JSON.stringify(error));
    }
    this.isLoading = false;
  }

  build() {
    Navigation() {
      if (this.isLoading) {
        Column() {
          LoadingProgress()
            .width(40)
            .height(40)
            .color(AppColors.PRIMARY)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        Scroll() {
          Column() {
            // 完整度卡片
            this.CompletenessCard()

            // 基本信息
            this.SectionCard('基本信息', '📝', () => {
              router.pushUrl({ url: 'pages/profile/career/BasicInfoPage' });
            })

            // 技能
            this.SectionCard('专业技能', '💡', () => {
              router.pushUrl({ url: 'pages/profile/career/SkillsPage' });
            }, this.profile.skills.length > 0 ? `${this.profile.skills.length}项技能` : undefined)

            // 教育经历
            this.SectionCard('教育经历', '🎓', () => {
              router.pushUrl({ url: 'pages/profile/career/EducationPage' });
            }, this.profile.educations.length > 0 ? `${this.profile.educations.length}段经历` : undefined)

            // 工作经历
            this.SectionCard('工作经历', '💼', () => {
              router.pushUrl({ url: 'pages/profile/career/ExperiencePage' });
            }, this.profile.experiences.length > 0 ? `${this.profile.experiences.length}段经历` : undefined)

            // 项目经历
            this.SectionCard('项目经历', '🚀', () => {
              router.pushUrl({ url: 'pages/profile/career/ProjectPage' });
            }, this.profile.projects.length > 0 ? `${this.profile.projects.length}个项目` : undefined)

            // 求职意向
            this.SectionCard('求职意向', '🎯', () => {
              router.pushUrl({ url: 'pages/profile/JobIntentionPage' });
            }, this.profile.jobPreference.position || undefined)

            // 底部间距
            Column().height(40)
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 16 })
        }
        .width('100%')
        .height('100%')
        .backgroundColor(AppColors.BACKGROUND_SECONDARY)
      }
    }
    .title('职业档案')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  CompletenessCard() {
    Column() {
      Row() {
        Column() {
          Text('档案完整度')
            .fontSize(14)
            .fontColor(AppColors.TEXT_SECONDARY)

          Row() {
            Text(`${this.profile.completeness}`)
              .fontSize(36)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.PRIMARY)

            Text('%')
              .fontSize(18)
              .fontColor(AppColors.PRIMARY)
              .margin({ left: 2, top: 12 })
          }
        }
        .alignItems(HorizontalAlign.Start)

        Blank()

        // 圆形进度
        Stack() {
          Progress({ value: this.profile.completeness, total: 100, type: ProgressType.Ring })
            .width(70)
            .height(70)
            .color(AppColors.PRIMARY)
            .backgroundColor('#E8E8E8')
            .style({ strokeWidth: 8 })

          Text(this.getCompletenessEmoji())
            .fontSize(24)
        }
      }
      .width('100%')

      // 提示文字
      Text(this.getCompleteTip())
        .fontSize(13)
        .fontColor(AppColors.TEXT_TERTIARY)
        .margin({ top: 12 })
        .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(12)
    .margin({ bottom: 16 })
  }

  getCompletenessEmoji(): string {
    if (this.profile.completeness >= 80) return '🎉';
    if (this.profile.completeness >= 60) return '👍';
    if (this.profile.completeness >= 40) return '💪';
    return '✨';
  }

  getCompleteTip(): string {
    if (this.profile.completeness >= 80) {
      return '档案已经很完善了，继续保持！';
    }
    if (this.profile.skills.length === 0) {
      return '添加技能标签，让 AI 更好地匹配职位';
    }
    if (this.profile.experiences.length === 0) {
      return '添加工作经历，提升简历竞争力';
    }
    if (this.profile.educations.length === 0) {
      return '添加教育经历，完善个人背景';
    }
    if (!this.profile.headline) {
      return '填写职业头衔，让招聘者快速了解你';
    }
    return '继续完善档案，获得更精准的职位推荐';
  }

  @Builder
  SectionCard(title: string, icon: string, onClick: () => void, subtitle?: string) {
    Row() {
      Text(icon)
        .fontSize(24)
        .margin({ right: 12 })

      Column() {
        Text(title)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.TEXT_PRIMARY)

        if (subtitle) {
          Text(subtitle)
            .fontSize(13)
            .fontColor(AppColors.TEXT_TERTIARY)
            .margin({ top: 2 })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Image($r('sys.symbol.chevron_right'))
        .width(16)
        .height(16)
        .fillColor(AppColors.TEXT_TERTIARY)
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(12)
    .margin({ bottom: 12 })
    .onClick(onClick)
  }
}
