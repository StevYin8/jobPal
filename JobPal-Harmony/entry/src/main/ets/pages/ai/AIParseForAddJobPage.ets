import { router } from '@kit.ArkUI';
import { aiService, ParsedJobInfo } from '../../services/AIService';

// 解析结果参数接口
interface ParseResultParams {
  companyName?: string;
  position?: string;
  salary?: string;
  location?: string;
  description?: string;
  jobUrl?: string;
}

// 输入模式枚举
enum InputMode {
  TEXT = 'text',
  URL = 'url'
}

@Entry
@Component
struct AIParseForAddJobPageEntry {
  @State inputMode: InputMode = InputMode.TEXT;
  @State jdText: string = '';
  @State isProcessing: boolean = false;
  @State errorMessage: string = '';
  @State showError: boolean = false;

  // 检测是否为URL
  isInputURL(): boolean {
    const trimmed = this.jdText.trim();
    return trimmed.startsWith('http://') || trimmed.startsWith('https://');
  }

  // 是否可以解析
  canParse(): boolean {
    return this.jdText.trim().length > 0;
  }

  build() {
    Navigation() {
      Column() {
        // 模式选择器
        Row() {
          this.ModeButton('文字', InputMode.TEXT, '📝')
          this.ModeButton('链接', InputMode.URL, '🔗')
        }
        .width('100%')
        .padding(4)
        .backgroundColor('#F5F5F5')
        .borderRadius(12)
        .margin({ top: 16, left: 16, right: 16 })

        // 提示文字
        Text(this.inputMode === InputMode.TEXT ?
          '粘贴职位描述，AI 将自动提取信息' :
          '粘贴职位链接，AI 将自动抓取并解析')
          .fontSize(14)
          .fontColor('#666666')
          .margin({ top: 16, left: 20, right: 20 })
          .width('100%')
          .textAlign(TextAlign.Start)

        // 输入区域
        Scroll() {
          Column() {
            TextArea({
              placeholder: this.inputMode === InputMode.TEXT ?
                '粘贴职位描述文本...' :
                '粘贴职位链接 (如: https://...)',
              text: this.jdText
            })
              .width('100%')
              .height(300)
              .fontSize(15)
              .backgroundColor('#F9F9F9')
              .borderRadius(12)
              .padding(16)
              .onChange((value: string) => {
                this.jdText = value;
              })

            // URL 检测提示
            if (this.isInputURL() && this.inputMode === InputMode.TEXT) {
              Row({ space: 6 }) {
                Text('🌐')
                  .fontSize(14)
                Text('检测到链接，将从网页获取信息')
                  .fontSize(13)
                  .fontColor('#007AFF')
              }
              .width('100%')
              .margin({ top: 8 })
            }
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
  ModeButton(title: string, mode: InputMode, iconText: string) {
    Row({ space: 6 }) {
      Text(iconText)
        .fontSize(14)
      Text(title)
        .fontSize(14)
        .fontWeight(this.inputMode === mode ? FontWeight.Medium : FontWeight.Normal)
    }
    .layoutWeight(1)
    .height(40)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.inputMode === mode ? '#007AFF' : Color.Transparent)
    .borderRadius(10)
    .onClick(() => {
      this.inputMode = mode;
    })
    .animation({ duration: 200 })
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
      const text = this.jdText.trim();
      let parsedResult: ParsedJobInfo;

      // 检测是否为URL，使用不同的解析方式
      if (this.isInputURL()) {
        // URL解析 - 调用后端URL抓取解析接口
        parsedResult = await aiService.parseJobFromURL(text);
      } else {
        // 文本解析
        parsedResult = await aiService.parseJobDescription(text);
      }

      // 将解析结果传递回AddJobPage
      const resultParams: ParseResultParams = {
        companyName: parsedResult.companyName || '',
        position: parsedResult.position || '',
        salary: parsedResult.salary || '',
        location: parsedResult.location || '',
        description: parsedResult.description || '',
        jobUrl: this.isInputURL() ? text : ''
      };

      // 返回上一页并传递解析结果
      router.back({
        url: 'pages/dashboard/AddJobPage',
        params: {
          parsedData: resultParams
        }
      });
    } catch (error) {
      console.error('Parse error:', JSON.stringify(error));
      this.errorMessage = error instanceof Error ? error.message : '解析失败，请稍后重试';
      this.showError = true;
    } finally {
      this.isProcessing = false;
    }
  }
}
