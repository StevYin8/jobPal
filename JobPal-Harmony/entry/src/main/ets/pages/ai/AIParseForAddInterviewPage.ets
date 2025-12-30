import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { aiService, ParsedInterviewInfo } from '../../services/AIService';

// 解析结果参数接口
interface ParseResultParams {
  date?: string;
  startTime?: string;
  endTime?: string;
  interviewType?: string;
  interviewForm?: string;
  location?: string;
  onlineUrl?: string;
  notes?: string;
}

interface RouterParams {
  jobId?: string;
  companyName?: string;
  position?: string;
}

@Entry
@Component
struct AIParseForAddInterviewPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @State jobId: string = '';
  @State companyName: string = '';
  @State jobPosition: string = '';
  @State inputText: string = '';
  @State isProcessing: boolean = false;
  @State errorMessage: string = '';
  @State showError: boolean = false;
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


  aboutToAppear(): void {
    const params = router.getParams() as RouterParams;
    if (params) {
      this.jobId = params.jobId || '';
      this.companyName = params.companyName || '';
      this.jobPosition = params.position || '';
    }
  }

  // 是否可以解析
  canParse(): boolean {
    return this.inputText.trim().length > 0;
  }

  build() {
    Navigation() {
      Column() {
        Scroll() {
          Column() {
            // 顶部AI图标和说明
            Column() {
              // AI 图标
              Column() {
                Text('🤖')
                  .fontSize(36)
              }
              .width(72)
              .height(72)
              .backgroundColor('#EEF6FF')
              .borderRadius(36)
              .justifyContent(FlexAlign.Center)

              Text('智能解析面试通知')
                .fontSize(20)
                .fontWeight(FontWeight.Bold)
                .fontColor(AppColors.TEXT_PRIMARY)
                .margin({ top: 16 })

              Text('粘贴面试通知，AI 自动提取关键信息')
                .fontSize(14)
                .fontColor(AppColors.TEXT_SECONDARY)
                .margin({ top: 8 })
            }
            .width('100%')
            .padding({ top: 24, bottom: 24 })
            .alignItems(HorizontalAlign.Center)

            // 职位信息卡片
            if (this.companyName || this.jobPosition) {
              Row() {
                Column() {
                  Text('🏢')
                    .fontSize(22)
                }
                .width(44)
                .height(44)
                .backgroundColor('#E8F5E9')
                .borderRadius(12)
                .justifyContent(FlexAlign.Center)

                Column() {
                  Text(this.companyName)
                    .fontSize(16)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(AppColors.TEXT_PRIMARY)
                  Text(this.jobPosition)
                    .fontSize(13)
                    .fontColor(AppColors.TEXT_SECONDARY)
                    .margin({ top: 4 })
                }
                .alignItems(HorizontalAlign.Start)
                .margin({ left: 12 })
                .layoutWeight(1)

                Text('✓')
                  .fontSize(16)
                  .fontColor('#4CAF50')
                  .fontWeight(FontWeight.Bold)
              }
              .width('100%')
              .padding(16)
              .backgroundColor(AppColors.BACKGROUND_CARD)
              .borderRadius(16)
              .margin({ left: 16, right: 16, bottom: 16 })
              .shadow({
                radius: 8,
                color: 'rgba(0, 0, 0, 0.06)',
                offsetX: 0,
                offsetY: 2
              })
            }

            // 输入区域
            Column() {
              // 输入框标题
              Row() {
                Text('📋')
                  .fontSize(16)
                Text('粘贴面试通知')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(AppColors.TEXT_PRIMARY)
                  .margin({ left: 8 })
              }
              .width('100%')
              .margin({ bottom: 12 })

              // 输入框
              TextArea({
                placeholder: '在此粘贴面试通知内容...\n\n例如：\n"您好，恭喜您通过初筛！\n邀请您于12月15日下午2点参加技术面试\n地点：北京市海淀区中关村软件园A座3层\n请携带简历和身份证..."',
                text: this.inputText
              })
                .width('100%')
                .height(200)
                .fontSize(15)
                .fontColor(AppColors.TEXT_PRIMARY)
                .placeholderColor('#AAAAAA')
                .backgroundColor(AppColors.BACKGROUND_CARD)
                .borderRadius(16)
                .padding(16)
                .border({
                  width: 2,
                  color: this.inputText.length > 0 ? '#007AFF' : '#E5E5E5',
                  style: BorderStyle.Solid
                })
                .onChange((value: string) => {
                  this.inputText = value;
                })
            }
            .width('100%')
            .padding({ left: 16, right: 16 })
            .alignItems(HorizontalAlign.Start)

            // 支持解析的信息标签
            Column() {
              Row() {
                Text('✨')
                  .fontSize(14)
                Text('支持智能识别')
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#5D4E37')
                  .margin({ left: 6 })
              }
              .margin({ bottom: 12 })

              Flex({ wrap: FlexWrap.Wrap }) {
                this.TagItem('📅', '日期')
                this.TagItem('🕐', '时间')
                this.TagItem('📍', '地点')
                this.TagItem('💻', '会议链接')
                this.TagItem('📝', '面试类型')
              }
            }
            .width('100%')
            .padding(16)
            .margin({ left: 16, right: 16, top: 16 })
            .backgroundColor('#FFF8E7')
            .borderRadius(16)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding({ bottom: 120 })
        }
        .layoutWeight(1)

        // 底部按钮区域
        Column() {
          Button() {
            Row({ space: 8 }) {
              if (this.isProcessing) {
                LoadingProgress()
                  .width(20)
                  .height(20)
                  .color(Color.White)
              } else if (this.canParse()) {
                Text('✨')
                  .fontSize(18)
              }
              Text(this.isProcessing ? '正在解析...' : '智能解析并填充')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.canParse() || this.isProcessing ? Color.White : '#999999')
            }
          }
          .width('100%')
          .height(52)
          .backgroundColor(this.canParse() && !this.isProcessing ? '#007AFF' : '#E5E5E5')
          .borderRadius(26)
          .enabled(this.canParse() && !this.isProcessing)
          .shadow({
            radius: this.canParse() ? 12 : 0,
            color: this.canParse() ? 'rgba(0, 122, 255, 0.3)' : 'transparent',
            offsetX: 0,
            offsetY: 4
          })
          .onClick(() => {
            this.parseAndFill();
          })

          // 底部提示
          Text('AI 将自动识别并填充面试信息')
            .fontSize(12)
            .fontColor(AppColors.TEXT_TERTIARY)
            .margin({ top: 12 })
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 40, top: 16 })
        .backgroundColor(AppColors.BACKGROUND_CARD)
        .shadow({
          radius: 16,
          color: 'rgba(0, 0, 0, 0.08)',
          offsetX: 0,
          offsetY: -4
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F5F7FA')
    }
    .title('AI 智能解析')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
    .bindSheet($$this.showError, this.ErrorSheet(), {
      height: 240,
      showClose: true
    })
  }

  @Builder
  TagItem(icon: string, text: string) {
    Row({ space: 4 }) {
      Text(icon)
        .fontSize(12)
      Text(text)
        .fontSize(13)
        .fontColor('#6B5B4F')
    }
    .padding({ left: 12, right: 12, top: 8, bottom: 8 })
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(20)
    .margin({ right: 8, bottom: 8 })
    .shadow({
      radius: 4,
      color: 'rgba(0, 0, 0, 0.04)',
      offsetX: 0,
      offsetY: 1
    })
  }

  @Builder
  ErrorSheet() {
    Column() {
      Column() {
        Text('😔')
          .fontSize(48)
      }
      .width(80)
      .height(80)
      .backgroundColor('#FFEBEE')
      .borderRadius(40)
      .justifyContent(FlexAlign.Center)
      .margin({ top: 24 })

      Text('解析失败')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ top: 16 })

      Text(this.errorMessage)
        .fontSize(14)
        .fontColor(AppColors.TEXT_SECONDARY)
        .margin({ top: 8 })
        .textAlign(TextAlign.Center)
        .padding({ left: 24, right: 24 })

      Button('我知道了')
        .width('80%')
        .height(48)
        .backgroundColor('#007AFF')
        .borderRadius(24)
        .margin({ top: 24 })
        .onClick(() => {
          this.showError = false;
        })
    }
    .width('100%')
  }

  async parseAndFill(): Promise<void> {
    if (this.isProcessing || !this.canParse()) return;

    this.isProcessing = true;
    this.errorMessage = '';

    try {
      const text = this.inputText.trim();
      const parsedResult: ParsedInterviewInfo = await aiService.parseInterviewInfo(text);

      // 将解析结果传递回AddInterviewPage
      const resultParams: ParseResultParams = {
        date: parsedResult.date,
        startTime: parsedResult.startTime,
        endTime: parsedResult.endTime,
        interviewType: parsedResult.interviewType,
        interviewForm: parsedResult.interviewForm,
        location: parsedResult.location,
        onlineUrl: parsedResult.onlineUrl,
        notes: parsedResult.notes
      };

      // 返回上一页并传递解析结果
      router.back({
        url: 'pages/dashboard/AddInterviewPage',
        params: {
          jobId: this.jobId,
          companyName: this.companyName,
          position: this.jobPosition,
          parsedData: resultParams
        }
      });
    } catch (error) {
      console.error('Parse interview error:', JSON.stringify(error));
      this.errorMessage = error instanceof Error ? error.message : '解析失败，请稍后重试';
      this.showError = true;
    } finally {
      this.isProcessing = false;
    }
  }
}
