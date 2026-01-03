import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { aiService, OptimizedResume } from '../../services/AIService';
import { Resume } from '../../models/Resume';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct ResumeOptimizePageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @State selectedResume: Resume | null = null;
  @State targetJobTitle: string = '';
  @State targetJdText: string = '';
  @State language: string = 'zh';
  @State tone: string = 'professional';
  @State isLoading: boolean = false;
  @State optimizedResult: OptimizedResume | null = null;
  @State showResult: boolean = false;
  @State resumes: Resume[] = [];
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


  aboutToAppear(): void {
    this.resumes = dataManager.getResumes();
    this.selectedResume = dataManager.getDefaultResume() ?? null;
  }

  build() {
    Navigation() {
      Column() {
        if (!this.showResult) {
          this.InputView()
        } else {
          this.ResultView()
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.BACKGROUND_SECONDARY)
    }
    .title('简历优化')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  InputView() {
    Scroll() {
      Column() {
        // 选择简历
        Column() {
          Text('选择简历')
            .fontSize(14)
            .fontColor(AppColors.TEXT_TERTIARY)
            .margin({ bottom: 12 })

          if (this.resumes.length === 0) {
            Column() {
              Text('暂无简历，请先上传简历')
                .fontSize(14)
                .fontColor(AppColors.TEXT_TERTIARY)

              Button('去上传')
                .height(36)
                .fontSize(14)
                .fontColor('#0088FF')
                .backgroundColor('#F0F8FF')
                .borderRadius(18)
                .margin({ top: 12 })
                .onClick(() => {
                  router.pushUrl({ url: 'pages/profile/ResumeManagementPage' });
                })
            }
            .width('100%')
            .padding(20)
          } else {
            ForEach(this.resumes, (resume: Resume) => {
              Row() {
                Column() {
                  Text(resume.name)
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(AppColors.TEXT_PRIMARY)

                  Text(`${resume.fileType} · ${resume.fileSize}`)
                    .fontSize(12)
                    .fontColor(AppColors.TEXT_TERTIARY)
                    .margin({ top: 2 })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                if (this.selectedResume?.id === resume.id) {
                  Text('✅')
                    .fontSize(14)
                } else {
                  Circle()
                    .width(22)
                    .height(22)
                    .fill(Color.Transparent)
                    .stroke('#CCCCCC')
                    .strokeWidth(2)
                }
              }
              .width('100%')
              .padding(12)
              .backgroundColor(this.selectedResume?.id === resume.id ? '#F0F8FF' : '#F8F8F8')
              .borderRadius(10)
              .margin({ bottom: 8 })
              .onClick(() => {
                this.selectedResume = resume;
              })
            }, (resume: Resume) => resume.id)
          }
        }
        .width('100%')
        .padding(16)
        .backgroundColor(AppColors.BACKGROUND_CARD)
        .borderRadius(12)
        .margin({ bottom: 16 })
        .alignItems(HorizontalAlign.Start)

        // 目标职位（可选）
        Column() {
          Text('目标职位（可选）')
            .fontSize(14)
            .fontColor(AppColors.TEXT_TERTIARY)
            .margin({ bottom: 12 })

          TextInput({ placeholder: '例如：高级前端工程师', text: this.targetJobTitle })
            .width('100%')
            .height(44)
            .fontSize(14)
            .backgroundColor(AppColors.BACKGROUND_TERTIARY)
            .borderRadius(8)
            .onChange((value: string) => {
              this.targetJobTitle = value;
            })
        }
        .width('100%')
        .padding(16)
        .backgroundColor(AppColors.BACKGROUND_CARD)
        .borderRadius(12)
        .margin({ bottom: 16 })
        .alignItems(HorizontalAlign.Start)

        // 目标JD（可选）
        Column() {
          Text('目标职位描述（可选）')
            .fontSize(14)
            .fontColor(AppColors.TEXT_TERTIARY)
            .margin({ bottom: 12 })

          TextArea({ placeholder: '粘贴目标职位的JD，AI会针对性优化...', text: this.targetJdText })
            .width('100%')
            .height(150)
            .fontSize(14)
            .backgroundColor(AppColors.BACKGROUND_TERTIARY)
            .borderRadius(8)
            .onChange((value: string) => {
              this.targetJdText = value;
            })
        }
        .width('100%')
        .padding(16)
        .backgroundColor(AppColors.BACKGROUND_CARD)
        .borderRadius(12)
        .margin({ bottom: 16 })
        .alignItems(HorizontalAlign.Start)

        // 语言和风格
        Column() {
          Text('优化选项')
            .fontSize(14)
            .fontColor(AppColors.TEXT_TERTIARY)
            .margin({ bottom: 12 })

          Row() {
            Text('语言：')
              .fontSize(14)
              .fontColor(AppColors.TEXT_SECONDARY)

            Radio({ value: 'zh', group: 'language' })
              .checked(this.language === 'zh')
              .onChange((isChecked: boolean) => {
                if (isChecked) this.language = 'zh';
              })
            Text('中文')
              .fontSize(14)
              .margin({ left: 4, right: 16 })

            Radio({ value: 'en', group: 'language' })
              .checked(this.language === 'en')
              .onChange((isChecked: boolean) => {
                if (isChecked) this.language = 'en';
              })
            Text('英文')
              .fontSize(14)
              .margin({ left: 4 })
          }
          .width('100%')
          .margin({ bottom: 12 })

          Row() {
            Text('风格：')
              .fontSize(14)
              .fontColor(AppColors.TEXT_SECONDARY)

            Radio({ value: 'professional', group: 'tone' })
              .checked(this.tone === 'professional')
              .onChange((isChecked: boolean) => {
                if (isChecked) this.tone = 'professional';
              })
            Text('专业')
              .fontSize(14)
              .margin({ left: 4, right: 16 })

            Radio({ value: 'casual', group: 'tone' })
              .checked(this.tone === 'casual')
              .onChange((isChecked: boolean) => {
                if (isChecked) this.tone = 'casual';
              })
            Text('轻松')
              .fontSize(14)
              .margin({ left: 4 })
          }
          .width('100%')
        }
        .width('100%')
        .padding(16)
        .backgroundColor(AppColors.BACKGROUND_CARD)
        .borderRadius(12)
        .alignItems(HorizontalAlign.Start)

        Blank()
          .layoutWeight(1)

        Button(this.isLoading ? '优化中...' : '开始优化')
          .width('100%')
          .height(50)
          .fontSize(16)
          .fontColor('#FFFFFF')
          .backgroundColor(this.canOptimize() ? '#0088FF' : '#CCCCCC')
          .borderRadius(25)
          .enabled(this.canOptimize() && !this.isLoading)
          .margin({ top: 24, bottom: 40 })
          .onClick(() => {
            this.optimize();
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 16 })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  ResultView() {
    Scroll() {
      Column() {
        if (this.optimizedResult) {
          // 总结
          if (this.optimizedResult.summary) {
            Column() {
              Row({ space: 8 }) {
                Text('📝')
                  .fontSize(18)
                Text('优化总结')
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AppColors.TEXT_PRIMARY)
              }
              .margin({ bottom: 12 })

              Text(this.optimizedResult.summary)
                .fontSize(14)
                .fontColor(AppColors.TEXT_PRIMARY)
                .lineHeight(22)
            }
            .width('100%')
            .padding(16)
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
            .margin({ bottom: 12 })
            .alignItems(HorizontalAlign.Start)
          }

          // 项目经验
          if (this.optimizedResult.projects && this.optimizedResult.projects.length > 0) {
            Column() {
              Row({ space: 8 }) {
                Text('💼')
                  .fontSize(18)
                Text('优化后的项目经验')
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AppColors.TEXT_PRIMARY)
              }
              .margin({ bottom: 12 })

              ForEach(this.optimizedResult.projects, (project) => {
                Column() {
                  Text(project.title)
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(AppColors.TEXT_PRIMARY)
                    .margin({ bottom: 8 })

                  Text(project.content)
                    .fontSize(14)
                    .fontColor(AppColors.TEXT_SECONDARY)
                    .lineHeight(22)
                }
                .width('100%')
                .padding(12)
                .backgroundColor('#F8F8F8')
                .borderRadius(8)
                .margin({ bottom: 8 })
                .alignItems(HorizontalAlign.Start)
              })
            }
            .width('100%')
            .padding(16)
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
            .margin({ bottom: 12 })
            .alignItems(HorizontalAlign.Start)
          }

          // 技能
          if (this.optimizedResult.skills && this.optimizedResult.skills.length > 0) {
            Column() {
              Row({ space: 8 }) {
                Text('🛠️')
                  .fontSize(18)
                Text('优化后的技能')
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AppColors.TEXT_PRIMARY)
              }
              .margin({ bottom: 12 })

              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(this.optimizedResult.skills, (skill: string) => {
                  Text(skill)
                    .fontSize(13)
                    .fontColor('#0088FF')
                    .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                    .backgroundColor('#F0F8FF')
                    .borderRadius(12)
                    .margin({ right: 8, bottom: 8 })
                })
              }
            }
            .width('100%')
            .padding(16)
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
            .margin({ bottom: 12 })
            .alignItems(HorizontalAlign.Start)
          }

          // 完整Markdown
          if (this.optimizedResult.rawMarkdown) {
            Column() {
              Row({ space: 8 }) {
                Text('📄')
                  .fontSize(18)
                Text('完整优化结果')
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AppColors.TEXT_PRIMARY)
              }
              .margin({ bottom: 12 })

              Text(this.optimizedResult.rawMarkdown)
                .fontSize(13)
                .fontColor(AppColors.TEXT_PRIMARY)
                .lineHeight(20)
                .fontFamily('monospace')
            }
            .width('100%')
            .padding(16)
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
            .margin({ bottom: 24 })
            .alignItems(HorizontalAlign.Start)
          }

          Button('重新优化')
            .width('100%')
            .height(50)
            .fontSize(16)
            .fontColor('#0088FF')
            .backgroundColor('#F0F8FF')
            .borderRadius(25)
            .margin({ bottom: 40 })
            .onClick(() => {
              this.showResult = false;
              this.optimizedResult = null;
            })
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 16 })
    }
    .width('100%')
    .height('100%')
  }

  canOptimize(): boolean {
    return this.selectedResume !== null;
  }

  async optimize(): Promise<void> {
    if (!this.canOptimize()) return;

    this.isLoading = true;

    try {
      // 获取简历文本内容（暂时使用简历名称，后续可以提取PDF内容）
      const resumeText = `简历: ${this.selectedResume?.name}\n文件类型: ${this.selectedResume?.fileType}`;

      this.optimizedResult = await aiService.optimizeResume(
        resumeText,
        this.targetJobTitle || undefined,
        this.targetJdText || undefined,
        this.language,
        this.tone
      );
      this.showResult = true;
    } catch (error) {
      console.error('Optimize resume error:', JSON.stringify(error));
      AlertDialog.show({
        title: '优化失败',
        message: '网络连接出现问题，请稍后重试',
        confirm: {
          value: '确定',
          action: () => {}
        }
      });
    } finally {
      this.isLoading = false;
    }
  }
}
