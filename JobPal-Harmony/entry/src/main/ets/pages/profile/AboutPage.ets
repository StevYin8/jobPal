import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';

@Entry
@Component
struct AboutPageEntry {
  build() {
    Navigation() {
      Scroll() {
        Column() {
          // 应用图标和名称 - iOS风格
          Column() {
            // 公文包图标
            Column() {
              Text('💼')
                .fontSize(50)
            }
            .width(100)
            .height(100)
            .backgroundColor('#E1F0FF')
            .borderRadius(24)
            .justifyContent(FlexAlign.Center)

            Text('JobPal')
              .fontSize(28)
              .fontWeight(FontWeight.Bold)
              .fontColor('#000000')
              .margin({ top: 16 })

            Text('版本 1.3.3 (3)')
              .fontSize(14)
              .fontColor('#8E8E93')
              .margin({ top: 8 })
          }
          .width('100%')
          .padding({ top: 40, bottom: 40 })

          // 应用介绍 - iOS风格
          Column() {
            Text('JobPal 是您的求职伙伴，帮助您轻松管理求职流程、跟踪申请进度。内置 AI 助手支持 JD 智能解析、简历匹配分析和面试辅导，让求职更高效。')
              .fontSize(16)
              .fontColor('#000000')
              .lineHeight(26)

            Text('\n我们的使命是简化求职过程，让每一位求职者都能找到理想的工作机会。')
              .fontSize(16)
              .fontColor('#000000')
              .lineHeight(26)
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .margin({ bottom: 16 })
          .alignItems(HorizontalAlign.Start)

          // 功能亮点 - iOS风格
          Column() {
            Text('功能亮点')
              .fontSize(17)
              .fontWeight(FontWeight.Medium)
              .fontColor('#000000')
              .margin({ bottom: 16 })

            this.FeatureItem('💼', '职位跟踪', '轻松管理申请过的所有职位')
            this.FeatureItem('📅', '面试管理', '记录面试安排并设置提醒')
            this.FeatureItem('✨', 'AI 智能助手', 'JD解析、简历匹配、面试辅导')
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
              this.openUrl('https://v0-stev-yin-portfolio.vercel.app/jobpal/terms');
            })
            Divider().color('#F0F0F0')
            this.LinkItem('隐私政策', () => {
              this.openUrl('https://v0-stev-yin-portfolio.vercel.app/jobpal/privacy');
            })
            Divider().color('#F0F0F0')
            this.LinkItem('开源许可', () => {
              this.openUrl('https://v0-stev-yin-portfolio.vercel.app/jobpal/licenses');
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
    .title('关于我们')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  FeatureItem(emoji: string, title: string, desc: string) {
    Row() {
      // 图标背景
      Column() {
        Text(emoji)
          .fontSize(20)
      }
      .width(40)
      .height(40)
      .backgroundColor('#E1F0FF')
      .borderRadius(10)
      .justifyContent(FlexAlign.Center)
      .margin({ right: 12 })

      Column() {
        Text(title)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor('#000000')

        Text(desc)
          .fontSize(14)
          .fontColor('#8E8E93')
          .margin({ top: 4 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ top: 10, bottom: 10 })
  }

  @Builder
  LinkItem(title: string, onClick: () => void) {
    Row() {
      Text(title)
        .fontSize(16)
        .fontColor('#000000')
        .layoutWeight(1)

      Text('>')
        .fontSize(16)
        .fontColor('#CCCCCC')
    }
    .width('100%')
    .height(50)
    .padding({ left: 16, right: 16 })
    .onClick(onClick)
  }

  // 打开外部URL
  openUrl(url: string): void {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      context.openLink(url);
    } catch (error) {
      console.error('Open URL error:', JSON.stringify(error));
      promptAction.showToast({
        message: '无法打开链接',
        duration: 2000
      });
    }
  }
}
