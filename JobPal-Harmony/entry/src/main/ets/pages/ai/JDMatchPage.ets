import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { aiService, MatchResult } from '../../services/AIService';
import { Resume } from '../../models/Resume';
import { dataManager } from '../../services/DataManager';

interface RouterParams {
  jobId?: string;
  jobDescription?: string;
}

@Entry
@Component
struct JDMatchPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @State jdText: string = '';
  @State selectedResume: Resume | null = null;
  @State isLoading: boolean = false;
  @State matchResult: MatchResult | null = null;
  @State showResult: boolean = false;
  @State resumes: Resume[] = [];
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


  aboutToAppear(): void {
    // 获取路由参数
    const params = router.getParams() as RouterParams;
    if (params && params.jobDescription) {
      this.jdText = params.jobDescription;
    }
    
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
    .title('简历匹配分析')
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

        // 输入JD
        Column() {
          Text('职位描述（JD）')
            .fontSize(14)
            .fontColor(AppColors.TEXT_TERTIARY)
            .margin({ bottom: 12 })

          TextArea({ placeholder: '粘贴职位描述...', text: this.jdText })
            .width('100%')
            .height(200)
            .fontSize(14)
            .backgroundColor(AppColors.BACKGROUND_TERTIARY)
            .borderRadius(8)
            .onChange((value: string) => {
              this.jdText = value;
            })
        }
        .width('100%')
        .padding(16)
        .backgroundColor(AppColors.BACKGROUND_CARD)
        .borderRadius(12)
        .alignItems(HorizontalAlign.Start)

        Blank()
          .layoutWeight(1)

        Button(this.isLoading ? '分析中...' : '开始分析')
          .width('100%')
          .height(50)
          .fontSize(16)
          .fontColor('#FFFFFF')
          .backgroundColor(this.canAnalyze() ? '#0088FF' : '#CCCCCC')
          .borderRadius(25)
          .enabled(this.canAnalyze() && !this.isLoading)
          .margin({ top: 24, bottom: 40 })
          .onClick(() => {
            this.analyze();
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
        if (this.matchResult) {
          // 匹配分数
          Column() {
            Text('匹配度')
              .fontSize(14)
              .fontColor(AppColors.TEXT_TERTIARY)
              .margin({ bottom: 16 })

            Stack() {
              Progress({ value: this.matchResult.score, total: 100, type: ProgressType.Ring })
                .width(120)
                .height(120)
                .color(this.getScoreColor())
                .backgroundColor(AppColors.BACKGROUND_TERTIARY)
                .style({ strokeWidth: 12 })

              Text(`${this.matchResult.score}`)
                .fontSize(32)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.getScoreColor())
            }

            Text(this.getLevelText())
              .fontSize(16)
              .fontColor(AppColors.TEXT_SECONDARY)
              .margin({ top: 16 })
          }
          .width('100%')
          .padding(24)
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(16)
          .margin({ bottom: 16 })

          // 总结
          if (this.matchResult.summary) {
            Column() {
              Row({ space: 8 }) {
                Text('📝')
                  .fontSize(18)
                Text('匹配总结')
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AppColors.TEXT_PRIMARY)
              }
              .margin({ bottom: 12 })

              Text(this.matchResult.summary)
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

          // 亮点
          if (this.matchResult.highlights && this.matchResult.highlights.length > 0) {
            Column() {
              Row({ space: 8 }) {
                Text('✨')
                  .fontSize(18)
                Text('你的亮点')
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AppColors.TEXT_PRIMARY)
              }
              .margin({ bottom: 12 })

              ForEach(this.matchResult.highlights, (highlight: string) => {
                Row() {
                  Text('✅')
                    .fontSize(14)
                    .margin({ right: 8 })

                  Text(highlight)
                    .fontSize(14)
                    .fontColor(AppColors.TEXT_PRIMARY)
                    .layoutWeight(1)
                }
                .width('100%')
                .margin({ bottom: 8 })
              })
            }
            .width('100%')
            .padding(16)
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
            .margin({ bottom: 12 })
            .alignItems(HorizontalAlign.Start)
          }

          // 差距
          if (this.matchResult.gaps && this.matchResult.gaps.length > 0) {
            Column() {
              Row({ space: 8 }) {
                Text('⚠️')
                  .fontSize(18)
                Text('需要提升')
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AppColors.TEXT_PRIMARY)
              }
              .margin({ bottom: 12 })

              ForEach(this.matchResult.gaps, (gap: string) => {
                Row() {
                  Text('⚠️')
                    .fontSize(14)
                    .margin({ right: 8 })

                  Text(gap)
                    .fontSize(14)
                    .fontColor(AppColors.TEXT_PRIMARY)
                    .layoutWeight(1)
                }
                .width('100%')
                .margin({ bottom: 8 })
              })
            }
            .width('100%')
            .padding(16)
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
            .margin({ bottom: 12 })
            .alignItems(HorizontalAlign.Start)
          }

          // 简历优化建议
          if (this.matchResult.suggestionsForResume && this.matchResult.suggestionsForResume.length > 0) {
            Column() {
              Row({ space: 8 }) {
                Text('💡')
                  .fontSize(18)
                Text('简历优化建议')
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AppColors.TEXT_PRIMARY)
              }
              .margin({ bottom: 12 })

              ForEach(this.matchResult.suggestionsForResume, (suggestion: string, index: number) => {
                Row() {
                  Text(`${index + 1}.`)
                    .fontSize(14)
                    .fontColor('#0088FF')
                    .margin({ right: 8 })

                  Text(suggestion)
                    .fontSize(14)
                    .fontColor(AppColors.TEXT_PRIMARY)
                    .layoutWeight(1)
                }
                .width('100%')
                .margin({ bottom: 8 })
              })
            }
            .width('100%')
            .padding(16)
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
            .margin({ bottom: 12 })
            .alignItems(HorizontalAlign.Start)
          }

          // 求职建议
          if (this.matchResult.suggestionsForDecision) {
            Column() {
              Row({ space: 8 }) {
                Text('🎯')
                  .fontSize(18)
                Text('求职建议')
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AppColors.TEXT_PRIMARY)
              }
              .margin({ bottom: 12 })

              Text(this.matchResult.suggestionsForDecision)
                .fontSize(14)
                .fontColor(AppColors.TEXT_PRIMARY)
                .lineHeight(22)
            }
            .width('100%')
            .padding(16)
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
            .margin({ bottom: 24 })
            .alignItems(HorizontalAlign.Start)
          }

          Button('重新分析')
            .width('100%')
            .height(50)
            .fontSize(16)
            .fontColor('#0088FF')
            .backgroundColor('#F0F8FF')
            .borderRadius(25)
            .margin({ bottom: 40 })
            .onClick(() => {
              this.showResult = false;
              this.matchResult = null;
            })
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 16 })
    }
    .width('100%')
    .height('100%')
  }

  canAnalyze(): boolean {
    return this.selectedResume !== null && this.jdText.trim().length > 0;
  }

  getScoreColor(): string {
    if (!this.matchResult) return '#999999';
    const level = this.matchResult.level.toLowerCase();
    if (level === 'high') return '#34C759';
    if (level === 'medium') return '#FF9500';
    return '#FF3B30';
  }

  getLevelText(): string {
    if (!this.matchResult) return '';
    const level = this.matchResult.level.toLowerCase();
    if (level === 'high') return '匹配度高';
    if (level === 'medium') return '匹配度一般';
    if (level === 'low') return '匹配度较低';
    return this.matchResult.level;
  }

  async analyze(): Promise<void> {
    if (!this.canAnalyze()) return;

    this.isLoading = true;

    try {
      // 获取简历文本内容（暂时使用简历名称，后续可以提取PDF内容）
      const resumeText = `简历: ${this.selectedResume?.name}\n文件类型: ${this.selectedResume?.fileType}`;

      // 使用完整JD文本匹配模式
      this.matchResult = await aiService.matchJobWithResume(
        resumeText,
        this.jdText,
        undefined,
        undefined,
        undefined,
        undefined,
        undefined,
        'full',
        'zh'
      );
      this.showResult = true;
    } catch (error) {
      console.error('Match analysis error:', JSON.stringify(error));
      // 显示错误提示
      AlertDialog.show({
        title: '分析失败',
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
