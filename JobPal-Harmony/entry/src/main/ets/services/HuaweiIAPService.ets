import { iap } from '@kit.IAPKit';
import { http } from '@kit.NetworkKit';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { JWTUtil } from '../utils/JWTUtil';
import { dataManager } from './DataManager';
import { authService } from './AuthService';

// ==================== 商品 ID 常量 ====================
// 需要在华为 AppGallery Connect 后台配置对应的商品

/** 订阅产品类型（商品ID） */
export enum SubscriptionProductType {
  /** 月度会员 - 自动续期订阅 */
  MONTHLY = 'com.jobpal.monthly.pro',
  /** 季度会员 - 自动续期订阅 */
  QUARTERLY = 'com.jobpal.quarterly.pro',
  /** 年度会员 - 自动续期订阅 */
  YEARLY = 'com.jobpal.yearly.pro',
  /** 终身会员 - 非消耗型商品（一次购买永久拥有） */
  LIFETIME = 'com.jobpal.new.lifetime.pro'
}

// ==================== IAP 数据模型 ====================

/** 商品信息接口 */
export interface IAPProduct {
  productId: string;
  productName: string;
  /** 格式化后的价格字符串，如 "¥28.00" */
  price: string;
  /** 价格数值（分） */
  priceValue: number;
  /** 原价（用于展示折扣） */
  originalPrice: string;
  /** 周期描述，如 "/月" */
  period: string;
  /** 折扣标签，如 "7折" */
  discount: string;
  /** IAP 商品类型 */
  productType: number;
}

/** 购买结果接口 */
export interface PurchaseResult {
  success: boolean;
  productId: string;
  purchaseToken?: string;
  purchaseOrderId?: string;
  errorCode?: number;
  errorMessage?: string;
}

/** IAP SubGroupStatusPayload 中的订阅状态 */
interface SubscriptionStatusInfo {
  /** 订阅状态: 1-生效中 */
  status: number;
  /** 最近一次购买订单信息 */
  lastPurchaseOrder: PurchaseOrderInfo;
}

/** SubGroupStatusPayload */
interface SubGroupStatusPayload {
  lastSubscriptionStatus: SubscriptionStatusInfo;
}

/** 购买订单信息 */
interface PurchaseOrderInfo {
  productType: number;
  purchaseToken: string;
  purchaseOrderId: string;
  productId: string;
}

/** IAP createPurchase 返回的 purchaseData 结构 */
interface IAPPurchaseData {
  /** 订阅商品的订阅状态 JWS */
  jwsSubscriptionStatus?: string;
  /** 消耗型/非消耗型商品的购买订单 JWS */
  jwsPurchaseOrder?: string;
}

// ==================== 本地兜底产品配置 ====================

const LOCAL_PRODUCT_CONFIGS: IAPProduct[] = [
  {
    productId: SubscriptionProductType.MONTHLY,
    productName: '月度会员',
    price: '¥28',
    priceValue: 2800,
    originalPrice: '',
    period: '/月',
    discount: '',
    productType: 2 // AUTORENEWABLE
  },
  {
    productId: SubscriptionProductType.QUARTERLY,
    productName: '季度会员',
    price: '¥48',
    priceValue: 4800,
    originalPrice: '¥84',
    period: '/季',
    discount: '6折',
    productType: 2 // AUTORENEWABLE
  },
  {
    productId: SubscriptionProductType.YEARLY,
    productName: '年度会员',
    price: '¥128',
    priceValue: 12800,
    originalPrice: '¥336',
    period: '/年',
    discount: '4折',
    productType: 2 // AUTORENEWABLE
  },
  {
    productId: SubscriptionProductType.LIFETIME,
    productName: '终身会员',
    price: '¥398',
    priceValue: 39800,
    originalPrice: '',
    period: '',
    discount: '买断',
    productType: 1 // NONCONSUMABLE
  }
];

// ==================== 服务端同步类型 ====================

/** 用于服务端同步的交易信息 */
interface SyncTransaction {
  productId: string;
  purchaseToken?: string;
  purchaseOrderId?: string;
  productType: number;
  isActive: boolean;
}

/** 同步请求体中的单条交易（snake_case，用于 JSON 序列化） */
interface SyncTransactionBody {
  product_id: string;
  purchase_token: string;
  purchase_order_id: string;
  product_type: number;
  is_active: boolean;
}

/** 同步请求体 */
interface SyncRequestBody {
  transactions: SyncTransactionBody[];
}

/** 服务端同步响应 */
interface SyncPurchaseResponse {
  success: boolean;
  message: string;
  is_pro: boolean;
  pro_type: string | null;
  pro_expire_at: string | null;
  synced_transactions: number;
}

// ==================== IAP 服务类 ====================

/**
 * 华为 IAP 服务
 * 封装 IAP Kit 的所有操作：环境检查、商品查询、购买、确认发货、订阅状态查询等
 */
export class HuaweiIAPService {
  private static instance: HuaweiIAPService;
  private _isEnvironmentReady: boolean = false;
  private _products: IAPProduct[] = [];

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
    return this._products.length > 0 ? this._products : LOCAL_PRODUCT_CONFIGS;
  }

  // ==================== 1. 环境检查 ====================

  /**
   * 初始化 IAP 环境
   * 检查当前华为账号所在服务地是否支持应用内支付
   * @param context UIAbilityContext
   */
  async initialize(context?: common.UIAbilityContext): Promise<boolean> {
    try {
      const ctx = context ?? (getContext() as common.UIAbilityContext);
      await iap.queryEnvironmentStatus(ctx);
      this._isEnvironmentReady = true;
      console.info('IAP: Environment check passed');
      return true;
    } catch (err) {
      const error = err as BusinessError;
      console.error(`IAP: Environment check failed. Code: ${error.code}, Message: ${error.message}`);
      this._isEnvironmentReady = false;
      return false;
    }
  }

  // ==================== 2. 查询商品信息 ====================

  /**
   * 查询所有商品信息（自动续期订阅 + 非消耗型）
   * 需传入已在 AppGallery Connect 配置的商品 ID
   */
  async queryProducts(context?: common.UIAbilityContext): Promise<IAPProduct[]> {
    const ctx = context ?? (getContext() as common.UIAbilityContext);
    const allProducts: IAPProduct[] = [];

    // 查询自动续期订阅商品（月度、季度、年度）
    try {
      const subscriptionParam: iap.QueryProductsParameter = {
        productType: iap.ProductType.AUTORENEWABLE,
        productIds: [
          SubscriptionProductType.MONTHLY,
          SubscriptionProductType.QUARTERLY,
          SubscriptionProductType.YEARLY
        ]
      };

      const products: iap.Product[] = await iap.queryProducts(ctx, subscriptionParam);
      if (products && products.length > 0) {
        for (let i = 0; i < products.length; i++) {
          const info: iap.Product = products[i];
          const localConfig = LOCAL_PRODUCT_CONFIGS.find(p => p.productId === info.id);
          const product: IAPProduct = {
            productId: info.id,
            productName: info.name || localConfig?.productName || '',
            price: info.localPrice || localConfig?.price || '',
            priceValue: info.microPrice ? info.microPrice / 10000 : (localConfig?.priceValue ?? 0),
            originalPrice: localConfig?.originalPrice ?? '',
            period: localConfig?.period ?? '',
            discount: localConfig?.discount ?? '',
            productType: iap.ProductType.AUTORENEWABLE
          };
          allProducts.push(product);
        }
      }
      console.info(`IAP: Queried ${allProducts.length} subscription products`);
    } catch (err) {
      const error = err as BusinessError;
      console.error(`IAP: Query subscription products failed. Code: ${error.code}, Message: ${error.message}`);
    }

    // 查询非消耗型商品（终身会员）
    try {
      const nonConsumableParam: iap.QueryProductsParameter = {
        productType: iap.ProductType.NONCONSUMABLE,
        productIds: [SubscriptionProductType.LIFETIME]
      };

      const ncProducts: iap.Product[] = await iap.queryProducts(ctx, nonConsumableParam);
      if (ncProducts && ncProducts.length > 0) {
        for (let i = 0; i < ncProducts.length; i++) {
          const info: iap.Product = ncProducts[i];
          const localConfig = LOCAL_PRODUCT_CONFIGS.find(p => p.productId === info.id);
          const product: IAPProduct = {
            productId: info.id,
            productName: info.name || localConfig?.productName || '',
            price: info.localPrice || localConfig?.price || '',
            priceValue: info.microPrice ? info.microPrice / 10000 : (localConfig?.priceValue ?? 0),
            originalPrice: localConfig?.originalPrice ?? '',
            period: localConfig?.period ?? '',
            discount: localConfig?.discount ?? '',
            productType: iap.ProductType.NONCONSUMABLE
          };
          allProducts.push(product);
        }
      }
      console.info(`IAP: Queried non-consumable products, total: ${allProducts.length}`);
    } catch (err) {
      const error = err as BusinessError;
      console.error(`IAP: Query non-consumable products failed. Code: ${error.code}, Message: ${error.message}`);
    }

    // 如果 IAP 查询全部失败，使用本地配置兜底
    if (allProducts.length === 0) {
      console.warn('IAP: Using local product configs as fallback');
      this._products = LOCAL_PRODUCT_CONFIGS;
    } else {
      this._products = allProducts;
    }

    return this._products;
  }

  // ==================== 3. 发起购买 ====================

  /**
   * 发起购买自动续期订阅商品（月度/季度/年度）
   * @param productId 商品 ID
   */
  async purchaseSubscription(productId: string, context?: common.UIAbilityContext): Promise<PurchaseResult> {
    const ctx = context ?? (getContext() as common.UIAbilityContext);

    try {
      const purchaseParam: iap.PurchaseParameter = {
        productId: productId,
        productType: iap.ProductType.AUTORENEWABLE
      };

      const result = await iap.createPurchase(ctx, purchaseParam);
      console.info('IAP: Subscription purchase succeeded');

      // 解析 purchaseData
      const purchaseData: IAPPurchaseData = JSON.parse(result.purchaseData);
      const jwsSubscriptionStatus = purchaseData.jwsSubscriptionStatus;

      if (!jwsSubscriptionStatus) {
        console.error('IAP: Missing jwsSubscriptionStatus in purchase result');
        return {
          success: false,
          productId,
          errorCode: -10,
          errorMessage: '购买数据异常'
        };
      }

      // 解码 JWS 获取订阅状态
      const subscriptionStatus = JWTUtil.decodeJwtObj(jwsSubscriptionStatus);
      if (!subscriptionStatus) {
        return {
          success: false,
          productId,
          errorCode: -11,
          errorMessage: '订阅状态解析失败'
        };
      }

      const subGroupStatus: SubGroupStatusPayload = JSON.parse(subscriptionStatus);
      const lastStatus = subGroupStatus.lastSubscriptionStatus;

      // 检查订阅是否生效中（status === 1）
      if (lastStatus && lastStatus.status === 1) {
        // 确认发货
        await this.finishPurchase(
          lastStatus.lastPurchaseOrder.productType,
          lastStatus.lastPurchaseOrder.purchaseToken,
          lastStatus.lastPurchaseOrder.purchaseOrderId,
          ctx
        );

        // 更新本地 Pro 状态
        await dataManager.setIsPro(true);

        // 同步到服务端
        await this.syncPurchaseToServer({
          productId,
          purchaseToken: lastStatus.lastPurchaseOrder.purchaseToken,
          purchaseOrderId: lastStatus.lastPurchaseOrder.purchaseOrderId,
          productType: iap.ProductType.AUTORENEWABLE,
          isActive: true
        });

        return {
          success: true,
          productId,
          purchaseToken: lastStatus.lastPurchaseOrder.purchaseToken,
          purchaseOrderId: lastStatus.lastPurchaseOrder.purchaseOrderId
        };
      }

      return {
        success: false,
        productId,
        errorCode: -12,
        errorMessage: '订阅未生效'
      };

    } catch (err) {
      const error = err as BusinessError;
      console.error(`IAP: Subscription purchase failed. Code: ${error.code}, Message: ${error.message}`);

      // 处理特殊错误码
      if (error.code === iap.IAPErrorCode.PRODUCT_OWNED ||
          error.code === iap.IAPErrorCode.SYSTEM_ERROR) {
        // 检查是否需要补发货
        await this.checkAndDeliverPendingSubscriptions(ctx);
      }

      return {
        success: false,
        productId,
        errorCode: error.code,
        errorMessage: this.getErrorMessage(error.code)
      };
    }
  }

  /**
   * 发起购买非消耗型商品（终身会员）
   * @param productId 商品 ID
   */
  async purchaseNonConsumable(productId: string, context?: common.UIAbilityContext): Promise<PurchaseResult> {
    const ctx = context ?? (getContext() as common.UIAbilityContext);

    try {
      const purchaseParam: iap.PurchaseParameter = {
        productId: productId,
        productType: iap.ProductType.NONCONSUMABLE
      };

      const result = await iap.createPurchase(ctx, purchaseParam);
      console.info('IAP: Non-consumable purchase succeeded');

      // 解析 purchaseData
      const purchaseData: IAPPurchaseData = JSON.parse(result.purchaseData);
      const jwsPurchaseOrder = purchaseData.jwsPurchaseOrder;

      if (!jwsPurchaseOrder) {
        return {
          success: false,
          productId,
          errorCode: -10,
          errorMessage: '购买数据异常'
        };
      }

      // 解码 JWS 获取购买订单信息
      const orderPayload: PurchaseOrderInfo | null =
        JWTUtil.decodeJwtPayload<PurchaseOrderInfo>(jwsPurchaseOrder);

      if (!orderPayload) {
        return {
          success: false,
          productId,
          errorCode: -11,
          errorMessage: '订单数据解析失败'
        };
      }

      // 确认发货
      await this.finishPurchase(
        orderPayload.productType,
        orderPayload.purchaseToken,
        orderPayload.purchaseOrderId,
        ctx
      );

      // 更新本地 Pro 状态
      await dataManager.setIsPro(true);

      // 同步到服务端
      await this.syncPurchaseToServer({
        productId,
        purchaseToken: orderPayload.purchaseToken,
        purchaseOrderId: orderPayload.purchaseOrderId,
        productType: iap.ProductType.NONCONSUMABLE,
        isActive: true
      });

      return {
        success: true,
        productId,
        purchaseToken: orderPayload.purchaseToken,
        purchaseOrderId: orderPayload.purchaseOrderId
      };

    } catch (err) {
      const error = err as BusinessError;
      console.error(`IAP: Non-consumable purchase failed. Code: ${error.code}, Message: ${error.message}`);

      // 处理特殊错误码
      if (error.code === iap.IAPErrorCode.PRODUCT_OWNED) {
        // 用户已拥有该商品，直接标记 Pro
        await dataManager.setIsPro(true);
        // 同步到服务端
        await this.syncPurchaseToServer({
          productId,
          productType: iap.ProductType.NONCONSUMABLE,
          isActive: true
        });
        return {
          success: true,
          productId,
          errorMessage: '您已拥有终身会员'
        };
      }

      if (error.code === iap.IAPErrorCode.SYSTEM_ERROR) {
        // 系统错误，检查是否需要补发货
        await this.checkAndDeliverPendingNonConsumables(ctx);
      }

      return {
        success: false,
        productId,
        errorCode: error.code,
        errorMessage: this.getErrorMessage(error.code)
      };
    }
  }

  /**
   * 统一购买入口：根据商品 ID 自动选择购买方式
   * @param productId 商品 ID
   */
  async purchase(productId: string, context?: common.UIAbilityContext): Promise<PurchaseResult> {
    if (productId === SubscriptionProductType.LIFETIME) {
      return await this.purchaseNonConsumable(productId, context);
    } else {
      return await this.purchaseSubscription(productId, context);
    }
  }

  // ==================== 4. 确认发货 ====================

  /**
   * 确认发货，通知 IAP 服务器更新商品发货状态
   */
  private async finishPurchase(
    productType: number,
    purchaseToken: string,
    purchaseOrderId: string,
    context?: common.UIAbilityContext
  ): Promise<void> {
    const ctx = context ?? (getContext() as common.UIAbilityContext);

    try {
      const finishParam: iap.FinishPurchaseParameter = {
        productType: productType,
        purchaseToken: purchaseToken,
        purchaseOrderId: purchaseOrderId
      };

      await iap.finishPurchase(ctx, finishParam);
      console.info(`IAP: Finish purchase succeeded. OrderId: ${purchaseOrderId}`);
    } catch (err) {
      const error = err as BusinessError;
      console.error(`IAP: Finish purchase failed. Code: ${error.code}, Message: ${error.message}`);
    }
  }

  // ==================== 5. 查询订阅状态 ====================

  /**
   * 查询当前有效的自动续期订阅
   * @returns 是否有有效订阅
   */
  async queryCurrentSubscriptions(context?: common.UIAbilityContext): Promise<boolean> {
    const ctx = context ?? (getContext() as common.UIAbilityContext);

    try {
      const queryParam: iap.QueryPurchasesParameter = {
        productType: iap.ProductType.AUTORENEWABLE
      };

      const result = await iap.queryPurchases(ctx, queryParam);

      if (result.purchaseDataList && result.purchaseDataList.length > 0) {
        for (let i = 0; i < result.purchaseDataList.length; i++) {
          const purchaseDataStr: string = result.purchaseDataList[i] as string;
          const purchaseData: IAPPurchaseData = JSON.parse(purchaseDataStr);
          if (purchaseData.jwsSubscriptionStatus) {
            const statusStr = JWTUtil.decodeJwtObj(purchaseData.jwsSubscriptionStatus);
            if (statusStr) {
              const subGroupStatus: SubGroupStatusPayload = JSON.parse(statusStr);
              if (subGroupStatus.lastSubscriptionStatus &&
                  subGroupStatus.lastSubscriptionStatus.status === 1) {
                console.info('IAP: Found active subscription');
                await dataManager.setIsPro(true);
                return true;
              }
            }
          }
        }
      }

      console.info('IAP: No active subscription found');
      return false;
    } catch (err) {
      const error = err as BusinessError;
      console.error(`IAP: Query subscriptions failed. Code: ${error.code}, Message: ${error.message}`);
      // 兜底：使用本地存储的状态
      return dataManager.isPro;
    }
  }

  /**
   * 查询已购买的非消耗型商品（终身会员）
   * @returns 是否已购买终身会员
   */
  async queryPurchasedNonConsumables(context?: common.UIAbilityContext): Promise<boolean> {
    const ctx = context ?? (getContext() as common.UIAbilityContext);

    try {
      const queryParam: iap.QueryPurchasesParameter = {
        productType: iap.ProductType.NONCONSUMABLE
      };

      const result = await iap.queryPurchases(ctx, queryParam);

      if (result.purchaseDataList && result.purchaseDataList.length > 0) {
        for (const purchaseDataStr of result.purchaseDataList) {
          const purchaseData: IAPPurchaseData = JSON.parse(purchaseDataStr);
          if (purchaseData.jwsPurchaseOrder) {
            const orderPayload: PurchaseOrderInfo | null =
              JWTUtil.decodeJwtPayload<PurchaseOrderInfo>(purchaseData.jwsPurchaseOrder);
            if (orderPayload && orderPayload.productId === SubscriptionProductType.LIFETIME) {
              console.info('IAP: Found lifetime purchase');
              await dataManager.setIsPro(true);
              return true;
            }
          }
        }
      }

      console.info('IAP: No lifetime purchase found');
      return false;
    } catch (err) {
      const error = err as BusinessError;
      console.error(`IAP: Query non-consumable purchases failed. Code: ${error.code}, Message: ${error.message}`);
      return false;
    }
  }

  // ==================== 6. 恢复购买 / 补发货 ====================

  /**
   * 恢复购买：查询所有有效的订阅和非消耗型商品
   * @returns 是否恢复了购买（用户是 Pro）
   */
  async restorePurchases(context?: common.UIAbilityContext): Promise<boolean> {
    const ctx = context ?? (getContext() as common.UIAbilityContext);

    // 收集所有恢复的交易用于同步
    const restoredTransactions: SyncTransaction[] = [];

    // 检查自动续期订阅
    const hasSubscription = await this.queryCurrentSubscriptionsWithSync(ctx, restoredTransactions);

    // 检查非消耗型商品（终身会员）
    const hasLifetime = await this.queryPurchasedNonConsumablesWithSync(ctx, restoredTransactions);

    // 同步所有恢复的交易到服务端
    if (restoredTransactions.length > 0) {
      await this.syncPurchaseToServer(...restoredTransactions);
    }

    return hasSubscription || hasLifetime;
  }

  /**
   * 查询当前订阅并收集交易信息
   */
  private async queryCurrentSubscriptionsWithSync(
    ctx: common.UIAbilityContext,
    transactions: SyncTransaction[]
  ): Promise<boolean> {
    try {
      const queryParam: iap.QueryPurchasesParameter = {
        productType: iap.ProductType.AUTORENEWABLE
      };

      const result = await iap.queryPurchases(ctx, queryParam);

      if (result.purchaseDataList && result.purchaseDataList.length > 0) {
        for (let i = 0; i < result.purchaseDataList.length; i++) {
          const purchaseDataStr: string = result.purchaseDataList[i] as string;
          const purchaseData: IAPPurchaseData = JSON.parse(purchaseDataStr);
          if (purchaseData.jwsSubscriptionStatus) {
            const statusStr = JWTUtil.decodeJwtObj(purchaseData.jwsSubscriptionStatus);
            if (statusStr) {
              const subGroupStatus: SubGroupStatusPayload = JSON.parse(statusStr);
              if (subGroupStatus.lastSubscriptionStatus &&
                  subGroupStatus.lastSubscriptionStatus.status === 1) {
                const lastOrder = subGroupStatus.lastSubscriptionStatus.lastPurchaseOrder;
                await dataManager.setIsPro(true);
                transactions.push({
                  productId: lastOrder.productId,
                  purchaseToken: lastOrder.purchaseToken,
                  purchaseOrderId: lastOrder.purchaseOrderId,
                  productType: iap.ProductType.AUTORENEWABLE,
                  isActive: true
                });
                return true;
              }
            }
          }
        }
      }
      return false;
    } catch (err) {
      const error = err as BusinessError;
      console.error(`IAP: Query subscriptions for sync failed. Code: ${error.code}`);
      return dataManager.isPro;
    }
  }

  /**
   * 查询已购买的非消耗型商品并收集交易信息
   */
  private async queryPurchasedNonConsumablesWithSync(
    ctx: common.UIAbilityContext,
    transactions: SyncTransaction[]
  ): Promise<boolean> {
    try {
      const queryParam: iap.QueryPurchasesParameter = {
        productType: iap.ProductType.NONCONSUMABLE
      };

      const result = await iap.queryPurchases(ctx, queryParam);

      if (result.purchaseDataList && result.purchaseDataList.length > 0) {
        for (const purchaseDataStr of result.purchaseDataList) {
          const purchaseData: IAPPurchaseData = JSON.parse(purchaseDataStr);
          if (purchaseData.jwsPurchaseOrder) {
            const orderPayload: PurchaseOrderInfo | null =
              JWTUtil.decodeJwtPayload<PurchaseOrderInfo>(purchaseData.jwsPurchaseOrder);
            if (orderPayload && orderPayload.productId === SubscriptionProductType.LIFETIME) {
              await dataManager.setIsPro(true);
              transactions.push({
                productId: orderPayload.productId,
                purchaseToken: orderPayload.purchaseToken,
                purchaseOrderId: orderPayload.purchaseOrderId,
                productType: iap.ProductType.NONCONSUMABLE,
                isActive: true
              });
              return true;
            }
          }
        }
      }
      return false;
    } catch (err) {
      const error = err as BusinessError;
      console.error(`IAP: Query non-consumables for sync failed. Code: ${error.code}`);
      return false;
    }
  }

  /**
   * 检查未完成的订阅购买并补发货
   */
  async checkAndDeliverPendingSubscriptions(context?: common.UIAbilityContext): Promise<void> {
    const ctx = context ?? (getContext() as common.UIAbilityContext);

    try {
      const queryParam: iap.QueryPurchasesParameter = {
        productType: iap.ProductType.AUTORENEWABLE
      };

      const result = await iap.queryPurchases(ctx, queryParam);

      if (result.purchaseDataList && result.purchaseDataList.length > 0) {
        for (let i = 0; i < result.purchaseDataList.length; i++) {
          const purchaseDataStr: string = result.purchaseDataList[i] as string;
          const purchaseData: IAPPurchaseData = JSON.parse(purchaseDataStr);
          if (purchaseData.jwsSubscriptionStatus) {
            const statusStr = JWTUtil.decodeJwtObj(purchaseData.jwsSubscriptionStatus);
            if (statusStr) {
              const subGroupStatus: SubGroupStatusPayload = JSON.parse(statusStr);
              const lastStatus = subGroupStatus.lastSubscriptionStatus;
              if (lastStatus && lastStatus.status === 1 && lastStatus.lastPurchaseOrder) {
                // 补发货
                await this.finishPurchase(
                  lastStatus.lastPurchaseOrder.productType,
                  lastStatus.lastPurchaseOrder.purchaseToken,
                  lastStatus.lastPurchaseOrder.purchaseOrderId,
                  ctx
                );
                await dataManager.setIsPro(true);
                console.info('IAP: Delivered pending subscription');
              }
            }
          }
        }
      }
    } catch (err) {
      const error = err as BusinessError;
      console.error(`IAP: Check pending subscriptions failed. Code: ${error.code}, Message: ${error.message}`);
    }
  }

  /**
   * 检查未完成的非消耗型购买并补发货
   */
  async checkAndDeliverPendingNonConsumables(context?: common.UIAbilityContext): Promise<void> {
    const ctx = context ?? (getContext() as common.UIAbilityContext);

    try {
      const queryParam: iap.QueryPurchasesParameter = {
        productType: iap.ProductType.NONCONSUMABLE
      };

      const result = await iap.queryPurchases(ctx, queryParam);

      if (result.purchaseDataList && result.purchaseDataList.length > 0) {
        for (const purchaseDataStr of result.purchaseDataList) {
          const purchaseData: IAPPurchaseData = JSON.parse(purchaseDataStr);
          if (purchaseData.jwsPurchaseOrder) {
            const orderPayload: PurchaseOrderInfo | null =
              JWTUtil.decodeJwtPayload<PurchaseOrderInfo>(purchaseData.jwsPurchaseOrder);
            if (orderPayload) {
              await this.finishPurchase(
                orderPayload.productType,
                orderPayload.purchaseToken,
                orderPayload.purchaseOrderId,
                ctx
              );
              await dataManager.setIsPro(true);
              console.info('IAP: Delivered pending non-consumable');
            }
          }
        }
      }
    } catch (err) {
      const error = err as BusinessError;
      console.error(`IAP: Check pending non-consumables failed. Code: ${error.code}, Message: ${error.message}`);
    }
  }

  /**
   * 启动时检查所有未完成的购买
   */
  async checkUnfinishedPurchases(context?: common.UIAbilityContext): Promise<void> {
    const ctx = context ?? (getContext() as common.UIAbilityContext);
    await this.checkAndDeliverPendingSubscriptions(ctx);
    await this.checkAndDeliverPendingNonConsumables(ctx);
  }

  // ==================== 7. 服务端同步 ====================

  /**
   * 同步购买信息到服务端
   * @param transactions 一个或多个交易信息
   */
  async syncPurchaseToServer(...transactions: SyncTransaction[]): Promise<void> {
    if (transactions.length === 0) {
      return;
    }

    try {
      const httpRequest = http.createHttp();
      const API_BASE = 'http://120.55.96.42:8000/api';

      const txBodies: SyncTransactionBody[] = transactions.map((tx): SyncTransactionBody => {
        const txBody: SyncTransactionBody = {
          product_id: tx.productId,
          purchase_token: tx.purchaseToken ?? '',
          purchase_order_id: tx.purchaseOrderId ?? '',
          product_type: tx.productType,
          is_active: tx.isActive
        };
        return txBody;
      });
      const requestBody: SyncRequestBody = {
        transactions: txBodies
      };
      const body: string = JSON.stringify(requestBody);

      const response = await httpRequest.request(
        `${API_BASE}/payment/huawei/sync-purchase`,
        {
          method: http.RequestMethod.POST,
          header: authService.getAuthHeaders(),
          extraData: body,
          connectTimeout: 15000,
          readTimeout: 30000
        }
      );

      httpRequest.destroy();

      if (response.responseCode === 200) {
        const result = JSON.parse(response.result as string) as SyncPurchaseResponse;
        console.info(`IAP Sync: success=${result.success}, is_pro=${result.is_pro}, synced=${result.synced_transactions}`);
      } else {
        console.error(`IAP Sync: Server returned ${response.responseCode}`);
      }
    } catch (error) {
      // 同步失败不影响本地购买结果，仅打印日志
      console.error('IAP Sync: Failed to sync purchase to server:', JSON.stringify(error));
    }
  }

  // ==================== 8. 错误码映射 ====================

  /**
   * 获取友好的错误提示信息
   */
  private getErrorMessage(code: number): string {
    switch (code) {
      case iap.IAPErrorCode.PRODUCT_OWNED:
        return '您已拥有该商品';
      case iap.IAPErrorCode.SYSTEM_ERROR:
        return '系统错误，请稍后重试';
      case iap.IAPErrorCode.INVALID_PRODUCT:
        return '商品信息无效，请检查商品ID、商品类型和上架状态';
      case iap.IAPErrorCode.NETWORK_ERROR:
        return '网络错误，请检查网络连接';
      case iap.IAPErrorCode.USER_CANCELED:
        return '已取消购买';
      default:
        return `购买失败（错误码: ${code}）`;
    }
  }
}

export const huaweiIAPService = HuaweiIAPService.getInstance();
