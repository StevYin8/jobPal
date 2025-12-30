import { router } from '@kit.ArkUI';

import { AppColors } from '../../constants/Colors';
@Entry
@Component
struct PrivacySettingsPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @State locationTracking: boolean = false;
  @State dataCollection: boolean = true;
  @State personalized: boolean = true;
  @State analyticsEnabled: boolean = true;
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


  build() {
    Navigation() {
      Scroll() {
        Column() {
          // 数据隐私
          this.SectionHeader('数据隐私')

          Column() {
            this.ToggleItem('位置信息', '允许应用使用您的位置信息推荐附近工作', this.locationTracking, (value: boolean) => {
              this.locationTracking = value;
            })

            Divider().color(AppColors.SEPARATOR).margin({ left: 50 })

            this.ToggleItem('数据收集', '收集使用数据以改进应用体验', this.dataCollection, (value: boolean) => {
              this.dataCollection = value;
            })

            Divider().color(AppColors.SEPARATOR).margin({ left: 50 })

            this.ToggleItem('个性化推荐', '根据您的简历和搜索记录推荐职位', this.personalized, (value: boolean) => {
              this.personalized = value;
            })

            Divider().color(AppColors.SEPARATOR).margin({ left: 50 })

            this.ToggleItem('使用分析', '帮助我们了解功能使用情况', this.analyticsEnabled, (value: boolean) => {
              this.analyticsEnabled = value;
            })
          }
          .width('100%')
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ bottom: 24 })

          // 账户安全
          this.SectionHeader('账户安全')

          Column() {
            this.MenuItem('修改密码', '🔐')
            Divider().color(AppColors.SEPARATOR).margin({ left: 50 })
            this.MenuItem('登录设备管理', '📱')
            Divider().color(AppColors.SEPARATOR).margin({ left: 50 })
            this.MenuItem('两步验证', '🛡️')
          }
          .width('100%')
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ bottom: 24 })

          // 数据管理
          this.SectionHeader('数据管理')

          Column() {
            this.MenuItem('下载我的数据', '📥')
            Divider().color(AppColors.SEPARATOR).margin({ left: 50 })
            this.MenuItemDanger('删除所有数据', '🗑️')
          }
          .width('100%')
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ bottom: 24 })

          // 说明文字
          Text('我们重视您的隐私。您的数据仅存储在本地设备上，不会上传到服务器。')
            .fontSize(13)
            .fontColor(AppColors.TEXT_TERTIARY)
            .textAlign(TextAlign.Center)
            .padding({ left: 20, right: 20 })
            .margin({ top: 8 })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 40 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.BACKGROUND_SECONDARY)
    }
    .title('隐私设置')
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
  ToggleItem(title: string, subtitle: string, isOn: boolean, onChange: (value: boolean) => void) {
    Row() {
      Column() {
        Text(title)
          .fontSize(16)
          .fontColor(AppColors.TEXT_PRIMARY)

        Text(subtitle)
          .fontSize(13)
          .fontColor(AppColors.TEXT_TERTIARY)
          .margin({ top: 4 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Toggle({ type: ToggleType.Switch, isOn: isOn })
        .selectedColor('#007AFF')
        .onChange(onChange)
    }
    .width('100%')
    .padding(16)
  }

  @Builder
  MenuItem(title: string, iconText: string) {
    Row() {
      Text(iconText)
        .fontSize(18)
        .margin({ right: 12 })

      Text(title)
        .fontSize(16)
        .fontColor(AppColors.TEXT_PRIMARY)
        .layoutWeight(1)

      Text('>')
        .fontSize(16)
        .fontColor(AppColors.TEXT_TERTIARY)
    }
    .width('100%')
    .height(52)
    .padding({ left: 16, right: 16 })
  }

  @Builder
  MenuItemDanger(title: string, iconText: string) {
    Row() {
      Text(iconText)
        .fontSize(18)
        .margin({ right: 12 })

      Text(title)
        .fontSize(16)
        .fontColor('#FF3B30')
        .layoutWeight(1)

      Text('>')
        .fontSize(16)
        .fontColor(AppColors.TEXT_TERTIARY)
    }
    .width('100%')
    .height(52)
    .padding({ left: 16, right: 16 })
  }
}
