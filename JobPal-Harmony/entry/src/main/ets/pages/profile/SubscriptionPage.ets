import { common } from '@kit.AbilityKit';
import { dataManager } from '../../services/DataManager';
import { huaweiIAPService, SubscriptionProductType } from '../../services/HuaweiIAPService';

@Entry
@Component
struct SubscriptionPageEntry {
  @State isPro: boolean = false;
  @State selectedPlan: string = 'jobpal_yearly';
  @State isLoading: boolean = false;
  @State paymentError: string = '';
  @State isIAPReady: boolean = false;

  private plans: SubscriptionPlan[] = [
    {
      id: SubscriptionProductType.MONTHLY,
      name: '月度会员',
      price: '¥18',
      originalPrice: '',
      period: '/月',
      discount: '',
      features: ['无限AI对话', '高级职位分析', 'JD智能解析', '简历匹配分析']
    },
    {
      id: SubscriptionProductType.QUARTERLY,
      name: '季度会员',
      price: '¥38',
      originalPrice: '¥54',
      period: '/季',
      discount: '7折',
      features: ['无限AI对话', '高级职位分析', 'JD智能解析', '简历匹配分析', '云端数据同步']
    },
    {
      id: SubscriptionProductType.YEARLY,
      name: '年度会员',
      price: '¥128',
      originalPrice: '¥216',
      period: '/年',
      discount: '6折',
      features: ['无限AI对话', '高级职位分析', 'JD智能解析', '简历匹配分析', '云端数据同步', '优先客服支持']
    },
    {
      id: SubscriptionProductType.LIFETIME,
      name: '终身会员',
      price: '¥298',
      originalPrice: '',
      period: '',
      discount: '买断',
      features: ['无限AI对话', '高级职位分析', 'JD智能解析', '简历匹配分析', '云端数据同步', '优先客服支持', '永久有效']
    }
  ];

  aboutToAppear(): void {
    this.isPro = dataManager.isPro;
    this.initializeIAP();
  }

  async initializeIAP(): Promise<void> {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      this.isIAPReady = await huaweiIAPService.initialize(context);
      
      if (this.isIAPReady) {
        // 查询商品信息
        await huaweiIAPService.queryProducts();
        // 检查未完成的购买
        await huaweiIAPService.checkUnfinishedPurchases();
        // 检查当前订阅状态
        const hasSubscription = await huaweiIAPService.queryCurrentSubscriptions();
        if (hasSubscription) {
          this.isPro = true;
        }
      }
    } catch (error) {
      console.error('Initialize IAP error:', JSON.stringify(error));
    }
  }

  build() {
    Navigation() {
      Scroll() {
        Column() {
          // Pro 功能介绍
          this.FeatureHeader()

          // 功能对比表 - iOS风格
          this.ComparisonTable()

          // 订阅计划
          this.PlanSelector()

          // 华为支付提示（移除了支付宝/微信选择）
          if (!this.isPro) {
            Column() {
              Row({ space: 8 }) {
                Text('🛡️')
                  .fontSize(20)
                Text('华为安全支付')
                  .fontSize(15)
                  .fontColor('#000000')
                  .fontWeight(FontWeight.Medium)
              }
              
              Text('通过华为应用内支付完成订阅')
                .fontSize(13)
                .fontColor('#666666')
                .margin({ top: 8 })
            }
            .width('100%')
            .padding(16)
            .backgroundColor('#FFFFFF')
            .borderRadius(16)
            .margin({ top: 16 })
            .alignItems(HorizontalAlign.Start)
          }

          // 订阅按钮
          Button(this.isLoading ? '处理中...' : (this.isPro ? '已订阅' : '立即订阅'))
            .width('100%')
            .height(50)
            .fontSize(16)
            .fontColor('#000000')
            .backgroundColor('#FFD700')
            .borderRadius(25)
            .enabled(!this.isPro && !this.isLoading && this.isIAPReady)
            .margin({ top: 24 })
            .onClick(() => {
              this.subscribe();
            })

          // 支付错误提示
          if (this.paymentError) {
            Text(this.paymentError)
              .fontSize(14)
              .fontColor('#FF3B30')
              .margin({ top: 12 })
          }

          // IAP环境不可用提示
          if (!this.isIAPReady && !this.isPro) {
            Text('支付服务暂不可用，请稍后重试')
              .fontSize(13)
              .fontColor('#FF9500')
              .margin({ top: 8 })
          }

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

          // 用户协议 - 可点击
          Row({ space: 4 }) {
            Text('订阅即表示同意')
              .fontSize(12)
              .fontColor('#999999')
            
            Text('《用户协议》')
              .fontSize(12)
              .fontColor('#007AFF')
              .decoration({ type: TextDecorationType.Underline })
              .onClick(() => {
                this.openUrl('https://v0-stev-yin-portfolio.vercel.app/jobpal/terms');
              })
            
            Text('和')
              .fontSize(12)
              .fontColor('#999999')
            
            Text('《隐私政策》')
              .fontSize(12)
              .fontColor('#007AFF')
              .decoration({ type: TextDecorationType.Underline })
              .onClick(() => {
                this.openUrl('https://v0-stev-yin-portfolio.vercel.app/jobpal/privacy');
              })
          }
          .margin({ top: 8, bottom: 40 })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 16 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F7F7F7')
    }
    .title('升级订阅')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  FeatureHeader() {
    Column() {
      // 皇冠图标
      Text('👑')
        .fontSize(50)
        .margin({ bottom: 12 })

      Text('升级至 JobPal Pro')
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor('#000000')

      Text('解锁全部功能，提升求职效率')
        .fontSize(15)
        .fontColor('#666666')
        .margin({ top: 8 })
    }
    .width('100%')
    .padding(24)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .margin({ bottom: 16 })
  }

  @Builder
  ComparisonTable() {
    Column() {
      Text('对比')
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor('#000000')
        .margin({ bottom: 16 })

      // 表头
      Row() {
        Text('功能对比')
          .fontSize(14)
          .fontColor('#666666')
          .layoutWeight(1)

        Text('免费版')
          .fontSize(14)
          .fontColor('#666666')
          .width(70)
          .textAlign(TextAlign.Center)

        Text('Pro版')
          .fontSize(14)
          .fontColor('#007AFF')
          .fontWeight(FontWeight.Medium)
          .width(70)
          .textAlign(TextAlign.Center)
      }
      .width('100%')
      .padding({ bottom: 12 })
      .border({ width: { bottom: 1 }, color: '#E5E5EA' })

      // 对比行
      ForEach([
        { feature: '求职记录数量', free: '最多3个', pro: '无限制' },
        { feature: '面试记录', free: '每职位2个', pro: '无限制' },
        { feature: '简历管理', free: '1个简历', pro: '无限制' },
        { feature: '数据同步', free: '不支持', pro: '支持' },
        { feature: 'AI求职助手 ✨', free: '每月15次', pro: '无限制' },
        { feature: 'AI智能解析 ✨', free: '不支持', pro: '无限制' }
      ], (item: ComparisonItem) => {
        Row() {
          Text(item.feature)
            .fontSize(15)
            .fontColor('#000000')
            .layoutWeight(1)

          Text(item.free)
            .fontSize(13)
            .fontColor('#8E8E93')
            .width(70)
            .textAlign(TextAlign.Center)

          Text(item.pro)
            .fontSize(13)
            .fontColor('#007AFF')
            .fontWeight(FontWeight.Medium)
            .width(70)
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .padding({ top: 14, bottom: 14 })
        .border({ width: { bottom: 1 }, color: '#F0F0F0' })
      })
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .margin({ bottom: 16 })
    .alignItems(HorizontalAlign.Start)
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
            Text('✅')
              .fontSize(14)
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

  async subscribe(): Promise<void> {
    this.isLoading = true;
    this.paymentError = '';

    try {
      // 使用华为IAP发起购买
      const result = await huaweiIAPService.purchase(this.selectedPlan);

      if (result.success) {
        this.isPro = true;
        this.paymentError = '';
      } else {
        this.paymentError = result.errorMessage || '购买失败，请重试';
      }
    } catch (error) {
      console.error('Subscribe error:', JSON.stringify(error));
      this.paymentError = '支付失败，请重试';
    } finally {
      this.isLoading = false;
    }
  }

  async restorePurchase(): Promise<void> {
    this.isLoading = true;
    this.paymentError = '';

    try {
      const restored = await huaweiIAPService.restorePurchases();
      if (restored) {
        this.isPro = true;
        this.paymentError = '';
      } else {
        this.paymentError = '未找到可恢复的购买记录';
      }
    } catch (error) {
      console.error('Restore purchase error:', JSON.stringify(error));
      this.paymentError = '恢复购买失败';
    } finally {
      this.isLoading = false;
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
      }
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

interface ComparisonItem {
  feature: string;
  free: string;
  pro: string;
}
