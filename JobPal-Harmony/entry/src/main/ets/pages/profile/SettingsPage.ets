import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { themeManager, ThemeMode } from '../../services/ThemeManager';

@Entry
@Component
struct SettingsPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @State currentTheme: ThemeMode = ThemeMode.SYSTEM;
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


  aboutToAppear(): void {
    this.currentTheme = themeManager.themeMode;
  }

  build() {
    Navigation() {
      Scroll() {
        Column() {
          // 外观设置
          this.SectionHeader('外观')

          Column() {
            this.ThemeOptionText('跟随系统', ThemeMode.SYSTEM, '⚙️')
            Divider().color(AppColors.SEPARATOR).margin({ left: 50 })
            this.ThemeOptionText('浅色模式', ThemeMode.LIGHT, '☀️')
            Divider().color(AppColors.SEPARATOR).margin({ left: 50 })
            this.ThemeOptionText('深色模式', ThemeMode.DARK, '🌙')
          }
          .width('100%')
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ bottom: 24 })

          // 语言设置
          this.SectionHeader('语言')

          Column() {
            Row() {
              Text('🌐')
                .fontSize(18)
                .margin({ right: 12 })

              Text('应用语言')
                .fontSize(16)
                .fontColor(AppColors.TEXT_PRIMARY)
                .layoutWeight(1)

              Text('简体中文')
                .fontSize(14)
                .fontColor(AppColors.TEXT_TERTIARY)
                .margin({ right: 8 })

              Text('>')
                .fontSize(16)
                .fontColor(AppColors.TEXT_TERTIARY)
            }
            .width('100%')
            .height(52)
            .padding({ left: 16, right: 16 })
          }
          .width('100%')
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ bottom: 24 })

          // 通知设置
          this.SectionHeader('通知')

          Column() {
            this.ToggleOption('面试提醒', '面试前一天和两小时前提醒', true)
            Divider().color(AppColors.SEPARATOR).margin({ left: 50 })
            this.ToggleOption('投递提醒', '提醒你跟进投递状态', false)
          }
          .width('100%')
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ bottom: 24 })

          // 数据设置
          this.SectionHeader('数据')

          Column() {
            this.MenuItemText('清除缓存', '🗑️', () => {
              this.clearCache();
            })
            Divider().color(AppColors.SEPARATOR).margin({ left: 50 })
            this.MenuItemText('重置应用', '🔄', () => {
              this.resetApp();
            }, true)
          }
          .width('100%')
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 40 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.BACKGROUND_SECONDARY)
    }
    .title('设置')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  SectionHeader(title: string) {
    Text(title)
      .fontSize(13)
      .fontColor(AppColors.TEXT_TERTIARY)
      .margin({ bottom: 8, left: 4 })
  }

  @Builder
  ThemeOptionText(title: string, mode: ThemeMode, iconText: string) {
    Row() {
      Text(iconText)
        .fontSize(18)
        .margin({ right: 12 })

      Text(title)
        .fontSize(16)
        .fontColor(AppColors.TEXT_PRIMARY)
        .layoutWeight(1)

      if (this.currentTheme === mode) {
        Text('✓')
          .fontSize(18)
          .fontColor('#0088FF')
      }
    }
    .width('100%')
    .height(52)
    .padding({ left: 16, right: 16 })
    .onClick(() => {
      this.setTheme(mode);
    })
  }

  @Builder
  ToggleOption(title: string, subtitle: string, initialValue: boolean) {
    Row() {
      Column() {
        Text(title)
          .fontSize(16)
          .fontColor(AppColors.TEXT_PRIMARY)

        Text(subtitle)
          .fontSize(12)
          .fontColor(AppColors.TEXT_TERTIARY)
          .margin({ top: 2 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Toggle({ type: ToggleType.Switch, isOn: initialValue })
        .selectedColor('#0088FF')
        .onChange((isOn: boolean) => {
          // 保存设置
        })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
  }

  @Builder
  MenuItemText(title: string, iconText: string, onClick: () => void, isDanger: boolean = false) {
    Row() {
      Text(iconText)
        .fontSize(18)
        .margin({ right: 12 })

      Text(title)
        .fontSize(16)
        .fontColor(isDanger ? '#FF3B30' : '#000000')
        .layoutWeight(1)

      Text('>')
        .fontSize(16)
        .fontColor(AppColors.TEXT_TERTIARY)
    }
    .width('100%')
    .height(52)
    .padding({ left: 16, right: 16 })
    .onClick(onClick)
  }

  async setTheme(mode: ThemeMode): Promise<void> {
    this.currentTheme = mode;
    await themeManager.setThemeMode(mode);
  }

  clearCache(): void {
    // TODO: 实现清除缓存
    console.info('Clear cache');
  }

  resetApp(): void {
    // TODO: 实现重置应用
    console.info('Reset app');
  }
}
