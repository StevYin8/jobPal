import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { dataManager } from '../../services/DataManager';
import { CareerProfile, Skill, Education, Experience, Project } from '../../models/CareerProfile';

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

  onPageShow(): void {
    // 每次页面显示时重新加载数据，确保完整度更新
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
            this.BasicInfoSection()

            // 技能
            this.SkillsSection()

            // 教育经历
            this.EducationSection()

            // 工作经历
            this.ExperienceSection()

            // 项目经历
            this.ProjectSection()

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

  // 基本信息板块
  @Builder
  BasicInfoSection() {
    Column() {
      Row() {
        Text('📝')
          .fontSize(24)
          .margin({ right: 12 })

        Text('基本信息')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.TEXT_PRIMARY)
          .layoutWeight(1)

        Image($r('sys.symbol.chevron_right'))
          .width(16)
          .height(16)
          .fillColor(AppColors.TEXT_TERTIARY)
      }
      .width('100%')
      .onClick(() => {
        router.pushUrl({ url: 'pages/profile/career/BasicInfoPage' });
      })

      // 内容预览
      if (this.profile.headline || this.profile.location || this.profile.yearsOfExperience > 0) {
        Column() {
          if (this.profile.headline) {
            Row() {
              Text('职业头衔')
                .fontSize(13)
                .fontColor(AppColors.TEXT_TERTIARY)
                .width(70)
              Text(this.profile.headline)
                .fontSize(14)
                .fontColor(AppColors.TEXT_PRIMARY)
                .layoutWeight(1)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .width('100%')
            .margin({ top: 12 })
          }

          if (this.profile.location) {
            Row() {
              Text('所在城市')
                .fontSize(13)
                .fontColor(AppColors.TEXT_TERTIARY)
                .width(70)
              Text(this.profile.location)
                .fontSize(14)
                .fontColor(AppColors.TEXT_PRIMARY)
            }
            .width('100%')
            .margin({ top: 8 })
          }

          if (this.profile.yearsOfExperience > 0) {
            Row() {
              Text('工作年限')
                .fontSize(13)
                .fontColor(AppColors.TEXT_TERTIARY)
                .width(70)
              Text(this.profile.yearsOfExperience >= 20 ? '20年+' : `${this.profile.yearsOfExperience}年`)
                .fontSize(14)
                .fontColor(AppColors.TEXT_PRIMARY)
            }
            .width('100%')
            .margin({ top: 8 })
          }
        }
        .width('100%')
        .padding({ top: 4 })
      } else {
        Text('点击填写基本信息')
          .fontSize(13)
          .fontColor(AppColors.TEXT_TERTIARY)
          .margin({ top: 12 })
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(12)
    .margin({ bottom: 12 })
  }

  // 技能板块
  @Builder
  SkillsSection() {
    Column() {
      Row() {
        Text('💡')
          .fontSize(24)
          .margin({ right: 12 })

        Text('专业技能')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.TEXT_PRIMARY)
          .layoutWeight(1)

        if (this.profile.skills.length > 0) {
          Text(`${this.profile.skills.length}项`)
            .fontSize(13)
            .fontColor(AppColors.TEXT_TERTIARY)
            .margin({ right: 8 })
        }

        Image($r('sys.symbol.chevron_right'))
          .width(16)
          .height(16)
          .fillColor(AppColors.TEXT_TERTIARY)
      }
      .width('100%')
      .onClick(() => {
        router.pushUrl({ url: 'pages/profile/career/SkillsPage' });
      })

      // 技能标签预览
      if (this.profile.skills.length > 0) {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.profile.skills.slice(0, 6), (skill: Skill) => {
            Text(skill.name)
              .fontSize(12)
              .fontColor(AppColors.PRIMARY)
              .backgroundColor('#E8F4FD')
              .borderRadius(12)
              .padding({ left: 10, right: 10, top: 4, bottom: 4 })
              .margin({ right: 6, top: 8 })
          })
          if (this.profile.skills.length > 6) {
            Text(`+${this.profile.skills.length - 6}`)
              .fontSize(12)
              .fontColor(AppColors.TEXT_TERTIARY)
              .backgroundColor(AppColors.BACKGROUND_TERTIARY)
              .borderRadius(12)
              .padding({ left: 10, right: 10, top: 4, bottom: 4 })
              .margin({ top: 8 })
          }
        }
        .width('100%')
      } else {
        Text('点击添加专业技能')
          .fontSize(13)
          .fontColor(AppColors.TEXT_TERTIARY)
          .margin({ top: 12 })
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(12)
    .margin({ bottom: 12 })
  }

  // 教育经历板块
  @Builder
  EducationSection() {
    Column() {
      Row() {
        Text('🎓')
          .fontSize(24)
          .margin({ right: 12 })

        Text('教育经历')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.TEXT_PRIMARY)
          .layoutWeight(1)

        if (this.profile.educations.length > 0) {
          Text(`${this.profile.educations.length}段`)
            .fontSize(13)
            .fontColor(AppColors.TEXT_TERTIARY)
            .margin({ right: 8 })
        }

        Image($r('sys.symbol.chevron_right'))
          .width(16)
          .height(16)
          .fillColor(AppColors.TEXT_TERTIARY)
      }
      .width('100%')

      // 教育经历预览
      if (this.profile.educations.length > 0) {
        Column() {
          ForEach(this.profile.educations.slice(0, 2), (edu: Education) => {
            Row() {
              Column() {
                Text(edu.school)
                  .fontSize(14)
                  .fontColor(AppColors.TEXT_PRIMARY)
                  .fontWeight(FontWeight.Medium)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })

                Row() {
                  if (edu.major) {
                    Text(edu.major)
                      .fontSize(12)
                      .fontColor(AppColors.TEXT_SECONDARY)
                  }
                  if (edu.degree) {
                    Text(` · ${edu.getDegreeText()}`)
                      .fontSize(12)
                      .fontColor(AppColors.TEXT_SECONDARY)
                  }
                }
                .margin({ top: 2 })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Text(edu.getDateRangeText())
                .fontSize(11)
                .fontColor(AppColors.TEXT_TERTIARY)
            }
            .width('100%')
            .padding({ top: 10, bottom: 10 })
            .borderWidth({ bottom: 0.5 })
            .borderColor('#F0F0F0')
          })
        }
        .width('100%')
      } else {
        Text('点击添加教育经历')
          .fontSize(13)
          .fontColor(AppColors.TEXT_TERTIARY)
          .margin({ top: 12 })
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(12)
    .margin({ bottom: 12 })
    .onClick(() => {
      router.pushUrl({ url: 'pages/profile/career/EducationPage' });
    })
  }

  // 工作经历板块
  @Builder
  ExperienceSection() {
    Column() {
      Row() {
        Text('💼')
          .fontSize(24)
          .margin({ right: 12 })

        Text('工作经历')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.TEXT_PRIMARY)
          .layoutWeight(1)

        if (this.profile.experiences.length > 0) {
          Text(`${this.profile.experiences.length}段`)
            .fontSize(13)
            .fontColor(AppColors.TEXT_TERTIARY)
            .margin({ right: 8 })
        }

        Image($r('sys.symbol.chevron_right'))
          .width(16)
          .height(16)
          .fillColor(AppColors.TEXT_TERTIARY)
      }
      .width('100%')

      // 工作经历预览
      if (this.profile.experiences.length > 0) {
        Column() {
          ForEach(this.profile.experiences.slice(0, 2), (exp: Experience) => {
            Row() {
              Column() {
                Text(exp.company)
                  .fontSize(14)
                  .fontColor(AppColors.TEXT_PRIMARY)
                  .fontWeight(FontWeight.Medium)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })

                Text(exp.position)
                  .fontSize(12)
                  .fontColor(AppColors.TEXT_SECONDARY)
                  .margin({ top: 2 })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Text(exp.getDateRangeText())
                .fontSize(11)
                .fontColor(AppColors.TEXT_TERTIARY)
            }
            .width('100%')
            .padding({ top: 10, bottom: 10 })
            .borderWidth({ bottom: 0.5 })
            .borderColor('#F0F0F0')
          })
        }
        .width('100%')
      } else {
        Text('点击添加工作经历')
          .fontSize(13)
          .fontColor(AppColors.TEXT_TERTIARY)
          .margin({ top: 12 })
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(12)
    .margin({ bottom: 12 })
    .onClick(() => {
      router.pushUrl({ url: 'pages/profile/career/ExperiencePage' });
    })
  }

  // 项目经历板块
  @Builder
  ProjectSection() {
    Column() {
      Row() {
        Text('🚀')
          .fontSize(24)
          .margin({ right: 12 })

        Text('项目经历')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppColors.TEXT_PRIMARY)
          .layoutWeight(1)

        if (this.profile.projects.length > 0) {
          Text(`${this.profile.projects.length}个`)
            .fontSize(13)
            .fontColor(AppColors.TEXT_TERTIARY)
            .margin({ right: 8 })
        }

        Image($r('sys.symbol.chevron_right'))
          .width(16)
          .height(16)
          .fillColor(AppColors.TEXT_TERTIARY)
      }
      .width('100%')

      // 项目经历预览
      if (this.profile.projects.length > 0) {
        Column() {
          ForEach(this.profile.projects.slice(0, 2), (proj: Project) => {
            Row() {
              Column() {
                Text(proj.name)
                  .fontSize(14)
                  .fontColor(AppColors.TEXT_PRIMARY)
                  .fontWeight(FontWeight.Medium)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })

                if (proj.role) {
                  Text(proj.role)
                    .fontSize(12)
                    .fontColor(AppColors.TEXT_SECONDARY)
                    .margin({ top: 2 })
                }
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Text(proj.getDateRangeText())
                .fontSize(11)
                .fontColor(AppColors.TEXT_TERTIARY)
            }
            .width('100%')
            .padding({ top: 10, bottom: 10 })
            .borderWidth({ bottom: 0.5 })
            .borderColor('#F0F0F0')
          })
        }
        .width('100%')
      } else {
        Text('点击添加项目经历')
          .fontSize(13)
          .fontColor(AppColors.TEXT_TERTIARY)
          .margin({ top: 12 })
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(12)
    .margin({ bottom: 12 })
    .onClick(() => {
      router.pushUrl({ url: 'pages/profile/career/ProjectPage' });
    })
  }
}
