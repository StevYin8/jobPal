import { router } from '@kit.ArkUI';

import { AppColors } from '../../constants/Colors';
@Entry
@Component
struct LanguageSettingsPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @State selectedLanguage: string = 'zh';
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


  build() {
    Navigation() {
      Column() {
        // 语言选项
        Column() {
          this.LanguageOption('简体中文', 'zh')
          Divider().color(AppColors.SEPARATOR)
          this.LanguageOption('English', 'en')
        }
        .width('100%')
        .backgroundColor(AppColors.BACKGROUND_CARD)
        .borderRadius(12)
        .margin({ top: 16 })

        // 说明
        Text('更改语言后需要重启应用才能生效')
          .fontSize(13)
          .fontColor(AppColors.TEXT_TERTIARY)
          .margin({ top: 16 })
      }
      .width('100%')
      .height('100%')
      .padding({ left: 16, right: 16 })
      .backgroundColor(AppColors.BACKGROUND_SECONDARY)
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
        .fontColor(AppColors.TEXT_PRIMARY)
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
