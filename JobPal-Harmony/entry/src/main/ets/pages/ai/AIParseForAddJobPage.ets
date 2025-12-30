import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { aiService, ParsedJobInfo } from '../../services/AIService';
import { image } from '@kit.ImageKit';
import { picker } from '@kit.CoreFileKit';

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
  IMAGE = 'image'
}

@Entry
@Component
struct AIParseForAddJobPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @State inputMode: InputMode = InputMode.TEXT;
  @State jdText: string = '';
  @State isProcessing: boolean = false;
  @State errorMessage: string = '';
  @State showError: boolean = false;
  @State selectedImages: string[] = []; // 存储图片URI
  @State isExtractingText: boolean = false;
  private maxImageCount: number = 5;

  // 检测是否为URL
  isInputURL(): boolean {
    const trimmed = this.jdText.trim();
    return trimmed.startsWith('http://') || trimmed.startsWith('https://');
  }

  // 是否可以解析
  canParse(): boolean {
    if (this.inputMode === InputMode.TEXT) {
      return this.jdText.trim().length > 0;
    } else {
      return this.selectedImages.length > 0;
    }
  }

  // 获取状态文字
  getStatusText(): string {
    if (this.isExtractingText) {
      return '识别图片中...';
    } else if (this.isProcessing) {
      return '解析中...';
    } else {
      return '智能解析并填充';
    }
  }
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


  build() {
    Navigation() {
      Column() {
        // 模式选择器 - iOS风格
        Row({ space: 0 }) {
          this.ModeButton('文字', InputMode.TEXT, 'text.alignleft')
          this.ModeButton('图片', InputMode.IMAGE, 'photo')
        }
        .width('100%')
        .padding(4)
        .backgroundColor('#D1D1D6')
        .borderRadius(12)
        .margin({ top: 16, left: 16, right: 16 })

        // 内容区域
        Scroll() {
          Column() {
            if (this.inputMode === InputMode.TEXT) {
              this.TextInputView()
            } else {
              this.ImageInputView()
            }
          }
          .width('100%')
          .padding({ top: 16 })
        }
        .layoutWeight(1)
        .scrollBar(BarState.Auto)

        // 底部按钮区域 - iOS风格
        Column({ space: 12 }) {
          Button() {
            Row({ space: 8 }) {
              if (this.isProcessing || this.isExtractingText) {
                LoadingProgress()
                  .width(20)
                  .height(20)
                  .color(Color.White)
              } else if (this.canParse()) {
                Image($r('sys.symbol.wand_and_stars'))
                  .width(20)
                  .height(20)
                  .fillColor(Color.White)
              }
              Text(this.getStatusText())
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.canParse() || this.isProcessing || this.isExtractingText ? Color.White : '#999999')
            }
          }
          .width('100%')
          .height(50)
          .backgroundColor(this.canParse() && !this.isProcessing && !this.isExtractingText ? '#007AFF' : '#E5E5E5')
          .borderRadius(12)
          .enabled(this.canParse() && !this.isProcessing && !this.isExtractingText)
          .onClick(() => {
            this.parseAndFill();
          })
        }
        .width('100%')
        .padding(16)
        .backgroundColor('#F8F8F8')
        .border({
          width: { top: 0.5 },
          color: '#D1D1D6'
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.BACKGROUND_TERTIARY)
    }
    .title('AI 智能解析')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
    .bindSheet($$this.showError, this.ErrorSheet(), {
      height: 240,
      showClose: true,
      backgroundColor: Color.White
    })
  }

  // 文字输入视图
  @Builder
  TextInputView() {
    Column({ space: 12 }) {
      // 提示文字
      Text('粘贴职位描述或链接，AI 将自动提取信息')
        .fontSize(14)
        .fontColor(AppColors.TEXT_SECONDARY)
        .width('100%')
        .textAlign(TextAlign.Start)
        .padding({ left: 16, right: 16 })

      // 文本输入框 - iOS风格
      Column() {
        TextArea({
          placeholder: '粘贴职位链接或 JD 文本...',
          text: this.jdText
        })
          .width('100%')
          .height(300)
          .fontSize(16)
          .backgroundColor('#EFEFF4')
          .borderRadius(12)
          .padding(16)
          .placeholderColor('#8E8E93')
          .onChange((value: string) => {
            this.jdText = value;
          })
      }
      .padding({ left: 16, right: 16 })

      // 链接检测提示
      if (this.isInputURL()) {
        Row({ space: 8 }) {
          Image($r('sys.symbol.link'))
            .width(16)
            .height(16)
            .fillColor('#007AFF')
          Text('检测到链接，将从网页获取信息')
            .fontSize(13)
            .fontColor('#007AFF')
        }
        .padding({ left: 16, right: 16 })
        .width('100%')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  // 图片输入视图
  @Builder
  ImageInputView() {
    Column({ space: 12 }) {
      // 提示文字
      Row() {
        Text('上传职位截图，AI 自动识别并提取信息')
          .fontSize(14)
          .fontColor(AppColors.TEXT_SECONDARY)
        Blank()
        Text(`${this.selectedImages.length}/${this.maxImageCount}`)
          .fontSize(13)
          .fontColor(AppColors.TEXT_SECONDARY)
      }
      .width('100%')
      .padding({ left: 16, right: 16 })

      // 图片选择区域
      Scroll() {
        Row({ space: 12 }) {
          // 已选图片
          ForEach(this.selectedImages, (imageUri: string, index: number) => {
            this.ImageItem(imageUri, index)
          }, (imageUri: string, index: number) => `${imageUri}_${index}`)

          // 添加图片按钮
          if (this.selectedImages.length < this.maxImageCount) {
            this.AddImageButton()
          }
        }
        .padding({ left: 16, right: 16 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')

      // 提示文字
      if (this.selectedImages.length === 0) {
        Text(`支持从招聘软件截图，最多可上传 ${this.maxImageCount} 张`)
          .fontSize(13)
          .fontColor(AppColors.TEXT_SECONDARY)
          .padding({ left: 16, right: 16 })
          .width('100%')
      } else {
        Text('点击图片右上角 × 可删除')
          .fontSize(13)
          .fontColor(AppColors.TEXT_SECONDARY)
          .padding({ left: 16, right: 16 })
          .width('100%')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  // 图片项
  @Builder
  ImageItem(imageUri: string, index: number) {
    Stack({ alignContent: Alignment.TopEnd }) {
      // 图片和序号
      Stack({ alignContent: Alignment.TopStart }) {
        Image(imageUri)
          .width(140)
          .height(180)
          .objectFit(ImageFit.Cover)
          .borderRadius(12)
          .backgroundColor('#EFEFF4')
          .border({
            width: 1,
            color: '#D1D1D6'
          })

        // 序号标签
        Text(`${index + 1}`)
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor(Color.White)
          .width(24)
          .height(24)
          .textAlign(TextAlign.Center)
          .backgroundColor('#007AFF')
          .borderRadius(12)
          .margin({ top: 8, left: 8 })
      }

      // 删除按钮
      Image($r('sys.symbol.xmark_circle_fill'))
        .width(24)
        .height(24)
        .fillColor('#FFFFFF')
        .shadow({
          radius: 4,
          color: '#00000030'
        })
        .margin({ top: 8, right: 8 })
        .onClick(() => {
          this.selectedImages.splice(index, 1);
        })
    }
    .width(140)
    .height(180)
  }

  // 添加图片按钮
  @Builder
  AddImageButton() {
    Column({ space: 8 }) {
      Image($r('sys.symbol.plus'))
        .width(32)
        .height(32)
        .fillColor('#8E8E93')
      Text('添加')
        .fontSize(14)
        .fontColor(AppColors.TEXT_SECONDARY)
    }
    .width(140)
    .height(180)
    .backgroundColor('#EFEFF4')
    .borderRadius(12)
    .border({
      width: 1,
      color: '#C7C7CC',
      style: BorderStyle.Dashed
    })
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.selectImages();
    })
  }

  // 模式按钮
  @Builder
  ModeButton(title: string, mode: InputMode, iconName: string) {
    Row({ space: 6 }) {
      Image($r(`sys.symbol.${iconName}`))
        .width(16)
        .height(16)
        .fillColor(this.inputMode === mode ? Color.White : '#000000')
      Text(title)
        .fontSize(14)
        .fontWeight(this.inputMode === mode ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.inputMode === mode ? Color.White : '#000000')
    }
    .layoutWeight(1)
    .height(36)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.inputMode === mode ? '#007AFF' : Color.Transparent)
    .borderRadius(10)
    .onClick(() => {
      animateTo({ duration: 200, curve: Curve.EaseInOut }, () => {
        this.inputMode = mode;
      });
    })
  }

  // 错误提示弹窗
  @Builder
  ErrorSheet() {
    Column({ space: 16 }) {
      Text('❌')
        .fontSize(48)
        .margin({ top: 24 })

      Text('解析失败')
        .fontSize(20)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.TEXT_PRIMARY)

      Text(this.errorMessage)
        .fontSize(15)
        .fontColor(AppColors.TEXT_SECONDARY)
        .textAlign(TextAlign.Center)
        .padding({ left: 24, right: 24 })
        .maxLines(3)

      Button('知道了')
        .width('85%')
        .height(50)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .backgroundColor('#007AFF')
        .borderRadius(12)
        .margin({ top: 8, bottom: 24 })
        .onClick(() => {
          this.showError = false;
        })
    }
    .width('100%')
    .backgroundColor(Color.White)
  }

  // 选择图片
  async selectImages(): Promise<void> {
    try {
      const photoSelectOptions = new picker.PhotoSelectOptions();
      photoSelectOptions.MIMEType = picker.PhotoViewMIMETypes.IMAGE_TYPE;
      photoSelectOptions.maxSelectNumber = this.maxImageCount - this.selectedImages.length;

      const photoPicker = new picker.PhotoViewPicker();
      const result = await photoPicker.select(photoSelectOptions);

      if (result && result.photoUris && result.photoUris.length > 0) {
        this.selectedImages = [...this.selectedImages, ...result.photoUris];
      }
    } catch (error) {
      console.error('Select images error:', JSON.stringify(error));
    }
  }

  // 解析并填充
  async parseAndFill(): Promise<void> {
    if (this.isProcessing || !this.canParse()) return;

    this.isProcessing = true;
    this.errorMessage = '';

    try {
      let parsedResult: ParsedJobInfo;

      if (this.inputMode === InputMode.TEXT) {
        // 文本模式
        const text = this.jdText.trim();
        if (this.isInputURL()) {
          parsedResult = await aiService.parseJobFromURL(text);
        } else {
          parsedResult = await aiService.parseJobDescription(text);
        }
      } else {
        // 图片模式 - 先提取文字再解析
        const extractedText = await this.extractTextFromImages();
        if (!extractedText || extractedText.trim().length === 0) {
          this.errorMessage = '未能从图片中识别到文字，请确保图片清晰';
          this.showError = true;
          return;
        }
        parsedResult = await aiService.parseJobDescription(extractedText);
      }

      // 将解析结果传递回AddJobPage
      const resultParams: ParseResultParams = {
        companyName: parsedResult.companyName || '',
        position: parsedResult.position || '',
        salary: parsedResult.salary || '',
        location: parsedResult.location || '',
        description: parsedResult.description || '',
        jobUrl: (this.inputMode === InputMode.TEXT && this.isInputURL()) ? this.jdText.trim() : (parsedResult.sourceUrl || '')
      };

      // 返回上一页并传递解析结果
      router.back();
      setTimeout(() => {
        router.pushUrl({
          url: 'pages/dashboard/AddJobPage',
          params: {
            parsedData: resultParams
          }
        });
      }, 100);
    } catch (error) {
      console.error('Parse error:', JSON.stringify(error));
      this.errorMessage = error instanceof Error ? error.message : '解析失败，请稍后重试';
      this.showError = true;
    } finally {
      this.isProcessing = false;
    }
  }

  // 从图片提取文字（简化版，实际需要OCR服务）
  async extractTextFromImages(): Promise<string> {
    this.isExtractingText = true;
    try {
      // TODO: 实现OCR文字识别
      // 这里需要调用鸿蒙的OCR服务或后端OCR接口
      // 暂时返回提示信息
      await new Promise<void>((resolve) => setTimeout(resolve, 1000));
      return ''; // 返回识别的文字
    } catch (error) {
      console.error('Extract text error:', JSON.stringify(error));
      return '';
    } finally {
      this.isExtractingText = false;
    }
  }
}
