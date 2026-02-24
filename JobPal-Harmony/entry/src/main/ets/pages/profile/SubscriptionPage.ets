import { iap } from '@kit.IAPKit';
import { common } from '@kit.AbilityKit';
import { AppColors } from '../../constants/Colors';
import { dataManager } from '../../services/DataManager';
import { huaweiIAPService, SubscriptionProductType, PurchaseResult } from '../../services/HuaweiIAPService';
import { promptAction } from '@kit.ArkUI';

@Entry
@Component
struct SubscriptionPageEntry {
  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;

  @State isPro: boolean = false;
  @State selectedPlan: string = SubscriptionProductType.YEARLY;
  @State isLoading: boolean = false;
  @State paymentError: string = '';
  @State isIAPReady: boolean = false;

  private plans: SubscriptionPlan[] = [
    {
      id: SubscriptionProductType.MONTHLY,
      name: '月度会员',
      price: '¥28',
      originalPrice: '',
      period: '/月',
      discount: '',
      features: ['无限AI对话', '高级职位分析', 'JD智能解析', '简历匹配分析']
    },
    {
      id: SubscriptionProductType.QUARTERLY,
      name: '季度会员',
      price: '¥48',
      originalPrice: '¥84',
      period: '/季',
      discount: '6折',
      features: ['无限AI对话', '高级职位分析', 'JD智能解析', '简历匹配分析', '云端数据同步']
    },
    {
      id: SubscriptionProductType.YEARLY,
      name: '年度会员',
      price: '¥128',
      originalPrice: '¥336',
      period: '/年',
      discount: '4折',
      features: ['无限AI对话', '高级职位分析', 'JD智能解析', '简历匹配分析', '云端数据同步', '优先客服支持']
    },
    {
      id: SubscriptionProductType.LIFETIME,
      name: '终身会员',
      price: '¥398',
      originalPrice: '',
      period: '',
      discount: '买断',
      features: ['无限AI对话', '高级职位分析', 'JD智能解析', '简历匹配分析', '云端数据同步', '优先客服支持', '永久有效']
    }
  ];
  onThemeChange(): void {
    // 主题变化时自动刷新UI
  }


  aboutToAppear(): void {
    this.isPro = dataManager.isPro;
    this.initializeIAP();
  }

  async initializeIAP(): Promise<void> {
    try {
      // 1. 检查 IAP 环境
      this.isIAPReady = await huaweiIAPService.initialize();

      if (this.isIAPReady) {
        // 2. 查询商品信息（从 IAP 服务器获取真实价格）
        const products = await huaweiIAPService.queryProducts();
        // 用 IAP 返回的真实价格更新本地展示
        if (products.length > 0) {
          for (const plan of this.plans) {
            const iapProduct = products.find(p => p.productId === plan.id);
            if (iapProduct) {
              plan.price = iapProduct.price;
              plan.name = iapProduct.productName || plan.name;
            }
          }
        }

        // 3. 检查当前订阅状态（查询 IAP 服务器）
        const hasSubscription = await huaweiIAPService.queryCurrentSubscriptions();
        if (hasSubscription) {
          this.isPro = true;
        } else {
          // 4. 检查是否有终身会员
          const hasLifetime = await huaweiIAPService.queryPurchasedNonConsumables();
          if (hasLifetime) {
            this.isPro = true;
          }
        }

        // 5. 检查未完成的购买并补发货
        await huaweiIAPService.checkUnfinishedPurchases();
        this.isPro = dataManager.isPro;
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

          // IAP 环境提示
          if (!this.isIAPReady && !this.isPro) {
            Column() {
              Row({ space: 8 }) {
                Text('⚠️')
                  .fontSize(20)
                Text('支付环境未就绪')
                  .fontSize(15)
                  .fontColor(AppColors.TEXT_PRIMARY)
                  .fontWeight(FontWeight.Medium)
              }

              Text('请确认已登录华为账号且当前地区支持应用内支付')
                .fontSize(13)
                .fontColor(AppColors.TEXT_SECONDARY)
                .margin({ top: 8 })
            }
            .width('100%')
            .padding(16)
            .backgroundColor(AppColors.BACKGROUND_CARD)
            .borderRadius(16)
            .margin({ top: 16 })
            .alignItems(HorizontalAlign.Start)
          }

          // 订阅按钮
          Button(this.getSubscribeButtonText())
            .width('100%')
            .height(50)
            .fontSize(16)
            .fontColor('#FFFFFF')
            .backgroundColor(this.isPro ? '#AAAAAA' : '#FFD700')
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
            .fontColor(AppColors.TEXT_TERTIARY)
            .margin({ top: 12 })

          // 用户协议 - 可点击
          Row({ space: 4 }) {
            Text('订阅即表示同意')
              .fontSize(12)
              .fontColor(AppColors.TEXT_TERTIARY)
            
            Text('《用户协议》')
              .fontSize(12)
              .fontColor('#007AFF')
              .decoration({ type: TextDecorationType.Underline })
              .onClick(() => {
                this.openUrl('https://stevyin.com/jobpal/terms');
              })
            
            Text('和')
              .fontSize(12)
              .fontColor(AppColors.TEXT_TERTIARY)
            
            Text('《隐私政策》')
              .fontSize(12)
              .fontColor('#007AFF')
              .decoration({ type: TextDecorationType.Underline })
              .onClick(() => {
                this.openUrl('https://stevyin.com/jobpal/privacy');
              })
          }
          .margin({ top: 8, bottom: 40 })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 16 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppColors.BACKGROUND_SECONDARY)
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
        .fontColor(AppColors.TEXT_PRIMARY)

      Text('解锁全部功能，提升求职效率')
        .fontSize(15)
        .fontColor(AppColors.TEXT_SECONDARY)
        .margin({ top: 8 })
    }
    .width('100%')
    .padding(24)
    .backgroundColor(AppColors.BACKGROUND_CARD)
    .borderRadius(16)
    .margin({ bottom: 16 })
  }

  @Builder
  ComparisonTable() {
    Column() {
      Text('对比')
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(AppColors.TEXT_PRIMARY)
        .margin({ bottom: 16 })

      // 表头
      Row() {
        Text('功能对比')
          .fontSize(14)
          .fontColor(AppColors.TEXT_SECONDARY)
          .layoutWeight(1)

        Text('免费版')
          .fontSize(14)
          .fontColor(AppColors.TEXT_SECONDARY)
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
            .fontColor(AppColors.TEXT_PRIMARY)
            .layoutWeight(1)

          Text(item.free)
            .fontSize(13)
            .fontColor(AppColors.TEXT_SECONDARY)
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
    .backgroundColor(AppColors.BACKGROUND_CARD)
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
                .fontColor(AppColors.TEXT_PRIMARY)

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
                .fontColor(AppColors.TEXT_PRIMARY)

              Text(plan.period)
                .fontSize(14)
                .fontColor(AppColors.TEXT_SECONDARY)

              if (plan.originalPrice) {
                Text(plan.originalPrice)
                  .fontSize(14)
                  .fontColor(AppColors.TEXT_TERTIARY)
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

  getSubscribeButtonText(): string {
    if (this.isLoading) {
      return '购买中...';
    }
    if (this.isPro) {
      return '已订阅 ✓';
    }
    const plan = this.plans.find(p => p.id === this.selectedPlan);
    if (plan) {
      return `立即订阅 ${plan.price}${plan.period}`;
    }
    return '立即订阅';
  }

  async subscribe(): Promise<void> {
    if (this.isLoading || this.isPro) {
      return;
    }

    this.isLoading = true;
    this.paymentError = '';

    try {
      // 调用 IAP Kit 发起购买
      const result: PurchaseResult = await huaweiIAPService.purchase(this.selectedPlan);

      if (result.success) {
        this.isPro = true;
        this.paymentError = '';
        promptAction.showToast({ message: '购买成功，已解锁 Pro 功能！' });
      } else {
        // 用户取消不显示错误
        if (result.errorCode !== iap.IAPErrorCode.USER_CANCELED) {
          this.paymentError = result.errorMessage || '购买失败';
        }
      }
    } catch (error) {
      console.error('Subscribe error:', JSON.stringify(error));
      this.paymentError = '购买过程中出现错误';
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
        promptAction.showToast({ message: '恢复购买成功！' });
      } else {
        this.paymentError = '未找到可恢复的购买记录';
      }
    } catch (error) {
      console.error('Restore purchase error:', JSON.stringify(error));
      this.paymentError = '恢复购买失败，请稍后重试';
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
