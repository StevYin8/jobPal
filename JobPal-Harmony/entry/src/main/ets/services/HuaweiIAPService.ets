import { iap } from '@kit.IAPKit';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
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
  productType: iap.ProductType;
}

// 购买结果接口
export interface PurchaseResult {
  success: boolean;
  productId: string;
  purchaseToken?: string;
  errorCode?: number;
  errorMessage?: string;
}

// JWS解析后的订阅状态
interface SubscriptionStatusPayload {
  productId: string;
  purchaseToken: string;
  purchaseOrderId: string;
  productType: string;
  status: string;
}

// 华为IAP服务类
export class HuaweiIAPService {
  private static instance: HuaweiIAPService;
  private context: common.UIAbilityContext | null = null;
  private _isEnvironmentReady: boolean = false;
  private _products: IAPProduct[] = [];

  // 预定义的产品列表（需要在AGC后台配置对应的商品）
  private readonly productConfigs: IAPProduct[] = [
    {
      productId: SubscriptionProductType.MONTHLY,
      productName: '月度会员',
      price: '¥18',
      priceValue: 18,
      originalPrice: '',
      period: '/月',
      discount: '',
      productType: iap.ProductType.AUTORENEWABLE
    },
    {
      productId: SubscriptionProductType.QUARTERLY,
      productName: '季度会员',
      price: '¥38',
      priceValue: 38,
      originalPrice: '¥54',
      period: '/季',
      discount: '7折',
      productType: iap.ProductType.AUTORENEWABLE
    },
    {
      productId: SubscriptionProductType.YEARLY,
      productName: '年度会员',
      price: '¥128',
      priceValue: 128,
      originalPrice: '¥216',
      period: '/年',
      discount: '6折',
      productType: iap.ProductType.AUTORENEWABLE
    },
    {
      productId: SubscriptionProductType.LIFETIME,
      productName: '终身会员',
      price: '¥298',
      priceValue: 298,
      originalPrice: '',
      period: '',
      discount: '买断',
      productType: iap.ProductType.NONCONSUMABLE  // 终身会员使用非消耗型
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
   * 初始化IAP服务
   * @param context UIAbilityContext
   */
  async initialize(context: common.UIAbilityContext): Promise<boolean> {
    this.context = context;
    return await this.checkEnvironment();
  }

  /**
   * 检查IAP环境是否可用
   */
  async checkEnvironment(): Promise<boolean> {
    if (!this.context) {
      console.error('HuaweiIAP: Context not initialized');
      return false;
    }

    try {
      await iap.queryEnvironmentStatus(this.context);
      this._isEnvironmentReady = true;
      console.info('HuaweiIAP: Environment check passed');
      return true;
    } catch (err) {
      const error = err as BusinessError;
      console.error(`HuaweiIAP: Environment check failed, code: ${error.code}, message: ${error.message}`);
      this._isEnvironmentReady = false;
      return false;
    }
  }

  /**
   * 查询商品信息
   */
  async queryProducts(): Promise<IAPProduct[]> {
    if (!this.context || !this._isEnvironmentReady) {
      console.warn('HuaweiIAP: Environment not ready, using local config');
      return this.productConfigs;
    }

    try {
      // 查询订阅型商品
      const subscriptionParam: iap.QueryProductsParameter = {
        productType: iap.ProductType.AUTORENEWABLE,
        productIds: [
          SubscriptionProductType.MONTHLY,
          SubscriptionProductType.QUARTERLY,
          SubscriptionProductType.YEARLY
        ]
      };

      const subscriptionResult = await iap.queryProducts(this.context, subscriptionParam);
      
      // 查询非消耗型商品（终身会员）
      const nonConsumableParam: iap.QueryProductsParameter = {
        productType: iap.ProductType.NONCONSUMABLE,
        productIds: [SubscriptionProductType.LIFETIME]
      };

      const nonConsumableResult = await iap.queryProducts(this.context, nonConsumableParam);

      // 合并结果
      this._products = [];
      
      // 处理订阅型商品
      if (subscriptionResult.productList) {
        for (const product of subscriptionResult.productList) {
          const config = this.productConfigs.find(p => p.productId === product.productId);
          if (config) {
            this._products.push({
              ...config,
              price: product.price || config.price,
              productName: product.productName || config.productName
            });
          }
        }
      }

      // 处理非消耗型商品
      if (nonConsumableResult.productList) {
        for (const product of nonConsumableResult.productList) {
          const config = this.productConfigs.find(p => p.productId === product.productId);
          if (config) {
            this._products.push({
              ...config,
              price: product.price || config.price,
              productName: product.productName || config.productName
            });
          }
        }
      }

      // 如果没有从服务器获取到商品，使用本地配置
      if (this._products.length === 0) {
        this._products = this.productConfigs;
      }

      console.info(`HuaweiIAP: Loaded ${this._products.length} products`);
      return this._products;

    } catch (err) {
      const error = err as BusinessError;
      console.error(`HuaweiIAP: Query products failed, code: ${error.code}, message: ${error.message}`);
      return this.productConfigs;
    }
  }

  /**
   * 发起购买
   * @param productId 商品ID
   */
  async purchase(productId: string): Promise<PurchaseResult> {
    if (!this.context) {
      return {
        success: false,
        productId,
        errorCode: -1,
        errorMessage: 'Context not initialized'
      };
    }

    if (!this._isEnvironmentReady) {
      return {
        success: false,
        productId,
        errorCode: -2,
        errorMessage: 'IAP environment not ready'
      };
    }

    const product = this.productConfigs.find(p => p.productId === productId);
    if (!product) {
      return {
        success: false,
        productId,
        errorCode: -3,
        errorMessage: 'Product not found'
      };
    }

    try {
      const purchaseParam: iap.PurchaseParameter = {
        productType: product.productType,
        productId: productId
      };

      const result = await iap.createPurchase(this.context, purchaseParam);
      
      console.info('HuaweiIAP: Purchase success');
      
      // 处理购买成功
      await this.handlePurchaseSuccess(result, product);

      return {
        success: true,
        productId,
        purchaseToken: this.extractPurchaseToken(result)
      };

    } catch (err) {
      const error = err as BusinessError;
      console.error(`HuaweiIAP: Purchase failed, code: ${error.code}, message: ${error.message}`);

      // 检查是否是已购买的错误
      if (error.code === iap.IAPErrorCode.PRODUCT_OWNED) {
        // 用户已拥有该商品，检查漏单
        await this.checkUnfinishedPurchases();
        return {
          success: false,
          productId,
          errorCode: error.code,
          errorMessage: '您已拥有此商品'
        };
      }

      return {
        success: false,
        productId,
        errorCode: error.code,
        errorMessage: error.message || '购买失败'
      };
    }
  }

  /**
   * 处理购买成功
   */
  private async handlePurchaseSuccess(result: iap.CreatePurchaseResult, product: IAPProduct): Promise<void> {
    try {
      // 解析购买数据
      const purchaseData = JSON.parse(result.purchaseData);
      
      // 发放权益
      await dataManager.setIsPro(true);
      console.info('HuaweiIAP: Pro status granted');

      // 完成购买（确认发货）
      await this.finishPurchase(product.productType, purchaseData);

    } catch (err) {
      console.error('HuaweiIAP: Handle purchase success error:', JSON.stringify(err));
    }
  }

  /**
   * 完成购买（确认发货）
   */
  private async finishPurchase(productType: iap.ProductType, purchaseData: object): Promise<void> {
    if (!this.context) return;

    try {
      const data = purchaseData as Record<string, string>;
      const finishParam: iap.FinishPurchaseParameter = {
        productType: productType,
        purchaseToken: data.purchaseToken || '',
        purchaseOrderId: data.purchaseOrderId || ''
      };

      await iap.finishPurchase(this.context, finishParam);
      console.info('HuaweiIAP: Purchase finished');

    } catch (err) {
      const error = err as BusinessError;
      console.error(`HuaweiIAP: Finish purchase failed, code: ${error.code}, message: ${error.message}`);
    }
  }

  /**
   * 检查未完成的购买（漏单处理）
   */
  async checkUnfinishedPurchases(): Promise<void> {
    if (!this.context || !this._isEnvironmentReady) return;

    try {
      // 检查订阅型未完成订单
      const subscriptionQuery: iap.QueryPurchasesParameter = {
        productType: iap.ProductType.AUTORENEWABLE,
        queryType: iap.PurchaseQueryType.UNFINISHED
      };

      const subscriptionResult = await iap.queryPurchases(this.context, subscriptionQuery);
      
      if (subscriptionResult.purchaseDataList && subscriptionResult.purchaseDataList.length > 0) {
        console.info(`HuaweiIAP: Found ${subscriptionResult.purchaseDataList.length} unfinished subscription purchases`);
        for (const purchaseDataStr of subscriptionResult.purchaseDataList) {
          await this.processUnfinishedPurchase(purchaseDataStr, iap.ProductType.AUTORENEWABLE);
        }
      }

      // 检查非消耗型未完成订单
      const nonConsumableQuery: iap.QueryPurchasesParameter = {
        productType: iap.ProductType.NONCONSUMABLE,
        queryType: iap.PurchaseQueryType.UNFINISHED
      };

      const nonConsumableResult = await iap.queryPurchases(this.context, nonConsumableQuery);
      
      if (nonConsumableResult.purchaseDataList && nonConsumableResult.purchaseDataList.length > 0) {
        console.info(`HuaweiIAP: Found ${nonConsumableResult.purchaseDataList.length} unfinished non-consumable purchases`);
        for (const purchaseDataStr of nonConsumableResult.purchaseDataList) {
          await this.processUnfinishedPurchase(purchaseDataStr, iap.ProductType.NONCONSUMABLE);
        }
      }

    } catch (err) {
      const error = err as BusinessError;
      console.error(`HuaweiIAP: Check unfinished purchases failed, code: ${error.code}, message: ${error.message}`);
    }
  }

  /**
   * 处理未完成的购买
   */
  private async processUnfinishedPurchase(purchaseDataStr: string, productType: iap.ProductType): Promise<void> {
    try {
      const purchaseData = JSON.parse(purchaseDataStr);
      
      // 发放权益
      await dataManager.setIsPro(true);
      console.info('HuaweiIAP: Pro status granted for unfinished purchase');

      // 完成购买
      await this.finishPurchase(productType, purchaseData);

    } catch (err) {
      console.error('HuaweiIAP: Process unfinished purchase error:', JSON.stringify(err));
    }
  }

  /**
   * 查询当前有效的订阅
   */
  async queryCurrentSubscriptions(): Promise<boolean> {
    if (!this.context || !this._isEnvironmentReady) return false;

    try {
      // 查询订阅型当前权益
      const subscriptionQuery: iap.QueryPurchasesParameter = {
        productType: iap.ProductType.AUTORENEWABLE,
        queryType: iap.PurchaseQueryType.CURRENT_ENTITLEMENT
      };

      const subscriptionResult = await iap.queryPurchases(this.context, subscriptionQuery);
      
      if (subscriptionResult.purchaseDataList && subscriptionResult.purchaseDataList.length > 0) {
        console.info('HuaweiIAP: User has active subscription');
        await dataManager.setIsPro(true);
        return true;
      }

      // 查询非消耗型当前权益（终身会员）
      const nonConsumableQuery: iap.QueryPurchasesParameter = {
        productType: iap.ProductType.NONCONSUMABLE,
        queryType: iap.PurchaseQueryType.CURRENT_ENTITLEMENT
      };

      const nonConsumableResult = await iap.queryPurchases(this.context, nonConsumableQuery);
      
      if (nonConsumableResult.purchaseDataList && nonConsumableResult.purchaseDataList.length > 0) {
        console.info('HuaweiIAP: User has lifetime membership');
        await dataManager.setIsPro(true);
        return true;
      }

      return false;

    } catch (err) {
      const error = err as BusinessError;
      console.error(`HuaweiIAP: Query current subscriptions failed, code: ${error.code}, message: ${error.message}`);
      return false;
    }
  }

  /**
   * 恢复购买
   */
  async restorePurchases(): Promise<boolean> {
    // 先检查未完成的购买
    await this.checkUnfinishedPurchases();
    
    // 再检查当前有效的订阅
    return await this.queryCurrentSubscriptions();
  }

  /**
   * 提取购买令牌
   */
  private extractPurchaseToken(result: iap.CreatePurchaseResult): string {
    try {
      const purchaseData = JSON.parse(result.purchaseData);
      return purchaseData.purchaseToken || '';
    } catch {
      return '';
    }
  }
}

export const huaweiIAPService = HuaweiIAPService.getInstance();
