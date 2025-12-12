import { router } from '@kit.ArkUI';
import { dataManager } from '../../services/DataManager';
import { paymentService, PaymentMethod, PaymentOrder } from '../../services/PaymentService';

@Entry
@Component
struct SubscriptionPageEntry {
  @State isPro: boolean = false;
  @State selectedPlan: string = 'yearly';
  @State isLoading: boolean = false;
  @State selectedPaymentMethod: PaymentMethod = PaymentMethod.ALIPAY;
  @State showPaymentSheet: boolean = false;
  @State showPaymentWebView: boolean = false;
  @State paymentUrl: string = '';
  @State paymentError: string = '';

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

          // 功能对比表 - iOS风格
          this.ComparisonTable()

          // 订阅计划
          this.PlanSelector()

          // 支付方式选择
          if (!this.isPro) {
            this.PaymentMethodSelector()
          }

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

          // 支付错误提示
          if (this.paymentError) {
            Text(this.paymentError)
              .fontSize(14)
              .fontColor('#FF3B30')
              .margin({ top: 12 })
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
    .title('升级订阅')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
    .bindSheet($$this.showPaymentWebView, this.PaymentWebViewSheet(), {
      height: SheetSize.LARGE,
      showClose: true,
      onDisappear: () => {
        // 用户关闭支付页面，停止轮询
        paymentService.stopPolling();
      }
    })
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
        { feature: 'AI求职助手 ✨', free: '每月85次', pro: '无限制' },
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

  @Builder
  PaymentMethodSelector() {
    Column() {
      Text('选择支付方式')
        .fontSize(14)
        .fontColor('#666666')
        .margin({ bottom: 12 })

      Row({ space: 12 }) {
        // 支付宝
        Row() {
          Text('💳')
            .fontSize(20)
            .margin({ right: 8 })

          Text('支付宝')
            .fontSize(15)
            .fontColor('#000000')
        }
        .layoutWeight(1)
        .height(48)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.selectedPaymentMethod === PaymentMethod.ALIPAY ? '#E6F3FF' : '#F5F5F5')
        .borderRadius(8)
        .border({
          width: this.selectedPaymentMethod === PaymentMethod.ALIPAY ? 2 : 0,
          color: '#0088FF'
        })
        .onClick(() => {
          this.selectedPaymentMethod = PaymentMethod.ALIPAY;
        })

        // 微信支付
        Row() {
          Text('💲')
            .fontSize(20)
            .margin({ right: 8 })

          Text('微信支付')
            .fontSize(15)
            .fontColor('#000000')
        }
        .layoutWeight(1)
        .height(48)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.selectedPaymentMethod === PaymentMethod.WECHAT ? '#E8F5E9' : '#F5F5F5')
        .borderRadius(8)
        .border({
          width: this.selectedPaymentMethod === PaymentMethod.WECHAT ? 2 : 0,
          color: '#07C160'
        })
        .onClick(() => {
          this.selectedPaymentMethod = PaymentMethod.WECHAT;
        })
      }
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .margin({ top: 16 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  PaymentWebViewSheet() {
    Column() {
      Text('正在跳转支付页面...')
        .fontSize(16)
        .fontColor('#666666')
        .margin({ top: 40 })

      Text('支付完成后请返回此页面')
        .fontSize(14)
        .fontColor('#999999')
        .margin({ top: 12 })

      // 这里可以使用Web组件加载paymentUrl
      // Web({ src: this.paymentUrl, controller: new webview.WebviewController() })
      //   .width('100%')
      //   .layoutWeight(1)

      Text(this.paymentUrl)
        .fontSize(12)
        .fontColor('#CCCCCC')
        .margin({ top: 20 })
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      Button('我已完成支付')
        .width('100%')
        .height(50)
        .fontSize(16)
        .fontColor('#FFFFFF')
        .backgroundColor('#0088FF')
        .borderRadius(25)
        .margin({ top: 40 })
        .onClick(() => {
          // 手动检查支付状态
          this.checkPaymentStatus();
        })

      Button('取消支付')
        .width('100%')
        .height(50)
        .fontSize(16)
        .fontColor('#666666')
        .backgroundColor('#F5F5F5')
        .borderRadius(25)
        .margin({ top: 12, bottom: 40 })
        .onClick(() => {
          this.showPaymentWebView = false;
          paymentService.stopPolling();
        })
    }
    .width('100%')
    .padding({ left: 24, right: 24 })
  }

  @Builder
  PlanHeader() {
    Text('选择订阅计划')
      .fontSize(17)
      .fontWeight(FontWeight.Medium)
      .fontColor('#000000')
      .margin({ bottom: 16 })
  }

  async subscribe(): Promise<void> {
    this.isLoading = true;
    this.paymentError = '';

    try {
      // 创建支付订单
      const order = await paymentService.createOrder(this.selectedPlan, this.selectedPaymentMethod);

      if (order) {
        this.paymentUrl = order.paymentUrl;
        this.showPaymentWebView = true;

        // 开始轮询订单状态
        paymentService.startPollingOrderStatus(
          order.orderNo,
          () => {
            // 支付成功
            this.showPaymentWebView = false;
            this.isPro = true;
            this.isLoading = false;
          },
          () => {
            // 支付失败或超时
            this.showPaymentWebView = false;
            this.paymentError = '支付未完成，请重试';
            this.isLoading = false;
          }
        );
      } else {
        this.paymentError = '创建订单失败，请重试';
        this.isLoading = false;
      }
    } catch (error) {
      console.error('Subscribe error:', JSON.stringify(error));
      this.paymentError = '网络错误，请检查网络连接';
      this.isLoading = false;
    }
  }

  async checkPaymentStatus(): Promise<void> {
    const order = paymentService.currentOrder;
    if (!order) return;

    this.isLoading = true;

    try {
      const status = await paymentService.queryOrderStatus(order.orderNo);
      if (status === 'paid') {
        await dataManager.setIsPro(true);
        this.isPro = true;
        this.showPaymentWebView = false;
      } else {
        this.paymentError = '支付未完成，请完成支付后再试';
      }
    } catch (error) {
      this.paymentError = '查询支付状态失败';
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

interface ComparisonItem {
  feature: string;
  free: string;
  pro: string;
}
