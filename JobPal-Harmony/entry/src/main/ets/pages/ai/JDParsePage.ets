import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { aiService, ParsedJobInfo } from '../../services/AIService';
import { Job, JobStatus, DescriptionType } from '../../models/Job';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct JDParsePageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @State jdText: string = '';
  @State isLoading: boolean = false;
  @State parsedResult: ParsedJobInfo | null = null;
  @State showResult: boolean = false;
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


  build() {
    Navigation() {
      Column() {
        if (!this.showResult) {
          // 输入界面
          this.InputView()
        } else {
          // 结果界面
          this.ResultView()
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.BACKGROUND_SECONDARY)
    }
    .title('JD 智能解析')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  InputView() {
    Column() {
      Text('粘贴职位描述（JD），AI 将自动提取关键信息')
        .fontSize(14)
        .fontColor(AppColors.TEXT_SECONDARY)
        .margin({ bottom: 16 })

      Column() {
        TextArea({ placeholder: '在此粘贴职位描述...', text: this.jdText })
          .width('100%')
          .height(300)
          .fontSize(14)
          .backgroundColor(Color.Transparent)
          .onChange((value: string) => {
            this.jdText = value;
          })
      }
      .width('100%')
      .padding(16)
      .backgroundColor(AppColors.BACKGROUND_CARD)
      .borderRadius(12)

      Blank()

      Button(this.isLoading ? '解析中...' : '开始解析')
        .width('100%')
        .height(50)
        .fontSize(16)
        .fontColor('#FFFFFF')
        .backgroundColor(this.jdText.trim().length > 0 ? '#0088FF' : '#CCCCCC')
        .borderRadius(25)
        .enabled(this.jdText.trim().length > 0 && !this.isLoading)
        .margin({ bottom: 40 })
        .onClick(() => {
          this.parseJD();
        })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16, top: 16 })
  }

  @Builder
  ResultView() {
    Scroll() {
      Column() {
        if (this.parsedResult) {
          // 公司信息
          if (this.parsedResult.companyName) {
            this.InfoCard('公司名称', this.parsedResult.companyName)
          }

          // 职位信息
          if (this.parsedResult.position) {
            this.InfoCard('职位名称', this.parsedResult.position)
          }

          // 薪资
          if (this.parsedResult.salary) {
            this.InfoCard('薪资范围', this.parsedResult.salary)
          }

          // 地点
          if (this.parsedResult.location) {
            this.InfoCard('工作地点', this.parsedResult.location)
          }

          // 职位描述
          if (this.parsedResult.description) {
            Column() {
              Text('职位描述')
                .fontSize(14)
                .fontColor(AppColors.TEXT_TERTIARY)
                .margin({ bottom: 8 })

              Text(this.parsedResult.description)
                .fontSize(15)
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

          // 职位要求
          if (this.parsedResult.requirements && this.parsedResult.requirements.length > 0) {
            Column() {
              Text('职位要求')
                .fontSize(14)
                .fontColor(AppColors.TEXT_TERTIARY)
                .margin({ bottom: 8 })

              ForEach(this.parsedResult.requirements, (req: string, index: number) => {
                Row() {
                  Text('•')
                    .fontSize(14)
                    .fontColor('#0088FF')
                    .margin({ right: 8 })

                  Text(req)
                    .fontSize(14)
                    .fontColor(AppColors.TEXT_PRIMARY)
                    .layoutWeight(1)
                }
                .width('100%')
                .margin({ bottom: 6 })
              })
            }
            .width('100%')
            .padding(16)
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
            .margin({ bottom: 12 })
            .alignItems(HorizontalAlign.Start)
          }

          // 福利待遇
          if (this.parsedResult.benefits && this.parsedResult.benefits.length > 0) {
            Column() {
              Text('福利待遇')
                .fontSize(14)
                .fontColor(AppColors.TEXT_TERTIARY)
                .margin({ bottom: 8 })

              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(this.parsedResult.benefits, (benefit: string) => {
                  Text(benefit)
                    .fontSize(13)
                    .fontColor('#34C759')
                    .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                    .backgroundColor('#E8F5E9')
                    .borderRadius(12)
                    .margin({ right: 8, bottom: 8 })
                })
              }
            }
            .width('100%')
            .padding(16)
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
            .margin({ bottom: 24 })
            .alignItems(HorizontalAlign.Start)
          }
        }

        // 操作按钮
        Row({ space: 12 }) {
          Button('重新解析')
            .layoutWeight(1)
            .height(50)
            .fontSize(16)
            .fontColor('#0088FF')
            .backgroundColor('#F0F8FF')
            .borderRadius(25)
            .onClick(() => {
              this.showResult = false;
              this.parsedResult = null;
            })

          Button('保存为职位')
            .layoutWeight(1)
            .height(50)
            .fontSize(16)
            .fontColor('#FFFFFF')
            .backgroundColor('#0088FF')
            .borderRadius(25)
            .onClick(() => {
              this.saveAsJob();
            })
        }
        .width('100%')
        .margin({ bottom: 40 })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 16 })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  InfoCard(label: string, value: string) {
    Column() {
      Text(label)
        .fontSize(14)
        .fontColor(AppColors.TEXT_TERTIARY)
        .margin({ bottom: 4 })

      Text(value)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.TEXT_PRIMARY)
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(12)
    .margin({ bottom: 12 })
    .alignItems(HorizontalAlign.Start)
  }

  async parseJD(): Promise<void> {
    if (this.jdText.trim().length === 0) return;

    this.isLoading = true;

    try {
      this.parsedResult = await aiService.parseJobDescription(this.jdText);
      this.showResult = true;
    } catch (error) {
      console.error('Parse JD error:', JSON.stringify(error));
      // 显示错误提示
    } finally {
      this.isLoading = false;
    }
  }

  async saveAsJob(): Promise<void> {
    if (!this.parsedResult) return;

    const job = new Job(
      this.parsedResult.companyName || '未知公司',
      this.parsedResult.position || '未知职位',
      this.parsedResult.salary || '',
      undefined,
      JobStatus.WISHLIST,
      [],
      undefined,
      this.parsedResult.location,
      this.parsedResult.description,
      undefined,
      undefined,
      undefined,
      undefined,
      false,
      false,
      undefined,
      false,
      undefined,
      DescriptionType.TEXT,
      undefined,
      undefined,
      new Date()
    );

    await dataManager.addJob(job);
    router.back();
  }
}
