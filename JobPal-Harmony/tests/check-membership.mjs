import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
import { stripTypeScriptTypes } from 'node:module'
import { generateKeyPairSync, sign, verify } from 'node:crypto'
const source = async name => (await readFile(new URL('../entry/src/main/ets/model/'+name+'.ets', import.meta.url), 'utf8'))
  .replace(/^import .*$/gm, '')
const load = async (name, mock) => import('data:text/javascript;base64,' + Buffer.from(
  mock + '\n' + stripTypeScriptTypes(await source(name), {mode:'transform'})).toString('base64'))
const { validOrder, PRODUCT_ID, der, verifyReceipt } = await load('Receipt', '')
for (const data of ['', 'null', '{}', 'bad', '{"jwsPurchaseOrder":"a..b"}', 'x'.repeat(131073)]) {
  await assert.rejects(verifyReceipt(data))
}
assert.equal(PRODUCT_ID, 'com.jobpal.new.lifetime.pro')
const {privateKey,publicKey} = generateKeyPairSync('ec',{namedCurve:'P-256'})
const message=Buffer.from('sample order')
const signature=sign('sha256',message,{key:privateKey,dsaEncoding:'ieee-p1363'})
assert(verify('sha256',message,publicKey,der(signature)))
assert(!verify('sha256',Buffer.from('changed'),publicKey,der(signature)))
assert.throws(()=>der(signature.slice(0,63)))
const order={productId:PRODUCT_ID,applicationId:'123',productType:'1',purchaseToken:'token',purchaseOrderId:'order',environment:'NORMAL',finishStatus:'2'}
assert(validOrder(order,'123',false))
for(const change of [{applicationId:'other'},{productType:'0'},{productId:'other'},{purchaseOrderRevocationReasonCode:'0'},
  {purchaseOrderRevocationReasonCode:'1'},{revocationTime:1},{environment:'SANDBOX'},{purchaseToken:''}]) {
  assert(!validOrder({...order,...change},'123',false))
}
assert(validOrder({...order,environment:'SANDBOX'},'123',true))
const appId='6917591987849697473'
const context={currentHapModuleInfo:{metadata:[{name:'app_id',value:appId}]}}
const owned = {...order,applicationId:appId}
const offer = {id:PRODUCT_ID,type:1,localPrice:'¥28.00',currency:'CNY',microPrice:28000000}
let enabled=false,orders=[],unfinished=[],ack=0,checkouts=0,errorCode=0,env=0,pricing=offer
let sandbox=false
const calls=[]
const codes={USER_CANCELED:1001860000,PRODUCT_OWNED:1001860051,PURCHASE_NOT_PAID:1001860052,PURCHASE_FINISHED:1001860053}
const iap={
  queryEnvironmentStatus:async ctx=>{
    assert.equal(ctx,context)
    calls.push('environment')
    if (++env>1) throw {code:1001860004}
  },
  ProductType:{NONCONSUMABLE:1},PurchaseQueryType:{CURRENT_ENTITLEMENT:2,UNFINISHED:1},
  IAPErrorCode:codes,
  queryProducts:async(ctx,req)=>{
    calls.push('products')
    assert.equal(ctx,context)
    assert.deepEqual(req,{productType:1,productIds:[PRODUCT_ID]})
    return [pricing]
  },
  createPurchase:async(ctx,req)=>{
    assert.equal(ctx,context)
    assert.deepEqual(req,{productId:PRODUCT_ID,productType:1})
    checkouts++
    calls.push('checkout')
    if(errorCode)throw {code:errorCode}
  },
  queryPurchases:async(ctx,req)=>{
    assert.equal(ctx,context)
    assert.equal(req.productType,1)
    if(req.queryType===1){calls.push('unfinished');return {purchaseDataList:unfinished}}
    assert.equal(req.queryType,2)
    calls.push('current')
    if(req.continuationToken)return {purchaseDataList:orders}
    assert(!Object.hasOwn(req,'continuationToken'))
    return {purchaseDataList:[],continuationToken:'next'}
  },
  finishPurchase:async(ctx,params)=>{
    assert.equal(ctx,context)
    assert.deepEqual(params,{productType:1,purchaseOrderId:owned.purchaseOrderId,purchaseToken:owned.purchaseToken})
    ack++
  },
  isSandboxActivated:async()=>sandbox
}
globalThis.mockStore={PRODUCT_ID,validOrder,iap,canIUse:()=>enabled,verifyReceipt:async v=>{
  if (v === 'broken') throw new Error('invalid certificate')
  return v
}}
const {Commerce,Transaction}=await load('Membership','const {PRODUCT_ID,validOrder,iap,canIUse,verifyReceipt}=globalThis.mockStore;')
delete globalThis.mockStore
const store=new Commerce()
store.attach(context)
assert.equal(await store.prepare(),false)
assert.equal(await store.price(),'')
enabled=true
store.attach(context)
assert.equal(await store.purchase(),Transaction.Unavailable)
assert.equal(checkouts,0)
assert(await store.prepare())
assert.equal(await store.restore(),Transaction.Empty)
assert.equal(await store.price(),offer.localPrice)
errorCode=String(codes.USER_CANCELED)
const first=store.purchase()
assert.deepEqual(calls,['environment','current','current','products','checkout'])
assert.equal(await store.purchase(),Transaction.Pending)
assert.equal(await first,Transaction.Canceled)
assert.equal(env,1)
assert.equal(checkouts,1)
console.log('One check, one checkout, duplicate tap suppressed')
for (const code of [1001860001,1001860002,1001860003,1001860004,1001860005,1001860050,401,801,'unknown']) {
  errorCode=String(code)
  assert.equal(await store.price(),offer.localPrice)
  const before=checkouts
  assert.equal(await store.purchase(),Transaction.Failed)
  assert.equal(store.stage,'createPurchase')
  assert.equal(store.code,Number(code)||0)
  assert.equal(await store.purchase(),Transaction.Unavailable)
  assert.equal(checkouts,before+1)
}
errorCode=codes.PURCHASE_NOT_PAID
await store.price()
assert.equal(await store.purchase(),Transaction.Pending)
errorCode=0
for (const invalid of [{id:'other'},{type:0},{microPrice:0},{localPrice:''},{microPrice:398000000,localPrice:'¥398.00'}]) {
  pricing={...offer,...invalid}
  assert.equal(await store.price(),'')
  assert.equal(await store.purchase(),Transaction.Unavailable)
}
orders=[{...owned,revocationTime:123},{...owned,productId:'other'},{...owned,environment:'SANDBOX'}]
assert.equal(await store.restore(),Transaction.Empty)
assert.equal(ack,0)
sandbox=true
assert.equal(await store.restore(),Transaction.Owned)
sandbox=false
assert.equal(ack,1)
pricing=offer
orders=[{...owned,finishStatus:'1'}]
assert.equal(await store.restore(),Transaction.Owned)
assert.equal(ack,1)
orders=['broken']
assert.equal(await store.restore(), Transaction.Failed)
orders.push(owned)
assert.equal(await store.restore(), Transaction.Owned)
assert.equal(ack,2)
errorCode=String(codes.PRODUCT_OWNED)
await store.price()
assert.equal(await store.purchase(), Transaction.Owned)
orders=[]
unfinished=[owned]
errorCode=codes.PURCHASE_FINISHED
await store.price()
assert.equal(await store.purchase(),Transaction.Owned)
assert.equal(calls.at(-1),'unfinished')
assert.equal(ack,4)
unfinished=[]
errorCode=0
await store.price()
assert.equal(await store.purchase(), Transaction.Pending)
assert.equal(await store.price(),'')
orders=[owned]
assert.equal(await store.restore(),Transaction.Owned)
iap.createPurchase=async()=>({purchaseData:owned})
iap.queryPurchases=async()=>{throw new Error('offline')}
await store.price()
assert.equal(await store.purchase(), Transaction.Owned)
assert.equal(ack,6)
assert.equal(await store.restore(), Transaction.Failed)
assert.equal(store.stage,'queryPurchases')
iap.createPurchase=async()=>({purchaseData:'broken'})
await store.price()
assert.equal(await store.purchase(), Transaction.Failed)
iap.queryPurchases=async()=>({purchaseDataList:[],continuationToken:'loop'})
assert.equal(await store.restore(), Transaction.Failed)
iap.queryPurchases=async()=>({purchaseDataList:[owned]})
iap.finishPurchase=async()=>{ack++;throw new Error('offline')}
assert.equal(await store.restore(), Transaction.Owned)
assert.equal(await store.restore(), Transaction.Owned)
assert.equal(ack,8)
await store.price()
assert.equal(await store.prepare(),false)
assert.equal(store.stage,'queryEnvironmentStatus')
assert.equal(store.code,1001860004)
assert.equal(await store.purchase(),Transaction.Unavailable)
iap.queryEnvironmentStatus=async()=>{}
assert(await store.prepare())
iap.queryPurchases=async()=>{throw new Error('no orders service')}
assert.equal(await store.restore(),Transaction.Failed)
assert.equal(await store.price(),offer.localPrice)
store.detach()
assert.equal(await store.purchase(),Transaction.Unavailable)
store.attach({currentHapModuleInfo:{metadata:[]}})
assert.equal(await store.price(),'')
store.attach(context)
iap.queryProducts=async()=>{throw {code:1001860005}}
assert.equal(await store.price(),'')
assert.equal(store.stage,'queryProducts')
assert.equal(store.code,1001860005)
console.log('Lifetime membership simulator passed')
