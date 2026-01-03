import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { webview } from '@kit.ArkWeb';
import { fileIo } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';

interface RouterParams {
  fileURL: string;
  fileName: string;
  fileType: string;
}

interface WantInfo {
  action: string;
  uri: string;
  type: string;
}

@Entry
@Component
struct ResumePreviewPage {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @State fileName: string = '';
  @State fileURL: string = '';
  @State fileType: string = '';
  @State isLoading: boolean = true;
  @State loadError: boolean = false;
  @State errorMessage: string = '';
  @State fileContent: string = '';
  @State isPdf: boolean = false;
  
  private webController: webview.WebviewController = new webview.WebviewController();
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


  aboutToAppear(): void {
    const params = router.getParams() as RouterParams;
    if (params) {
      this.fileName = params.fileName ?? '简历预览';
      this.fileURL = params.fileURL ?? '';
      this.fileType = params.fileType?.toLowerCase() ?? '';
      this.isPdf = this.fileType === 'pdf';
      
      if (this.fileType === 'txt') {
        this.loadTextFile();
      }
    }
  }

  async loadTextFile(): Promise<void> {
    try {
      if (!this.fileURL) {
        this.loadError = true;
        this.errorMessage = '文件路径为空';
        this.isLoading = false;
        return;
      }
      
      const file = fileIo.openSync(this.fileURL, fileIo.OpenMode.READ_ONLY);
      const stat = fileIo.statSync(file.fd);
      const buf = new ArrayBuffer(stat.size);
      fileIo.readSync(file.fd, buf);
      fileIo.closeSync(file);
      
      const decoder = new util.TextDecoder('utf-8');
      this.fileContent = decoder.decodeToString(new Uint8Array(buf));
      this.isLoading = false;
    } catch (error) {
      console.error('Load text file error:', JSON.stringify(error));
      this.loadError = true;
      this.errorMessage = '无法读取文件内容';
      this.isLoading = false;
    }
  }

  build() {
    Navigation() {
      Stack() {
        if (this.loadError) {
          this.ErrorView()
        } else if (this.fileType === 'txt') {
          this.TextPreview()
        } else {
          this.WebPreview()
        }
        
        if (this.isLoading) {
          this.LoadingView()
        }
      }
      .width('100%')
      .height('100%')
    }
    .title(this.fileName)
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
    .menus(this.NavigationMenus())
  }

  @Builder
  NavigationMenus() {
    Row() {
      Text('打开')
        .fontSize(16)
        .fontColor('#007AFF')
        .onClick(() => {
          this.openInExternalApp();
        })
    }
  }

  @Builder
  LoadingView() {
    Column() {
      LoadingProgress()
        .width(50)
        .height(50)
        .color('#0088FF')
      
      Text('加载中...')
        .fontSize(14)
        .fontColor(AppColors.TEXT_SECONDARY)
        .margin({ top: 12 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('rgba(255, 255, 255, 0.9)')
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  ErrorView() {
    Column() {
      Text('😕')
        .fontSize(60)
      
      Text('无法预览')
        .fontSize(18)
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ top: 16 })
      
      Text(this.errorMessage || '该文件格式暂不支持应用内预览')
        .fontSize(14)
        .fontColor(AppColors.TEXT_TERTIARY)
        .margin({ top: 8 })
        .textAlign(TextAlign.Center)
        .padding({ left: 32, right: 32 })
      
      Button('使用外部应用打开')
        .fontSize(16)
        .fontColor('#FFFFFF')
        .backgroundColor('#0088FF')
        .borderRadius(22)
        .height(44)
        .padding({ left: 24, right: 24 })
        .margin({ top: 24 })
        .onClick(() => {
          this.openInExternalApp();
        })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(AppColors.BACKGROUND_SECONDARY)
  }

  @Builder
  TextPreview() {
    Scroll() {
      Text(this.fileContent)
        .fontSize(14)
        .fontColor(AppColors.TEXT_PRIMARY)
        .lineHeight(22)
        .padding(16)
        .width('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .scrollBar(BarState.Auto)
  }

  @Builder
  WebPreview() {
    Web({ src: this.fileURL, controller: this.webController })
      .width('100%')
      .height('100%')
      .onPageBegin(() => {
        this.isLoading = true;
      })
      .onPageEnd(() => {
        this.isLoading = false;
      })
      .onErrorReceive((event) => {
        console.error('Web error:', JSON.stringify(event?.error));
        this.loadError = true;
        this.errorMessage = '文件加载失败';
        this.isLoading = false;
      })
      .fileAccess(true)
      .domStorageAccess(true)
      .javaScriptAccess(true)
  }

  async openInExternalApp(): Promise<void> {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      const wantInfo: WantInfo = {
        action: 'ohos.want.action.viewData',
        uri: this.fileURL,
        type: this.getMimeType(this.fileType)
      };
      await context.startAbility(wantInfo as ESObject);
    } catch (error) {
      console.error('Open external app error:', JSON.stringify(error));
      AlertDialog.show({
        title: '无法打开',
        message: '请确保已安装支持该文件格式的应用',
        confirm: {
          value: '确定',
          action: () => {}
        }
      });
    }
  }

  getMimeType(fileType: string): string {
    switch (fileType.toLowerCase()) {
      case 'pdf':
        return 'application/pdf';
      case 'doc':
        return 'application/msword';
      case 'docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case 'txt':
        return 'text/plain';
      default:
        return 'application/octet-stream';
    }
  }
}
