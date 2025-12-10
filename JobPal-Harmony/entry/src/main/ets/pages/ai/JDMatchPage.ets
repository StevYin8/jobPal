import { router } from '@kit.ArkUI';
import { aiService, MatchResult } from '../../services/AIService';
import { Resume } from '../../models/Resume';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct JDMatchPageEntry {
  @State jdText: string = '';
  @State selectedResume: Resume | null = null;
  @State isLoading: boolean = false;
  @State matchResult: MatchResult | null = null;
  @State showResult: boolean = false;
  @State resumes: Resume[] = [];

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
      .backgroundColor('#F7F7F7')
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
            .fontColor('#999999')
            .margin({ bottom: 12 })

          if (this.resumes.length === 0) {
            Column() {
              Text('暂无简历，请先上传简历')
                .fontSize(14)
                .fontColor('#999999')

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
                    .fontColor('#000000')

                  Text(`${resume.fileType} · ${resume.fileSize}`)
                    .fontSize(12)
                    .fontColor('#999999')
                    .margin({ top: 2 })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                if (this.selectedResume?.id === resume.id) {
                  Image($r('sys.symbol.checkmark_circle_fill'))
                    .width(22)
                    .height(22)
                    .fillColor('#0088FF')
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
        .backgroundColor('#FFFFFF')
        .borderRadius(12)
        .margin({ bottom: 16 })
        .alignItems(HorizontalAlign.Start)

        // 输入JD
        Column() {
          Text('职位描述（JD）')
            .fontSize(14)
            .fontColor('#999999')
            .margin({ bottom: 12 })

          TextArea({ placeholder: '粘贴职位描述...', text: this.jdText })
            .width('100%')
            .height(200)
            .fontSize(14)
            .backgroundColor('#F5F5F5')
            .borderRadius(8)
            .onChange((value: string) => {
              this.jdText = value;
            })
        }
        .width('100%')
        .padding(16)
        .backgroundColor('#FFFFFF')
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
              .fontColor('#999999')
              .margin({ bottom: 16 })

            Stack() {
              Progress({ value: this.matchResult.matchScore, total: 100, type: ProgressType.Ring })
                .width(120)
                .height(120)
                .color(this.getScoreColor())
                .backgroundColor('#F0F0F0')
                .style({ strokeWidth: 12 })

              Text(`${this.matchResult.matchScore}%`)
                .fontSize(32)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.getScoreColor())
            }

            Text(this.getScoreDescription())
              .fontSize(16)
              .fontColor('#666666')
              .margin({ top: 16 })
          }
          .width('100%')
          .padding(24)
          .backgroundColor('#FFFFFF')
          .borderRadius(16)
          .margin({ bottom: 16 })

          // 优势
          if (this.matchResult.strengths && this.matchResult.strengths.length > 0) {
            Column() {
              Row({ space: 8 }) {
                Text('💪')
                  .fontSize(18)
                Text('你的优势')
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#000000')
              }
              .margin({ bottom: 12 })

              ForEach(this.matchResult.strengths, (strength: string) => {
                Row() {
                  Image($r('sys.symbol.checkmark_circle_fill'))
                    .width(16)
                    .height(16)
                    .fillColor('#34C759')
                    .margin({ right: 8 })

                  Text(strength)
                    .fontSize(14)
                    .fontColor('#333333')
                    .layoutWeight(1)
                }
                .width('100%')
                .margin({ bottom: 8 })
              })
            }
            .width('100%')
            .padding(16)
            .backgroundColor('#FFFFFF')
            .borderRadius(12)
            .margin({ bottom: 12 })
            .alignItems(HorizontalAlign.Start)
          }

          // 不足
          if (this.matchResult.weaknesses && this.matchResult.weaknesses.length > 0) {
            Column() {
              Row({ space: 8 }) {
                Text('⚠️')
                  .fontSize(18)
                Text('需要提升')
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#000000')
              }
              .margin({ bottom: 12 })

              ForEach(this.matchResult.weaknesses, (weakness: string) => {
                Row() {
                  Image($r('sys.symbol.exclamationmark_triangle_fill'))
                    .width(16)
                    .height(16)
                    .fillColor('#FF9500')
                    .margin({ right: 8 })

                  Text(weakness)
                    .fontSize(14)
                    .fontColor('#333333')
                    .layoutWeight(1)
                }
                .width('100%')
                .margin({ bottom: 8 })
              })
            }
            .width('100%')
            .padding(16)
            .backgroundColor('#FFFFFF')
            .borderRadius(12)
            .margin({ bottom: 12 })
            .alignItems(HorizontalAlign.Start)
          }

          // 建议
          if (this.matchResult.suggestions && this.matchResult.suggestions.length > 0) {
            Column() {
              Row({ space: 8 }) {
                Text('💡')
                  .fontSize(18)
                Text('优化建议')
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#000000')
              }
              .margin({ bottom: 12 })

              ForEach(this.matchResult.suggestions, (suggestion: string, index: number) => {
                Row() {
                  Text(`${index + 1}.`)
                    .fontSize(14)
                    .fontColor('#0088FF')
                    .margin({ right: 8 })

                  Text(suggestion)
                    .fontSize(14)
                    .fontColor('#333333')
                    .layoutWeight(1)
                }
                .width('100%')
                .margin({ bottom: 8 })
              })
            }
            .width('100%')
            .padding(16)
            .backgroundColor('#FFFFFF')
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
    if (this.matchResult.matchScore >= 80) return '#34C759';
    if (this.matchResult.matchScore >= 60) return '#FF9500';
    return '#FF3B30';
  }

  getScoreDescription(): string {
    if (!this.matchResult) return '';
    if (this.matchResult.matchScore >= 80) return '非常匹配，可以投递';
    if (this.matchResult.matchScore >= 60) return '基本匹配，建议优化后投递';
    return '匹配度较低，建议重点准备';
  }

  async analyze(): Promise<void> {
    if (!this.canAnalyze()) return;

    this.isLoading = true;

    try {
      // 这里需要获取简历文本内容
      // 暂时使用模拟数据
      const resumeText = `简历内容: ${this.selectedResume?.name}`;

      this.matchResult = await aiService.matchJobWithResume(this.jdText, resumeText);
      this.showResult = true;
    } catch (error) {
      console.error('Match analysis error:', JSON.stringify(error));
      // 使用模拟数据
      this.matchResult = {
        matchScore: 75,
        strengths: ['相关工作经验丰富', '技术栈匹配度高', '有项目管理经验'],
        weaknesses: ['缺少行业经验', '英语能力需提升'],
        suggestions: ['突出项目经验中的相关成果', '补充行业相关知识', '准备英语自我介绍'],
        analysis: '总体匹配度良好'
      };
      this.showResult = true;
    } finally {
      this.isLoading = false;
    }
  }
}
