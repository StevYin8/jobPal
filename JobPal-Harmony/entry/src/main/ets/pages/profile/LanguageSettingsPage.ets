import { router } from '@kit.ArkUI';

@Entry
@Component
struct LanguageSettingsPageEntry {
  @State selectedLanguage: string = 'zh';

  build() {
    Navigation() {
      Column() {
        // 语言选项
        Column() {
          this.LanguageOption('简体中文', 'zh')
          Divider().color('#F0F0F0')
          this.LanguageOption('English', 'en')
        }
        .width('100%')
        .backgroundColor('#FFFFFF')
        .borderRadius(12)
        .margin({ top: 16 })

        // 说明
        Text('更改语言后需要重启应用才能生效')
          .fontSize(13)
          .fontColor('#999999')
          .margin({ top: 16 })
      }
      .width('100%')
      .height('100%')
      .padding({ left: 16, right: 16 })
      .backgroundColor('#F7F7F7')
    }
    .title('语言设置')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  LanguageOption(title: string, code: string) {
    Row() {
      Text(title)
        .fontSize(16)
        .fontColor('#000000')
        .layoutWeight(1)

      if (this.selectedLanguage === code) {
        Text('✓')
          .fontSize(18)
          .fontColor('#007AFF')
      }
    }
    .width('100%')
    .height(56)
    .padding({ left: 16, right: 16 })
    .onClick(() => {
      this.selectedLanguage = code;
    })
  }
}
