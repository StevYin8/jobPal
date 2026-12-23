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
  private offered: boolean = false

  attach(context: common.UIAbilityContext): void {
    const data = context.currentHapModuleInfo.metadata ?? []
    const appId = data.find(item => item.name === 'app_id')?.value ?? ''
    if (appId !== '6917591987849697473' || !canIUse('SystemCapability.Payment.IAP')) return
    this.context = context
    this.appId = appId
  }

  async price(): Promise<string> {
    this.offered = false
    if (!this.context) return ''
    await iap.queryEnvironmentStatus(this.context)
    const result = await iap.queryProducts(this.context, {
      productType: iap.ProductType.NONCONSUMABLE, productIds: [PRODUCT_ID]
    })
    const offer = result.find(item => item.id === PRODUCT_ID && item.type === iap.ProductType.NONCONSUMABLE)
    const price = offer?.localPrice ?? ''
    this.offered = price.length > 0
    return price
  }

  async purchase(): Promise<Transaction> {
    if (!this.context || !this.offered) return Transaction.Unavailable
    try {
      await iap.queryEnvironmentStatus(this.context)
      const result = await iap.createPurchase(this.context, { productType: iap.ProductType.NONCONSUMABLE, productId: PRODUCT_ID })
      if (result?.purchaseData) {
        const state = await this.checkOrder(this.context, result.purchaseData)
        if (state === Transaction.Owned) return state
      }
    } catch (error) {
      const code = (error as BusinessError).code
      if (code === iap.IAPErrorCode.USER_CANCELED) return Transaction.Canceled
      if (code === iap.IAPErrorCode.PURCHASE_NOT_PAID) return Transaction.Pending
      if (code !== iap.IAPErrorCode.PRODUCT_OWNED && code !== iap.IAPErrorCode.PURCHASE_FINISHED) {
        return Transaction.Failed
      }
    }
    const status = await this.restore()
    return status === Transaction.Empty ? Transaction.Pending : status
  }

  private async checkOrder(context: common.UIAbilityContext, data: string): Promise<Transaction> {
    try {
      const order: Order = await verifyReceipt(data)
      if (order.productId !== PRODUCT_ID) return Transaction.Empty
      const sandbox = order.environment === 'SANDBOX' && await iap.isSandboxActivated(context)
      if (!validOrder(order, this.appId, sandbox)) return Transaction.Empty
      if (String(order.finishStatus) !== '1') {
        try {
          await iap.finishPurchase(context, { productType: iap.ProductType.NONCONSUMABLE,
            purchaseOrderId: order.purchaseOrderId, purchaseToken: order.purchaseToken })
        } catch (_) {
          // Retry acknowledgement on the next signed entitlement query.
        }
      }
      return Transaction.Owned
    } catch (_) {
      // A malformed or unverifiable order must not hide a later valid entitlement.
      return Transaction.Failed
    }
  }

  async restore(): Promise<Transaction> {
    const context = this.context
    if (!context) return Transaction.Unavailable
    let cursor = ''
    const visited = new Set<string>()
    let state = Transaction.Empty
    try {
      await iap.queryEnvironmentStatus(context)
      do {
        if (visited.has(cursor)) return Transaction.Failed
        visited.add(cursor)
        const result = await iap.queryPurchases(context, {
          productType: iap.ProductType.NONCONSUMABLE,
          queryType: iap.PurchaseQueryType.CURRENT_ENTITLEMENT, continuationToken: cursor || undefined
        })
        for (const data of result.purchaseDataList) {
          const checked = await this.checkOrder(context, data)
          if (checked === Transaction.Owned) return checked
          if (checked === Transaction.Failed) state = checked
        }
        cursor = result.continuationToken ?? ''
      } while (cursor)
      return state
    } catch (_) {
      return Transaction.Failed
    }
  }
}
