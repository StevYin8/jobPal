import { router } from '@kit.ArkUI';

@Entry
@Component
struct AboutPageEntry {
  build() {
    Navigation() {
      Scroll() {
        Column() {
          // 应用图标和名称
          Column() {
            // 应用图标
            Column() {
              Text('职')
                .fontSize(40)
                .fontWeight(FontWeight.Bold)
                .fontColor('#FFFFFF')
            }
            .width(100)
            .height(100)
            .backgroundColor('#0088FF')
            .borderRadius(24)
            .justifyContent(FlexAlign.Center)

            Text('职派')
              .fontSize(24)
              .fontWeight(FontWeight.Bold)
              .fontColor('#000000')
              .margin({ top: 16 })

            Text('JobPal')
              .fontSize(14)
              .fontColor('#999999')
              .margin({ top: 4 })

            Text('版本 1.0.0')
              .fontSize(13)
              .fontColor('#999999')
              .margin({ top: 8 })
          }
          .width('100%')
          .padding({ top: 40, bottom: 40 })

          // 应用介绍
          Column() {
            Text('关于职派')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor('#000000')
              .margin({ bottom: 12 })

            Text('职派是一款智能求职助手应用，帮助你高效管理求职过程，追踪职位投递状态，记录面试安排，并通过AI助手获取专业的求职建议。')
              .fontSize(14)
              .fontColor('#666666')
              .lineHeight(22)
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .margin({ bottom: 16 })
          .alignItems(HorizontalAlign.Start)

          // 功能特点
          Column() {
            Text('功能特点')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor('#000000')
              .margin({ bottom: 12 })

            this.FeatureItem('📋', '职位管理', '轻松记录和追踪每个职位的投递进度')
            this.FeatureItem('📅', '面试日历', '直观管理所有面试安排，不错过任何机会')
            this.FeatureItem('🤖', 'AI助手', '8种个性化AI人格，提供专业求职建议')
            this.FeatureItem('📊', '数据分析', '可视化展示求职数据，洞察求职趋势')
            this.FeatureItem('📄', '简历管理', '便捷管理多份简历，智能匹配职位')
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .margin({ bottom: 16 })
          .alignItems(HorizontalAlign.Start)

          // 链接
          Column() {
            this.LinkItem('用户协议', () => {
              // TODO: 打开用户协议
            })
            Divider().color('#F0F0F0')
            this.LinkItem('隐私政策', () => {
              // TODO: 打开隐私政策
            })
            Divider().color('#F0F0F0')
            this.LinkItem('开源许可', () => {
              // TODO: 打开开源许可
            })
          }
          .width('100%')
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .margin({ bottom: 24 })

          // 版权信息
          Text('© 2024 JobPal. All rights reserved.')
            .fontSize(12)
            .fontColor('#CCCCCC')
            .margin({ bottom: 40 })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F7F7F7')
    }
    .title('关于')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  FeatureItem(emoji: string, title: string, desc: string) {
    Row() {
      Text(emoji)
        .fontSize(24)
        .margin({ right: 12 })

      Column() {
        Text(title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#000000')

        Text(desc)
          .fontSize(13)
          .fontColor('#666666')
          .margin({ top: 2 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ top: 8, bottom: 8 })
  }

  @Builder
  LinkItem(title: string, onClick: () => void) {
    Row() {
      Text(title)
        .fontSize(16)
        .fontColor('#000000')
        .layoutWeight(1)

      Image($r('sys.symbol.chevron_right'))
        .width(16)
        .height(16)
        .fillColor('#CCCCCC')
    }
    .width('100%')
    .height(50)
    .padding({ left: 16, right: 16 })
    .onClick(onClick)
  }
}
