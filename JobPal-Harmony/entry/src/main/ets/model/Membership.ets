import { common } from '@kit.AbilityKit'
import { BusinessError } from '@kit.BasicServicesKit'
import { iap } from '@kit.IAPKit'
import { PRODUCT_ID, validOrder, verifyReceipt, Order } from './Receipt'

export enum Transaction {
  Owned = 'owned', Empty = 'empty', Canceled = 'canceled',
  Pending = 'pending', Failed = 'failed', Unavailable = 'unavailable'
}

export class Commerce {
  private context?: common.UIAbilityContext
  private appId: string = ''
  private offeredUntil: number = 0
  private purchasing: boolean = false
  private recovering: boolean = false
  stage: string = ''
  code: number = 0

  private report(stage: string, error?: BusinessError): number {
    const n = Number(error?.code)
    this.stage = stage
    this.code = Number.isSafeInteger(n) ? n : 0
    // Never log account details, raw errors, receipts or tokens.
    console.warn('JobPal IAP ' + stage + ' code=' + this.code)
    return this.code
  }

  detach(): void {
    this.context = undefined
    this.appId = ''
    this.offeredUntil = 0
  }

  attach(context: common.UIAbilityContext): void {
    this.detach()
    const data = context.currentHapModuleInfo.metadata ?? []
    const appId = data.find(item => item.name === 'app_id')?.value ?? ''
    if (appId !== '6917591987849697473' || !canIUse('SystemCapability.Payment.IAP')) {
      this.report('device')
      return
    }
    this.context = context
    this.appId = appId
  }

  // One environment check per membership refresh. Do not gate the tap on another round trip.
  async prepare(): Promise<boolean> {
    this.offeredUntil = 0
    const context = this.context
    if (!context) return false
    try {
      await iap.queryEnvironmentStatus(context)
      return context === this.context
    } catch (error) {
      this.report('queryEnvironmentStatus', error as BusinessError)
      return false
    }
  }

  async price(): Promise<string> {
    this.offeredUntil = 0
    const context = this.context
    if (!context || this.recovering) return ''
    try {
      const result = await iap.queryProducts(context, {
        productType: iap.ProductType.NONCONSUMABLE, productIds: [PRODUCT_ID]
      })
      if (context !== this.context) return ''
      const offer = result.find(item => item.id === PRODUCT_ID && item.type === iap.ProductType.NONCONSUMABLE)
      if (!offer || !offer.localPrice?.trim() || !(offer.microPrice > 0)) {
        this.report('queryProducts')
        return ''
      }
      // The store is authoritative. Never substitute a client-side price for a stale mainland offer.
      if (offer.currency === 'CNY' && offer.microPrice > 28000000) {
        this.report('priceMismatch')
        return ''
      }
      this.offeredUntil = Date.now() + 300000
      return offer.localPrice
    } catch (error) {
      this.report('queryProducts', error as BusinessError)
      return ''
    }
  }

  async purchase(): Promise<Transaction> {
    const context = this.context
    if (this.purchasing || this.recovering) return Transaction.Pending
    if (!context || this.offeredUntil <= Date.now()) {
      this.report('expired')
      return Transaction.Unavailable
    }
    this.purchasing = true
    try {
      let data = ''
      try {
        const result = await iap.createPurchase(context, {
          productType: iap.ProductType.NONCONSUMABLE, productId: PRODUCT_ID
        })
        data = result?.purchaseData ?? ''
      } catch (error) {
        const code = this.report('createPurchase', error as BusinessError)
        if (code === iap.IAPErrorCode.USER_CANCELED) return Transaction.Canceled
        this.offeredUntil = 0
        if (code === iap.IAPErrorCode.PURCHASE_NOT_PAID) return Transaction.Pending
        if (code !== iap.IAPErrorCode.PRODUCT_OWNED && code !== iap.IAPErrorCode.PURCHASE_FINISHED) {
          return Transaction.Failed
        }
      }
      this.offeredUntil = 0
      this.recovering = true
      if (data && await this.checkOrder(context, data) === Transaction.Owned) {
        this.recovering = false
        return Transaction.Owned
      }
      return await this.restore()
    } finally {
      this.purchasing = false
    }
  }

  private async checkOrder(context: common.UIAbilityContext, data: string): Promise<Transaction> {
    try {
      const order: Order = await verifyReceipt(data)
      if (order.productId !== PRODUCT_ID) return Transaction.Empty
      const sandbox = order.environment === 'SANDBOX' && await iap.isSandboxActivated(context)
      if (context !== this.context || !validOrder(order, this.appId, sandbox)) return Transaction.Empty
      if (String(order.finishStatus) !== '1') {
        try {
          await iap.finishPurchase(context, { productType: iap.ProductType.NONCONSUMABLE,
            purchaseOrderId: order.purchaseOrderId, purchaseToken: order.purchaseToken })
        } catch (error) {
          // Retry acknowledgement on the next signed entitlement query.
          this.report('finishPurchase', error as BusinessError)
        }
      }
      return Transaction.Owned
    } catch (error) {
      this.report('verifyReceipt', error as BusinessError)
      return Transaction.Failed
    }
  }

  async restore(): Promise<Transaction> {
    const context = this.context
    if (!context) return Transaction.Unavailable
    let state = await this.query(context, iap.PurchaseQueryType.CURRENT_ENTITLEMENT)
    if (this.recovering && state !== Transaction.Owned && context === this.context) {
      const unfinished = await this.query(context, iap.PurchaseQueryType.UNFINISHED)
      if (unfinished === Transaction.Owned) state = unfinished
      else if (unfinished === Transaction.Failed || state === Transaction.Failed) return Transaction.Failed
      else return Transaction.Pending
    }
    if (state === Transaction.Owned) {
      this.recovering = false
      this.offeredUntil = 0
    }
    return state
  }

  private async query(context: common.UIAbilityContext, type: iap.PurchaseQueryType): Promise<Transaction> {
    let cursor = ''
    const visited = new Set<string>()
    let state = Transaction.Empty
    try {
      do {
        if (visited.has(cursor)) {
          this.report('queryPurchases')
          return Transaction.Failed
        }
        visited.add(cursor)
        const request: iap.QueryPurchasesParameter = {
          productType: iap.ProductType.NONCONSUMABLE, queryType: type
        }
        if (cursor) request.continuationToken = cursor
        const result = await iap.queryPurchases(context, request)
        if (context !== this.context) return Transaction.Unavailable
        for (const data of result.purchaseDataList) {
          const checked = await this.checkOrder(context, data)
          if (checked === Transaction.Owned) return checked
          if (checked === Transaction.Failed) state = checked
        }
        cursor = result.continuationToken ?? ''
      } while (cursor)
      return state
    } catch (error) {
      this.report('queryPurchases', error as BusinessError)
      return Transaction.Failed
    }
  }
}
