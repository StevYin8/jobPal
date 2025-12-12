import { router } from '@kit.ArkUI';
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
  @State jobId: string = '';
  @State companyName: string = '';
  @State jobPosition: string = '';
  @State inputText: string = '';
  @State isProcessing: boolean = false;
  @State errorMessage: string = '';
  @State showError: boolean = false;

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
        // 职位信息提示
        if (this.companyName || this.jobPosition) {
          Row() {
            Column() {
              Text('📋')
                .fontSize(20)
            }
            .width(40)
            .height(40)
            .backgroundColor('#F0F8FF')
            .borderRadius(20)
            .justifyContent(FlexAlign.Center)

            Column() {
              Text(this.companyName)
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor('#000000')
              Text(this.jobPosition)
                .fontSize(13)
                .fontColor('#666666')
                .margin({ top: 2 })
            }
            .alignItems(HorizontalAlign.Start)
            .margin({ left: 12 })
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .margin({ top: 16, left: 16, right: 16 })
        }

        // 提示文字
        Text('粘贴面试通知信息，AI 将自动提取时间、地点等信息')
          .fontSize(14)
          .fontColor('#666666')
          .margin({ top: 16, left: 20, right: 20 })
          .width('100%')
          .textAlign(TextAlign.Start)

        // 输入区域
        Scroll() {
          Column() {
            TextArea({
              placeholder: '粘贴面试通知内容，例如：\n"您好，恭喜通过初筛，邀请您于12月15日下午2点参加技术面试，地点：北京市海淀区中关村软件园..."',
              text: this.inputText
            })
              .width('100%')
              .height(280)
              .fontSize(15)
              .backgroundColor('#F9F9F9')
              .borderRadius(12)
              .padding(16)
              .onChange((value: string) => {
                this.inputText = value;
              })

            // 示例提示
            Column() {
              Text('支持解析的信息：')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor('#666666')
                .margin({ bottom: 8 })

              Row({ space: 8 }) {
                this.TagItem('📅 日期')
                this.TagItem('🕐 时间')
                this.TagItem('📍 地点')
              }
              Row({ space: 8 }) {
                this.TagItem('💻 会议链接')
                this.TagItem('📝 面试类型')
              }
              .margin({ top: 6 })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .margin({ top: 12 })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 16 })
        }
        .layoutWeight(1)

        // 底部按钮
        Column() {
          Button() {
            Row({ space: 8 }) {
              if (this.isProcessing) {
                LoadingProgress()
                  .width(20)
                  .height(20)
                  .color(Color.White)
              } else {
                Text('✨')
                  .fontSize(18)
              }
              Text(this.isProcessing ? '解析中...' : '智能解析并填充')
                .fontSize(16)
                .fontColor(Color.White)
            }
          }
          .width('100%')
          .height(50)
          .backgroundColor(this.canParse() && !this.isProcessing ? '#007AFF' : '#CCCCCC')
          .borderRadius(25)
          .enabled(this.canParse() && !this.isProcessing)
          .onClick(() => {
            this.parseAndFill();
          })
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 40, top: 16 })
        .backgroundColor('#FFFFFF')
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F7F7F7')
    }
    .title('AI 智能解析')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
    .bindSheet($$this.showError, this.ErrorSheet(), {
      height: 200,
      showClose: true
    })
  }

  @Builder
  TagItem(text: string) {
    Text(text)
      .fontSize(12)
      .fontColor('#007AFF')
      .padding({ left: 10, right: 10, top: 6, bottom: 6 })
      .backgroundColor('#007AFF15')
      .borderRadius(12)
  }

  @Builder
  ErrorSheet() {
    Column() {
      Text('❌')
        .fontSize(40)
        .margin({ top: 20 })

      Text('解析失败')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .margin({ top: 12 })

      Text(this.errorMessage)
        .fontSize(14)
        .fontColor('#666666')
        .margin({ top: 8 })
        .textAlign(TextAlign.Center)
        .padding({ left: 20, right: 20 })

      Button('知道了')
        .width('80%')
        .height(44)
        .margin({ top: 20 })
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
