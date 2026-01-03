import { http } from '@kit.NetworkKit';
import { webview } from '@kit.ArkWeb';
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { dataManager } from './DataManager';

export enum PaymentMethod {
  WECHAT = 'wechat',
  ALIPAY = 'alipay'
}

export enum PaymentStatus {
  PENDING = 'pending',
  PAID = 'paid',
  FAILED = 'failed',
  CANCELLED = 'cancelled'
}

export interface Product {
  id: string;
  name: string;
  price: string;
  durationDays: number;
}

export interface PaymentOrder {
  orderNo: string;
  paymentUrl: string;
  expireAt: string;
  amount: string;
  productName: string;
}

export class PaymentService {
  private static instance: PaymentService;
  private readonly API_BASE = 'http://120.55.96.42:8000/api';

  private _products: Product[] = [];
  private _currentOrder: PaymentOrder | null = null;
  private _pollingTimer: number = -1;

  private constructor() {}

  static getInstance(): PaymentService {
    if (!PaymentService.instance) {
      PaymentService.instance = new PaymentService();
    }
    return PaymentService.instance;
  }

  get products(): Product[] {
    return this._products;
  }

  get currentOrder(): PaymentOrder | null {
    return this._currentOrder;
  }

  /**
   * 获取可用的订阅产品列表
   */
  async fetchProducts(): Promise<Product[]> {
    try {
      const httpRequest = http.createHttp();
      const response = await httpRequest.request(
        `${this.API_BASE}/payment/products`,
        {
          method: http.RequestMethod.GET,
          connectTimeout: 15000,
          readTimeout: 30000
        }
      );

      httpRequest.destroy();

      if (response.responseCode === 200) {
        const result = JSON.parse(response.result as string) as ProductsResponse;
        this._products = result.products.map((p): Product => {
          return {
            id: p.id,
            name: p.name,
            price: p.price,
            durationDays: p.duration_days
          };
        });
        return this._products;
      }

      return [];
    } catch (error) {
      console.error('Fetch products error:', JSON.stringify(error));
      return [];
    }
  }

  /**
   * 创建支付订单
   * @param productId 产品ID
   * @param paymentMethod 支付方式
   * @returns 支付订单信息
   */
  async createOrder(productId: string, paymentMethod: PaymentMethod): Promise<PaymentOrder | null> {
    try {
      const httpRequest = http.createHttp();
      const response = await httpRequest.request(
        `${this.API_BASE}/payment/create-order`,
        {
          method: http.RequestMethod.POST,
          header: {
            'Content-Type': 'application/json'
          },
          extraData: JSON.stringify({
            product_id: productId,
            payment_method: paymentMethod,
            anonymous_id: dataManager.anonymousId
          }),
          connectTimeout: 15000,
          readTimeout: 30000
        }
      );

      httpRequest.destroy();

      if (response.responseCode === 200) {
        const result = JSON.parse(response.result as string) as CreateOrderResponse;
        this._currentOrder = {
          orderNo: result.order_no,
          paymentUrl: result.payment_url,
          expireAt: result.expire_at,
          amount: result.amount,
          productName: result.product_name
        };
        return this._currentOrder;
      }

      return null;
    } catch (error) {
      console.error('Create order error:', JSON.stringify(error));
      return null;
    }
  }

  /**
   * 查询订单状态
   * @param orderNo 订单号
   * @returns 订单状态
   */
  async queryOrderStatus(orderNo: string): Promise<PaymentStatus> {
    try {
      const httpRequest = http.createHttp();
      const response = await httpRequest.request(
        `${this.API_BASE}/payment/order/${orderNo}`,
        {
          method: http.RequestMethod.GET,
          connectTimeout: 15000,
          readTimeout: 30000
        }
      );

      httpRequest.destroy();

      if (response.responseCode === 200) {
        const result = JSON.parse(response.result as string) as OrderStatusResponse;
        return result.status as PaymentStatus;
      }

      return PaymentStatus.PENDING;
    } catch (error) {
      console.error('Query order status error:', JSON.stringify(error));
      return PaymentStatus.PENDING;
    }
  }

  /**
   * 开始轮询订单状态
   * @param orderNo 订单号
   * @param onPaid 支付成功回调
   * @param onFailed 支付失败回调
   * @param intervalMs 轮询间隔（毫秒）
   * @param maxAttempts 最大尝试次数
   */
  startPollingOrderStatus(
    orderNo: string,
    onPaid: () => void,
    onFailed: () => void,
    intervalMs: number = 3000,
    maxAttempts: number = 100
  ): void {
    let attempts = 0;

    this.stopPolling();

    this._pollingTimer = setInterval(async () => {
      attempts++;

      if (attempts > maxAttempts) {
        this.stopPolling();
        onFailed();
        return;
      }

      const status = await this.queryOrderStatus(orderNo);

      if (status === PaymentStatus.PAID) {
        this.stopPolling();
        // 更新本地Pro状态
        await dataManager.setIsPro(true);
        onPaid();
      } else if (status === PaymentStatus.FAILED) {
        this.stopPolling();
        onFailed();
      }
    }, intervalMs);
  }

  /**
   * 停止轮询
   */
  stopPolling(): void {
    if (this._pollingTimer !== -1) {
      clearInterval(this._pollingTimer);
      this._pollingTimer = -1;
    }
  }

  /**
   * 调起微信支付
   * 通过WebView打开H5支付页面
   * @param paymentUrl 支付URL
   */
  async invokeWechatPay(paymentUrl: string): Promise<boolean> {
    try {
      // 方式1: 使用WebView打开H5支付页面
      // 需要在调用处使用Web组件加载paymentUrl

      // 方式2: 如果集成了微信SDK，可以调用原生支付
      // 需要配置微信开放平台和AppGallery Connect

      console.info(`Opening WeChat Pay: ${paymentUrl}`);
      return true;
    } catch (error) {
      console.error('Invoke WeChat Pay error:', JSON.stringify(error));
      return false;
    }
  }

  /**
   * 调起支付宝支付
   * 通过WebView打开H5支付页面
   * @param paymentUrl 支付URL
   */
  async invokeAlipay(paymentUrl: string): Promise<boolean> {
    try {
      // 方式1: 使用WebView打开H5支付页面
      // 需要在调用处使用Web组件加载paymentUrl

      // 方式2: 如果集成了支付宝SDK，可以调用原生支付
      // 需要配置支付宝开放平台

      console.info(`Opening Alipay: ${paymentUrl}`);
      return true;
    } catch (error) {
      console.error('Invoke Alipay error:', JSON.stringify(error));
      return false;
    }
  }

  /**
   * 获取支付方式显示名称
   */
  getPaymentMethodName(method: PaymentMethod): string {
    switch (method) {
      case PaymentMethod.WECHAT:
        return '微信支付';
      case PaymentMethod.ALIPAY:
        return '支付宝';
      default:
        return '未知支付方式';
    }
  }

  /**
   * 获取支付方式图标
   */
  getPaymentMethodIcon(method: PaymentMethod): string {
    switch (method) {
      case PaymentMethod.WECHAT:
        return '💚'; // 微信绿色
      case PaymentMethod.ALIPAY:
        return '💙'; // 支付宝蓝色
      default:
        return '💳';
    }
  }
}

interface ProductItem {
  id: string;
  name: string;
  price: string;
  duration_days: number;
}

interface ProductsResponse {
  products: ProductItem[];
}

interface CreateOrderResponse {
  success: boolean;
  order_no: string;
  payment_url: string;
  expire_at: string;
  amount: string;
  product_name: string;
}

interface OrderStatusResponse {
  order_no: string;
  status: string;
  product_id: string;
  product_name: string;
  amount: string;
  created_at: string;
  paid_at: string | null;
}

export const paymentService = PaymentService.getInstance();
