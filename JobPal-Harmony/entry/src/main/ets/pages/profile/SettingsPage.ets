import { router } from '@kit.ArkUI';
import { themeManager, ThemeMode } from '../../services/ThemeManager';

@Entry
@Component
struct SettingsPageEntry {
  @State currentTheme: ThemeMode = ThemeMode.SYSTEM;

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
            this.ThemeOption('跟随系统', ThemeMode.SYSTEM, $r('sys.symbol.circle_lefthalf_filled'))
            Divider().color('#F0F0F0').margin({ left: 50 })
            this.ThemeOption('浅色模式', ThemeMode.LIGHT, $r('sys.symbol.sun_max'))
            Divider().color('#F0F0F0').margin({ left: 50 })
            this.ThemeOption('深色模式', ThemeMode.DARK, $r('sys.symbol.moon'))
          }
          .width('100%')
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .margin({ bottom: 24 })

          // 语言设置
          this.SectionHeader('语言')

          Column() {
            Row() {
              Image($r('sys.symbol.globe'))
                .width(22)
                .height(22)
                .fillColor('#666666')
                .margin({ right: 12 })

              Text('应用语言')
                .fontSize(16)
                .fontColor('#000000')
                .layoutWeight(1)

              Text('简体中文')
                .fontSize(14)
                .fontColor('#999999')
                .margin({ right: 8 })

              Image($r('sys.symbol.chevron_right'))
                .width(16)
                .height(16)
                .fillColor('#CCCCCC')
            }
            .width('100%')
            .height(52)
            .padding({ left: 16, right: 16 })
          }
          .width('100%')
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .margin({ bottom: 24 })

          // 通知设置
          this.SectionHeader('通知')

          Column() {
            this.ToggleOption('面试提醒', '面试前一天和两小时前提醒', true)
            Divider().color('#F0F0F0').margin({ left: 50 })
            this.ToggleOption('投递提醒', '提醒你跟进投递状态', false)
          }
          .width('100%')
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .margin({ bottom: 24 })

          // 数据设置
          this.SectionHeader('数据')

          Column() {
            this.MenuItem('清除缓存', $r('sys.symbol.trash'), () => {
              this.clearCache();
            })
            Divider().color('#F0F0F0').margin({ left: 50 })
            this.MenuItem('重置应用', $r('sys.symbol.arrow_counterclockwise'), () => {
              this.resetApp();
            }, true)
          }
          .width('100%')
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 40 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F7F7F7')
    }
    .title('设置')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  SectionHeader(title: string) {
    Text(title)
      .fontSize(13)
      .fontColor('#999999')
      .margin({ bottom: 8, left: 4 })
  }

  @Builder
  ThemeOption(title: string, mode: ThemeMode, icon: Resource) {
    Row() {
      Image(icon)
        .width(22)
        .height(22)
        .fillColor('#666666')
        .margin({ right: 12 })

      Text(title)
        .fontSize(16)
        .fontColor('#000000')
        .layoutWeight(1)

      if (this.currentTheme === mode) {
        Image($r('sys.symbol.checkmark'))
          .width(18)
          .height(18)
          .fillColor('#0088FF')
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
    @State isEnabled: boolean = initialValue;

    Row() {
      Column() {
        Text(title)
          .fontSize(16)
          .fontColor('#000000')

        Text(subtitle)
          .fontSize(12)
          .fontColor('#999999')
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
  MenuItem(title: string, icon: Resource, onClick: () => void, isDanger: boolean = false) {
    Row() {
      Image(icon)
        .width(22)
        .height(22)
        .fillColor(isDanger ? '#FF3B30' : '#666666')
        .margin({ right: 12 })

      Text(title)
        .fontSize(16)
        .fontColor(isDanger ? '#FF3B30' : '#000000')
        .layoutWeight(1)

      Image($r('sys.symbol.chevron_right'))
        .width(16)
        .height(16)
        .fillColor('#CCCCCC')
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
