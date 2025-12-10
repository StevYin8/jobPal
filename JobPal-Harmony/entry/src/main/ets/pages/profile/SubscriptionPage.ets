import { router } from '@kit.ArkUI';
import { dataManager } from '../../services/DataManager';

@Entry
@Component
struct SubscriptionPageEntry {
  @State isPro: boolean = false;
  @State selectedPlan: string = 'yearly';
  @State isLoading: boolean = false;

  private plans: SubscriptionPlan[] = [
    {
      id: 'yearly',
      name: '年度会员',
      price: '¥98',
      originalPrice: '¥198',
      period: '/年',
      discount: '5折',
      features: ['无限AI对话', '高级职位分析', 'JD智能解析', '简历匹配分析', '云端数据同步', '优先客服支持']
    },
    {
      id: 'monthly',
      name: '月度会员',
      price: '¥18',
      originalPrice: '',
      period: '/月',
      discount: '',
      features: ['无限AI对话', '高级职位分析', 'JD智能解析', '简历匹配分析']
    }
  ];

  aboutToAppear(): void {
    this.isPro = dataManager.isPro;
  }

  build() {
    Navigation() {
      Scroll() {
        Column() {
          // Pro 功能介绍
          this.FeatureHeader()

          // 订阅计划
          this.PlanSelector()

          // 功能列表
          this.FeatureList()

          // 订阅按钮
          Button(this.isLoading ? '处理中...' : (this.isPro ? '已订阅' : '立即订阅'))
            .width('100%')
            .height(50)
            .fontSize(16)
            .fontColor('#000000')
            .backgroundColor('#FFD700')
            .borderRadius(25)
            .enabled(!this.isPro && !this.isLoading)
            .margin({ top: 24 })
            .onClick(() => {
              this.subscribe();
            })

          // 恢复购买
          if (!this.isPro) {
            Text('恢复购买')
              .fontSize(14)
              .fontColor('#0088FF')
              .margin({ top: 16 })
              .onClick(() => {
                this.restorePurchase();
              })
          }

          // 说明文字
          Text('订阅将自动续期，可随时在设置中取消')
            .fontSize(12)
            .fontColor('#999999')
            .margin({ top: 12 })

          Text('订阅即表示同意《用户协议》和《隐私政策》')
            .fontSize(12)
            .fontColor('#999999')
            .margin({ top: 8, bottom: 40 })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 16 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F7F7F7')
    }
    .title('订阅会员')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  FeatureHeader() {
    Column() {
      // Pro 图标
      Row({ space: 8 }) {
        Image($r('sys.symbol.crown_fill'))
          .width(32)
          .height(32)
          .fillColor('#FFD700')

        Text('Pro')
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFD700')
      }
      .margin({ bottom: 12 })

      Text('解锁全部高级功能')
        .fontSize(18)
        .fontColor('#000000')

      Text('让求职更高效，面试更自信')
        .fontSize(14)
        .fontColor('#666666')
        .margin({ top: 4 })
    }
    .width('100%')
    .padding(24)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .margin({ bottom: 16 })
  }

  @Builder
  PlanSelector() {
    Column() {
      ForEach(this.plans, (plan: SubscriptionPlan) => {
        Row() {
          Column() {
            Row({ space: 8 }) {
              Text(plan.name)
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor('#000000')

              if (plan.discount) {
                Text(plan.discount)
                  .fontSize(11)
                  .fontColor('#FFFFFF')
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  .backgroundColor('#FF3B30')
                  .borderRadius(4)
              }
            }

            Row({ space: 8 }) {
              Text(plan.price)
                .fontSize(24)
                .fontWeight(FontWeight.Bold)
                .fontColor('#000000')

              Text(plan.period)
                .fontSize(14)
                .fontColor('#666666')

              if (plan.originalPrice) {
                Text(plan.originalPrice)
                  .fontSize(14)
                  .fontColor('#CCCCCC')
                  .decoration({ type: TextDecorationType.LineThrough })
              }
            }
            .margin({ top: 4 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          // 选中标识
          if (this.selectedPlan === plan.id) {
            Image($r('sys.symbol.checkmark_circle_fill'))
              .width(24)
              .height(24)
              .fillColor('#0088FF')
          } else {
            Circle()
              .width(24)
              .height(24)
              .fill(Color.Transparent)
              .stroke('#CCCCCC')
              .strokeWidth(2)
          }
        }
        .width('100%')
        .padding(16)
        .backgroundColor(this.selectedPlan === plan.id ? '#F0F8FF' : '#FFFFFF')
        .borderRadius(12)
        .border({
          width: this.selectedPlan === plan.id ? 2 : 1,
          color: this.selectedPlan === plan.id ? '#0088FF' : '#E5E5E5'
        })
        .margin({ bottom: 12 })
        .onClick(() => {
          this.selectedPlan = plan.id;
        })
      })
    }
    .width('100%')
    .margin({ bottom: 16 })
  }

  @Builder
  FeatureList() {
    Column() {
      Text('Pro 会员专享')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor('#000000')
        .margin({ bottom: 16 })

      ForEach([
        { icon: '🤖', title: '无限AI对话', desc: '不限次数与AI顾问交流' },
        { icon: '📊', title: '高级职位分析', desc: '深度分析职位匹配度' },
        { icon: '📝', title: 'JD智能解析', desc: '一键提取职位关键信息' },
        { icon: '📄', title: '简历匹配分析', desc: '精准匹配简历与职位' },
        { icon: '☁️', title: '云端数据同步', desc: '数据安全，多设备同步' },
        { icon: '💬', title: '优先客服支持', desc: '专属客服快速响应' }
      ], (feature: FeatureItem) => {
        Row() {
          Text(feature.icon)
            .fontSize(24)
            .margin({ right: 12 })

          Column() {
            Text(feature.title)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor('#000000')

            Text(feature.desc)
              .fontSize(13)
              .fontColor('#666666')
              .margin({ top: 2 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Image($r('sys.symbol.checkmark'))
            .width(18)
            .height(18)
            .fillColor('#34C759')
        }
        .width('100%')
        .padding({ top: 12, bottom: 12 })
      })
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
  }

  async subscribe(): Promise<void> {
    this.isLoading = true;

    try {
      // TODO: 实现华为IAP支付
      // 这里暂时模拟订阅成功
      await new Promise<void>((resolve) => setTimeout(resolve, 1500));

      await dataManager.setIsPro(true);
      this.isPro = true;
    } catch (error) {
      console.error('Subscribe error:', JSON.stringify(error));
    } finally {
      this.isLoading = false;
    }
  }

  async restorePurchase(): Promise<void> {
    this.isLoading = true;

    try {
      // TODO: 实现恢复购买
      await new Promise<void>((resolve) => setTimeout(resolve, 1000));
    } catch (error) {
      console.error('Restore purchase error:', JSON.stringify(error));
    } finally {
      this.isLoading = false;
    }
  }
}

interface SubscriptionPlan {
  id: string;
  name: string;
  price: string;
  originalPrice: string;
  period: string;
  discount: string;
  features: string[];
}

interface FeatureItem {
  icon: string;
  title: string;
  desc: string;
}
