import { router } from '@kit.ArkUI';
import { themeManager, ThemeMode } from '../../services/ThemeManager';
import { AppColors } from '../../constants/Colors';

@Entry
@Component
struct AppearanceSettingsPageEntry {
  @State currentTheme: ThemeMode = ThemeMode.SYSTEM;
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  aboutToAppear(): void {
    this.currentTheme = themeManager.themeMode;
  }
  
  onThemeChange(): void {
    // 主题变化时强制刷新
    this.currentTheme = themeManager.themeMode;
  }

  build() {
    Navigation() {
      Scroll() {
        Column() {
          // 外观模式选择
          Column() {
            Text('外观模式')
              .fontSize(13)
              .fontColor(AppColors.TEXT_TERTIARY)
              .margin({ bottom: 8, left: 4 })
              .width('100%')

            Column() {
              this.ThemeOption('跟随系统', ThemeMode.SYSTEM, '⚙️', '自动跟随系统深浅色设置')
              Divider().color(AppColors.SEPARATOR).margin({ left: 56 })
              this.ThemeOption('浅色模式', ThemeMode.LIGHT, '☀️', '始终使用浅色外观')
              Divider().color(AppColors.SEPARATOR).margin({ left: 56 })
              this.ThemeOption('深色模式', ThemeMode.DARK, '🌙', '始终使用深色外观')
            }
            .width('100%')
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)

          // 说明文字
          Text('选择外观模式后，应用界面将相应调整。选择"跟随系统"时，应用将自动适应您设备的深浅色设置。')
            .fontSize(13)
            .fontColor(AppColors.TEXT_TERTIARY)
            .lineHeight(20)
            .margin({ top: 16, left: 4, right: 4 })

          // 预览区域
          Column() {
            Text('预览')
              .fontSize(13)
              .fontColor(AppColors.TEXT_TERTIARY)
              .margin({ bottom: 8, left: 4 })
              .width('100%')

            Row({ space: 12 }) {
              // 浅色预览
              Column() {
                Column() {
                  Row()
                    .width('100%')
                    .height(20)
                    .backgroundColor(AppColors.BACKGROUND_SECONDARY)
                    .borderRadius({ topLeft: 8, topRight: 8 })

                  Column() {
                    Row()
                      .width('80%')
                      .height(8)
                      .backgroundColor(AppColors.BACKGROUND_TERTIARY)
                      .borderRadius(4)
                      .margin({ top: 8 })

                    Row()
                      .width('60%')
                      .height(6)
                      .backgroundColor(AppColors.BACKGROUND_TERTIARY)
                      .borderRadius(3)
                      .margin({ top: 6 })
                  }
                  .width('100%')
                  .padding(8)
                  .alignItems(HorizontalAlign.Start)
                }
                .width('100%')
                .backgroundColor(AppColors.BACKGROUND_CARD)
                .borderRadius(8)
                .border({ width: 2, color: this.currentTheme === ThemeMode.LIGHT ? '#007AFF' : '#E5E5EA' })

                Text('浅色')
                  .fontSize(12)
                  .fontColor(this.currentTheme === ThemeMode.LIGHT ? '#007AFF' : AppColors.TEXT_TERTIARY)
                  .margin({ top: 8 })
              }
              .layoutWeight(1)
              .onClick(() => {
                this.setTheme(ThemeMode.LIGHT);
              })

              // 深色预览
              Column() {
                Column() {
                  Row()
                    .width('100%')
                    .height(20)
                    .backgroundColor('#1C1C1E')
                    .borderRadius({ topLeft: 8, topRight: 8 })

                  Column() {
                    Row()
                      .width('80%')
                      .height(8)
                      .backgroundColor('#38383A')
                      .borderRadius(4)
                      .margin({ top: 8 })

                    Row()
                      .width('60%')
                      .height(6)
                      .backgroundColor('#38383A')
                      .borderRadius(3)
                      .margin({ top: 6 })
                  }
                  .width('100%')
                  .padding(8)
                  .alignItems(HorizontalAlign.Start)
                }
                .width('100%')
                .backgroundColor('#000000')
                .borderRadius(8)
                .border({ width: 2, color: this.currentTheme === ThemeMode.DARK ? '#007AFF' : '#38383A' })

                Text('深色')
                  .fontSize(12)
                  .fontColor(this.currentTheme === ThemeMode.DARK ? '#007AFF' : AppColors.TEXT_TERTIARY)
                  .margin({ top: 8 })
              }
              .layoutWeight(1)
              .onClick(() => {
                this.setTheme(ThemeMode.DARK);
              })
            }
            .width('100%')
            .padding(16)
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(12)
          }
          .width('100%')
          .margin({ top: 24 })
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 40 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.BACKGROUND_SECONDARY)
      .id(`appearance-content-${this.themeVersion}`) // 添加ID以强制响应主题变化
    }
    .title('外观设置')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  ThemeOption(title: string, mode: ThemeMode, iconText: string, description: string) {
    Row() {
      // 图标
      Column() {
        Text(iconText)
          .fontSize(18)
      }
      .width(32)
      .height(32)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(AppColors.BACKGROUND_TERTIARY)
      .borderRadius(8)

      // 文字
      Column() {
        Text(title)
          .fontSize(16)
          .fontColor(AppColors.TEXT_PRIMARY)

        Text(description)
          .fontSize(12)
          .fontColor(AppColors.TEXT_TERTIARY)
          .margin({ top: 2 })
      }
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 12 })
      .layoutWeight(1)

      // 选中标记
      if (this.currentTheme === mode) {
        Text('✓')
          .fontSize(18)
          .fontColor('#007AFF')
          .fontWeight(FontWeight.Medium)
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .onClick(() => {
      this.setTheme(mode);
    })
  }

  async setTheme(mode: ThemeMode): Promise<void> {
    this.currentTheme = mode;
    await themeManager.setThemeMode(mode);
  }
}
