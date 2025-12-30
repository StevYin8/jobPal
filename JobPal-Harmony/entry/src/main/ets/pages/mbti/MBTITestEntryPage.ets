import { router } from '@kit.ArkUI';
import { AppColors } from '../../constants/Colors';
import { MBTIResult, MBTITypeData, MBTIType } from '../../models/MBTIModel';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct MBTITestEntryPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @State testHistory: MBTIResult[] = [];
  @State swipedItemId: string = '';
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


  aboutToAppear(): void {
    this.loadHistory();
  }

  onPageShow(): void {
    this.loadHistory();
  }

  loadHistory(): void {
    this.testHistory = dataManager.getMBTIResults();
  }

  async deleteResult(id: string): Promise<void> {
    await dataManager.deleteMBTIResult(id);
    this.loadHistory();
    this.swipedItemId = '';
  }

  getTypeColor(type: MBTIType): string {
    return MBTITypeData[type]?.color || '#007AFF';
  }

  formatDate(date: Date): string {
    const d = new Date(date);
    return `${d.getFullYear()}-${(d.getMonth() + 1).toString().padStart(2, '0')}-${d.getDate().toString().padStart(2, '0')}`;
  }

  build() {
    Navigation() {
      Scroll() {
        Column() {
          this.HeaderBanner()
          this.BenefitsSection()
          this.StartButton()

          if (this.testHistory.length > 0) {
            this.HistorySection()
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 16, bottom: 40 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.BACKGROUND_SECONDARY)
    }
    .title('16型人格测评')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  HeaderBanner(): void {
    Column() {
      Row({ space: -8 }) {
        ForEach(['ENTJ', 'ESTP', 'INTP', 'ISFP'], (type: string) => {
          Text(type)
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .backgroundColor(this.getTypeColor(type as MBTIType))
            .borderRadius(6)
        })
      }

      Text('16型人格职业测试')
        .fontSize(26)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ top: 12 })

      Text('探索自我，解锁职业潜力')
        .fontSize(15)
        .fontColor(AppColors.TEXT_SECONDARY)
        .margin({ top: 8 })
    }
    .width('100%')
    .padding({ top: 30, bottom: 30 })
    .linearGradient({
      direction: GradientDirection.RightBottom,
      colors: [['#FFF5E6', 0], ['#FFE4CC', 1]]
    })
    .borderRadius(16)
    .margin({ bottom: 20 })
  }

  @Builder
  BenefitsSection(): void {
    Column() {
      Text('核心权益')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.TEXT_PRIMARY)
        .width('100%')
        .margin({ bottom: 12 })

      Row({ space: 16 }) {
        this.BenefitItem('📊', '专业测评报告')
        this.BenefitItem('🎯', '职业规划建议')
        this.BenefitItem('📈', '多维度解析')
      }
      .width('100%')

      // TODO: 下个版本恢复 Pro 会员提示
      // if (!dataManager.isPro) {
      //   Row({ space: 8 }) {
      //     Text('💡')
      //       .fontSize(14)
      //     Text('升级Pro版解锁完整测评报告和职业建议')
      //       .fontSize(13)
      //       .fontColor(AppColors.TEXT_SECONDARY)
      //       .layoutWeight(1)
      //     Text('了解详情 >')
      //       .fontSize(13)
      //       .fontColor('#007AFF')
      //   }
      //   .width('100%')
      //   .padding(12)
      //   .backgroundColor('#F0F8FF')
      //   .borderRadius(8)
      //   .margin({ top: 12 })
      //   .onClick(() => {
      //     router.pushUrl({ url: 'pages/profile/SubscriptionPage' });
      //   })
      // }
    }
    .width('100%')
    .padding(16)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(12)
    .margin({ bottom: 20 })
  }

  @Builder
  BenefitItem(iconText: string, title: string): void {
    Column() {
      Text(iconText)
        .fontSize(28)
        .margin({ bottom: 8 })
      Text(title)
        .fontSize(13)
        .fontColor(AppColors.TEXT_SECONDARY)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  StartButton(): void {
    Column() {
      Button() {
        Row({ space: 8 }) {
          Text('▶')
            .fontSize(14)
            .fontColor(Color.White)
          Text('开始测评')
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
        }
      }
      .width('100%')
      .height(54)
      .linearGradient({
        direction: GradientDirection.Right,
        colors: [['#FF8C42', 0], ['#FF6B35', 1]]
      })
      .borderRadius(12)
      .onClick(() => {
        router.pushUrl({ url: 'pages/mbti/MBTITestPage' });
      })

      Row({ space: 16 }) {
        Row({ space: 4 }) {
          Text('🕐')
            .fontSize(13)
          Text('约8分钟')
            .fontSize(13)
            .fontColor(AppColors.TEXT_TERTIARY)
        }
        Row({ space: 4 }) {
          Text('≡')
            .fontSize(13)
          Text('48道题')
            .fontSize(13)
            .fontColor(AppColors.TEXT_TERTIARY)
        }
      }
      .margin({ top: 12 })
    }
    .width('100%')
    .margin({ bottom: 20 })
  }

  @Builder
  HistorySection(): void {
    Column() {
      Text('测评记录')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.TEXT_PRIMARY)
        .width('100%')
        .margin({ bottom: 12 })

      ForEach(this.testHistory.slice(0, 5), (result: MBTIResult) => {
        this.SwipeableHistoryItem(result)
      })
    }
    .width('100%')
  }

  @Builder
  SwipeableHistoryItem(result: MBTIResult): void {
    Stack() {
      Row() {
        Blank()
        Button('删除')
          .fontSize(14)
          .fontColor(Color.White)
          .backgroundColor('#FF3B30')
          .height(64)
          .width(70)
          .borderRadius(10)
          .onClick(() => {
            this.deleteResult(result.id);
          })
      }
      .width('100%')
      .height(64)

      Row() {
        Column() {
          Text(result.type)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
        }
        .width(60)
        .height(40)
        .backgroundColor(this.getTypeColor(result.type))
        .borderRadius(8)
        .justifyContent(FlexAlign.Center)

        Column() {
          Text(MBTITypeData[result.type]?.name || result.type)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(AppColors.TEXT_PRIMARY)

          Text(this.formatDate(result.testDate))
            .fontSize(13)
            .fontColor(AppColors.TEXT_TERTIARY)
            .margin({ top: 2 })
        }
        .alignItems(HorizontalAlign.Start)
        .margin({ left: 12 })
        .layoutWeight(1)

        Text('>')
          .fontSize(16)
          .fontColor(AppColors.TEXT_TERTIARY)
      }
      .width('100%')
      .height(64)
      .padding(12)
      .backgroundColor(AppColors.BACKGROUND_CARD)
      .borderRadius(10)
      .translate({ x: this.swipedItemId === result.id ? -70 : 0 })
      .animation({ duration: 200, curve: Curve.EaseOut })
      .gesture(
        PanGesture({ direction: PanDirection.Horizontal })
          .onActionStart(() => {
            if (this.swipedItemId !== '' && this.swipedItemId !== result.id) {
              this.swipedItemId = '';
            }
          })
          .onActionUpdate((event?: GestureEvent) => {
            if (event !== undefined && event.offsetX < -30) {
              this.swipedItemId = result.id;
            } else if (event !== undefined && event.offsetX > 30) {
              this.swipedItemId = '';
            }
          })
      )
      .onClick(() => {
        if (this.swipedItemId === result.id) {
          this.swipedItemId = '';
        } else if (this.swipedItemId !== '') {
          this.swipedItemId = '';
        } else {
          router.pushUrl({
            url: 'pages/mbti/MBTIResultPage',
            params: { result: result }
          });
        }
      })
    }
    .width('100%')
    .height(64)
    .margin({ bottom: 8 })
    .clip(true)
    .borderRadius(10)
  }
}
