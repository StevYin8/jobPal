import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';

@Entry
@Component
struct AboutPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }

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

            Text('JobPal 求职记')
              .fontSize(28)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppColors.TEXT_PRIMARY)
              .margin({ top: 16 })

            Text('版本 1.3.3 (3)')
              .fontSize(14)
              .fontColor(AppColors.TEXT_SECONDARY)
              .margin({ top: 8 })
          }
          .width('100%')
          .padding({ top: 40, bottom: 40 })

          // 应用介绍 - iOS风格
          Column() {
            Text('JobPal 求职记是一款 AI 驱动的一体化职业道路规划平台。我们不仅帮助您管理求职流程，更通过智能 AI 技术为您的职业发展提供全方位支持。')
              .fontSize(16)
              .fontColor(AppColors.TEXT_PRIMARY)
              .lineHeight(26)

            Text('\n从职位匹配、简历优化、面试准备到 offer 谈判，AI 助手全程陪伴，让求职不再迷茫。')
              .fontSize(16)
              .fontColor(AppColors.TEXT_PRIMARY)
              .lineHeight(26)

            Text('\n我们的使命是用 AI 简化求职过程，让每一位求职者都能高效找到理想的工作机会，开启精彩的职业旅程。')
              .fontSize(16)
              .fontColor(AppColors.TEXT_PRIMARY)
              .lineHeight(26)
          }
          .width('100%')
          .padding(16)
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ bottom: 16 })
          .alignItems(HorizontalAlign.Start)

          // 功能亮点 - iOS风格
          Column() {
            Text('功能亮点')
              .fontSize(17)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppColors.TEXT_PRIMARY)
              .margin({ bottom: 16 })

            this.FeatureItem('🤖', 'AI 智能助手', '多角色 AI 顾问，提供专业求职建议')
            this.FeatureItem('🎯', 'JD 智能匹配', 'AI 解析职位要求，精准匹配度分析')
            this.FeatureItem('💼', '职位跟踪', '轻松管理申请过的所有职位')
            this.FeatureItem('📅', '面试管理', '记录面试安排并设置提醒')
            this.FeatureItem('📊', '数据可视化', '直观展示求职进度和趋势')
            this.FeatureItem('📄', '简历管理', '多版本简历轻松切换')
            this.FeatureItem('🔄', '跨平台数据互联', 'iOS与鸿蒙数据完全互通')
          }
          .width('100%')
          .padding(16)
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ bottom: 16 })
          .alignItems(HorizontalAlign.Start)

          // 联系我们
          Column() {
            this.LinkItem('联系我们（小红书私信）', () => {
              this.openXiaohongshu();
            })
          }
          .width('100%')
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ bottom: 16 })

          // 服务条款
          Column() {
            this.LinkItem('隐私政策', () => {
              this.openUrl('https://stevyin.com/jobpal/privacy');
            })
            Divider().color('#E5E5EA').margin({ left: 16 })
            this.LinkItem('用户协议', () => {
              this.openUrl('https://stevyin.com/jobpal/terms');
            })
          }
          .width('100%')
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(12)
          .margin({ bottom: 16 })

          // 版权信息
          Text('© 2026 JobPal 求职记. All rights reserved.')
            .fontSize(12)
            .fontColor(AppColors.TEXT_TERTIARY)
            .margin({ bottom: 40 })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.BACKGROUND_SECONDARY)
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
          .fontColor(AppColors.TEXT_PRIMARY)

        Text(desc)
          .fontSize(14)
          .fontColor(AppColors.TEXT_SECONDARY)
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
        .fontColor(AppColors.TEXT_PRIMARY)
        .layoutWeight(1)

      Text('>')
        .fontSize(16)
        .fontColor(AppColors.TEXT_TERTIARY)
    }
    .width('100%')
    .height(50)
    .padding({ left: 16, right: 16 })
    .onClick(onClick)
  }

  // 打开小红书
  openXiaohongshu(): void {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      context.openLink('https://www.xiaohongshu.com/user/profile/5f128dcf00000000010053d8?xsec_token=YBBAZr5TpADz0Bp4-jdYindsiJZXjVDQ4UswwsjOGXIYY=&xsec_source=app_share&xhsshare=CopyLink&appuid=5f128dcf00000000010053d8&apptime=1751873555&share_id=8f5c92dbf13d43b594db3da0045bac93', {
        appLinkingOnly: false
      });
    } catch (error) {
      console.error('Open Xiaohongshu error:', JSON.stringify(error));
      try {
        const ctx = getContext(this) as common.UIAbilityContext;
        ctx.startAbility({
          action: 'ohos.want.action.viewData',
          entities: ['entity.system.browsable'],
          uri: 'https://www.xiaohongshu.com/user/profile/5f128dcf00000000010053d8?xsec_token=YBBAZr5TpADz0Bp4-jdYindsiJZXjVDQ4UswwsjOGXIYY=&xsec_source=app_share&xhsshare=CopyLink&appuid=5f128dcf00000000010053d8&apptime=1751873555&share_id=8f5c92dbf13d43b594db3da0045bac93'
        });
      } catch (e) {
        console.error('Start browser error:', JSON.stringify(e));
        promptAction.showToast({
          message: '无法打开小红书',
          duration: 2000
        });
      }
    }
  }

  // 打开外部URL
  openUrl(url: string): void {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      context.openLink(url, {
        appLinkingOnly: false
      });
    } catch (error) {
      console.error('Open URL error:', JSON.stringify(error));
      // 如果openLink失败，尝试使用startAbility打开浏览器
      try {
        const ctx = getContext(this) as common.UIAbilityContext;
        ctx.startAbility({
          action: 'ohos.want.action.viewData',
          entities: ['entity.system.browsable'],
          uri: url
        });
      } catch (e) {
        console.error('Start browser error:', JSON.stringify(e));
        promptAction.showToast({
          message: '无法打开链接',
          duration: 2000
        });
      }
    }
  }
}
