// 华为 IAP 已移除，改用后端服务器处理订阅
import { dataManager } from './DataManager';

// 订阅产品类型
export enum SubscriptionProductType {
  MONTHLY = 'jobpal_monthly',      // 月度会员 ¥18
  QUARTERLY = 'jobpal_quarterly',  // 季度会员 ¥38
  YEARLY = 'jobpal_yearly',        // 年度会员 ¥128
  LIFETIME = 'jobpal_lifetime'     // 终身会员 ¥298
}

// 产品信息接口
export interface IAPProduct {
  productId: string;
  productName: string;
  price: string;
  priceValue: number;
  originalPrice: string;
  period: string;
  discount: string;
}

// 购买结果接口
export interface PurchaseResult {
  success: boolean;
  productId: string;
  purchaseToken?: string;
  errorCode?: number;
  errorMessage?: string;
}

// 订阅服务类（不使用华为 IAP）
export class HuaweiIAPService {
  private static instance: HuaweiIAPService;
  private _isEnvironmentReady: boolean = false;
  private _products: IAPProduct[] = [];

  // 预定义的产品列表（仅用于展示）
  private readonly productConfigs: IAPProduct[] = [
    {
      productId: SubscriptionProductType.MONTHLY,
      productName: '月度会员',
      price: '¥18',
      priceValue: 18,
      originalPrice: '',
      period: '/月',
      discount: ''
    },
    {
      productId: SubscriptionProductType.QUARTERLY,
      productName: '季度会员',
      price: '¥38',
      priceValue: 38,
      originalPrice: '¥54',
      period: '/季',
      discount: '7折'
    },
    {
      productId: SubscriptionProductType.YEARLY,
      productName: '年度会员',
      price: '¥128',
      priceValue: 128,
      originalPrice: '¥216',
      period: '/年',
      discount: '6折'
    },
    {
      productId: SubscriptionProductType.LIFETIME,
      productName: '终身会员',
      price: '¥298',
      priceValue: 298,
      originalPrice: '',
      period: '',
      discount: '买断'
    }
  ];

  private constructor() {}

  static getInstance(): HuaweiIAPService {
    if (!HuaweiIAPService.instance) {
      HuaweiIAPService.instance = new HuaweiIAPService();
    }
    return HuaweiIAPService.instance;
  }

  get isEnvironmentReady(): boolean {
    return this._isEnvironmentReady;
  }

  get products(): IAPProduct[] {
    return this._products.length > 0 ? this._products : this.productConfigs;
  }

  /**
   * 初始化服务（不再使用华为 IAP）
   */
  async initialize(): Promise<boolean> {
    this._isEnvironmentReady = true;
    console.info('Subscription: Service initialized (no IAP)');
    return true;
  }

  /**
   * 查询商品信息（返回本地配置）
   */
  async queryProducts(): Promise<IAPProduct[]> {
    this._products = this.productConfigs;
    console.info(`Subscription: Loaded ${this._products.length} products`);
    return this._products;
  }

  /**
   * 发起购买（不使用华为 IAP，提示用户通过其他方式购买）
   * @param productId 商品ID
   */
  async purchase(productId: string): Promise<PurchaseResult> {
    const product = this.productConfigs.find(p => p.productId === productId);
    if (!product) {
      return {
        success: false,
        productId,
        errorCode: -3,
        errorMessage: '商品不存在'
      };
    }

    // 不使用华为 IAP，返回提示信息
    return {
      success: false,
      productId,
      errorCode: -100,
      errorMessage: '请联系客服购买会员'
    };
  }

  /**
   * 检查未完成的购买（不使用华为 IAP）
   */
  async checkUnfinishedPurchases(): Promise<void> {
    console.info('Subscription: No IAP to check');
  }

  /**
   * 查询当前有效的订阅（从本地数据读取）
   */
  async queryCurrentSubscriptions(): Promise<boolean> {
    const isPro = dataManager.isPro;
    return isPro;
  }

  /**
   * 恢复购买（不使用华为 IAP）
   */
  async restorePurchases(): Promise<boolean> {
    return await this.queryCurrentSubscriptions();
  }
}

export const huaweiIAPService = HuaweiIAPService.getInstance();
