import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { aiService } from '../../services/AIService';
import { dataManager } from '../../services/DataManager';
import { AIUsageInfo } from '../../models/ChatMessage';

@Entry
@Component
struct AIUsagePageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @State usageInfo: AIUsageInfo | null = null;
  @State isLoading: boolean = true;
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


  aboutToAppear(): void {
    this.loadUsage();
  }

  async loadUsage(): Promise<void> {
    this.isLoading = true;
    try {
      this.usageInfo = await aiService.getUsageInfo();
    } catch (error) {
      console.error('Load usage error:', JSON.stringify(error));
      this.usageInfo = {
        callsUsed: 0,
        callsLimit: 100,
        callsRemaining: 100,
        isPro: false
      };
    } finally {
      this.isLoading = false;
    }
  }

  build() {
    Navigation() {
      Column() {
        if (this.isLoading) {
          Column() {
            LoadingProgress()
              .width(40)
              .height(40)
            Text('加载中...')
              .fontSize(14)
              .fontColor(AppColors.TEXT_TERTIARY)
              .margin({ top: 12 })
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else if (this.usageInfo) {
          // 使用量概览
          Column() {
            Text('本月AI使用情况')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppColors.TEXT_PRIMARY)
              .margin({ bottom: 20 })

            // 进度环
            Stack() {
              Progress({ 
                value: this.usageInfo.callsUsed, 
                total: this.usageInfo.callsLimit, 
                type: ProgressType.Ring 
              })
                .width(120)
                .height(120)
                .color(this.getProgressColor())
                .backgroundColor('#E5E5E5')
                .style({ strokeWidth: 12 })

              Column() {
                Text(this.usageInfo.callsUsed.toString())
                  .fontSize(32)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(AppColors.TEXT_PRIMARY)

                Text(`/ ${this.usageInfo.callsLimit}`)
                  .fontSize(14)
                  .fontColor(AppColors.TEXT_TERTIARY)
              }
            }

            Text('次对话')
              .fontSize(14)
              .fontColor(AppColors.TEXT_SECONDARY)
              .margin({ top: 12 })
          }
          .width('100%')
          .padding(24)
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(16)
          .margin({ top: 16 })

          // 详细信息
          Column() {
            this.UsageRow('已使用', `${this.usageInfo.callsUsed} 次`)
            Divider().color(AppColors.SEPARATOR)
            this.UsageRow('剩余', `${this.usageInfo.callsRemaining} 次`)
            Divider().color(AppColors.SEPARATOR)
            this.UsageRow('总额度', `${this.usageInfo.callsLimit} 次/月`)
            Divider().color(AppColors.SEPARATOR)
            this.UsageRow('会员状态', this.usageInfo.isPro ? 'Pro 会员' : '免费用户')
          }
          .width('100%')
          .backgroundColor(AppColors.BACKGROUND_CARD)
          .borderRadius(16)
          .margin({ top: 16 })

          // TODO: 下个版本恢复升级提示
          // if (!this.usageInfo.isPro) {
          //   Button('升级 Pro 获取更多额度')
          //     .width('100%')
          //     .height(50)
          //     .fontSize(16)
          //     .fontColor('#FFFFFF')
          //     .backgroundColor('#007AFF')
          //     .borderRadius(25)
          //     .margin({ top: 24 })
          //     .onClick(() => {
          //       router.pushUrl({ url: 'pages/profile/SubscriptionPage' });
          //     })
          // }
        }
      }
      .width('100%')
      .height('100%')
      .padding({ left: 16, right: 16 })
      .backgroundColor(AppColors.BACKGROUND_SECONDARY)
    }
    .title('AI 使用情况')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  UsageRow(label: string, value: string) {
    Row() {
      Text(label)
        .fontSize(15)
        .fontColor(AppColors.TEXT_SECONDARY)

      Blank()

      Text(value)
        .fontSize(15)
        .fontColor(AppColors.TEXT_PRIMARY)
    }
    .width('100%')
    .height(52)
    .padding({ left: 16, right: 16 })
  }

  getProgressColor(): string {
    if (!this.usageInfo) return '#007AFF';
    const ratio = this.usageInfo.callsUsed / this.usageInfo.callsLimit;
    if (ratio >= 0.9) return '#FF3B30';
    if (ratio >= 0.7) return '#FF9500';
    return '#34C759';
  }
}
