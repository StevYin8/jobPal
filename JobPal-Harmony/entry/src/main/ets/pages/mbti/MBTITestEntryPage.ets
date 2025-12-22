import { router } from '@kit.ArkUI';
import { MBTIResult, MBTITypeData, MBTIType } from '../../models/MBTIModel';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct MBTITestEntryPageEntry {
  @State testHistory: MBTIResult[] = [];
  @State swipedItemId: string = ''; // 当前滑动展开的项目ID

  aboutToAppear(): void {
    this.loadHistory();
  }

  onPageShow(): void {
    this.loadHistory();
  }

  loadHistory(): void {
    this.testHistory = dataManager.getMBTIResults();
  }

  // 删除测评记录
  async deleteResult(id: string): Promise<void> {
    await dataManager.deleteMBTIResult(id);
    this.loadHistory();
    this.swipedItemId = '';
  }

  build() {
    Navigation() {
      Scroll() {
        Column() {
          // 顶部横幅
          this.HeaderBanner()

          // 核心权益
          this.BenefitsSection()

          // 开始测评按钮
          this.StartButton()

          // 历史记录
          if (this.testHistory.length > 0) {
            this.HistorySection()
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 16, bottom: 40 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F7F7F7')
    }
    .title('16型人格测评')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  HeaderBanner() {
    Column() {
      // 类型标签展示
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
        .fontColor('#333333')
        .margin({ top: 12 })

      Text('探索自我，解锁职业潜力')
        .fontSize(15)
        .fontColor('#666666')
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
  BenefitsSection() {
    Column() {
      Row() {
        Text('核心权益')
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor('#333333')
          .layoutWeight(1)

        // Pro标签
        Row({ space: 4 }) {
          Text('👑')
            .fontSize(12)
          Text('Pro')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFD700')
        }
        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
        .backgroundColor('#FFF8DC')
        .borderRadius(10)
        .onClick(() => {
          router.pushUrl({ url: 'pages/profile/SubscriptionPage' });
        })
      }
      .width('100%')
      .margin({ bottom: 12 })

      Row({ space: 16 }) {
        this.BenefitItem('📊', '专业测评报告')
        this.BenefitItem('🎯', '职业规划建议')
        this.BenefitItem('📈', '多维度解析')
      }
      .width('100%')

      // 升级提示
      if (!dataManager.isPro) {
        Row({ space: 8 }) {
          Text('💡')
            .fontSize(14)
          Text('升级Pro版解锁完整测评报告和职业建议')
            .fontSize(13)
            .fontColor('#666666')
            .layoutWeight(1)
          Text('了解详情 >')
            .fontSize(13)
            .fontColor('#007AFF')
        }
        .width('100%')
        .padding(12)
        .backgroundColor('#F0F8FF')
        .borderRadius(8)
        .margin({ top: 12 })
        .onClick(() => {
          router.pushUrl({ url: 'pages/profile/SubscriptionPage' });
        })
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(12)
    .margin({ bottom: 20 })
  }

  @Builder
  BenefitItem(iconText: string, title: string) {
    Column() {
      Text(iconText)
        .fontSize(28)
        .margin({ bottom: 8 })
      Text(title)
        .fontSize(13)
        .fontColor('#666666')
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  StartButton() {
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
            .fontColor('#999999')
        }
        Row({ space: 4 }) {
          Text('≡')
            .fontSize(13)
          Text('48道题')
            .fontSize(13)
            .fontColor('#999999')
        }
      }
      .margin({ top: 12 })
    }
    .width('100%')
    .margin({ bottom: 20 })
  }

  @Builder
  HistorySection() {
    Column() {
      Text('测评记录')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor('#333333')
        .width('100%')
        .margin({ bottom: 12 })

      ForEach(this.testHistory.slice(0, 5), (result: MBTIResult) => {
        this.SwipeableHistoryItem(result)
      })
    }
    .width('100%')
  }

  @Builder
  SwipeableHistoryItem(result: MBTIResult) {
    Stack() {
      // 删除按钮（底层）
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

      // 主内容（上层，可滑动）
      Row() {
        // 类型标签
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

        // 信息
        Column() {
          Text(MBTITypeData[result.type]?.name || result.type)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor('#333333')

          Text(this.formatDate(result.testDate))
            .fontSize(13)
            .fontColor('#999999')
            .margin({ top: 2 })
        }
        .alignItems(HorizontalAlign.Start)
        .margin({ left: 12 })
        .layoutWeight(1)

        Text('>')
          .fontSize(16)
          .fontColor('#CCCCCC')
      }
      .width('100%')
      .height(64)
      .padding(12)
      .backgroundColor('#FFFFFF')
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
          .onActionUpdate((event: GestureEvent) => {
            if (event.offsetX < -30) {
              this.swipedItemId = result.id;
            } else if (event.offsetX > 30) {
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

  getTypeColor(type: MBTIType): string {
    return MBTITypeData[type]?.color || '#007AFF';
  }

  formatDate(date: Date): string {
    const d = new Date(date);
    return `${d.getFullYear()}-${(d.getMonth() + 1).toString().padStart(2, '0')}-${d.getDate().toString().padStart(2, '0')}`;
  }
}
