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
let enabled=false,orders=[],ack=0,checkouts=0,errorCode=0
const iap={
  queryEnvironmentStatus:async()=>{},
  ProductType:{NONCONSUMABLE:1},PurchaseQueryType:{CURRENT_ENTITLEMENT:2},
  IAPErrorCode:{USER_CANCELED:1,PRODUCT_OWNED:2,PURCHASE_NOT_PAID:3},
  queryProducts:async(_,req)=>{assert.deepEqual(req.productIds,[PRODUCT_ID]);return [{id:PRODUCT_ID,type:1,localPrice:'Test price'}]},
  createPurchase:async(_,req)=>{assert.equal(req.productId,PRODUCT_ID);checkouts++;if(errorCode)throw {code:errorCode}},
  queryPurchases:async(_,req)=>req.continuationToken?{purchaseDataList:orders}:{purchaseDataList:[],continuationToken:'next'},
  finishPurchase:async()=>{ack++},
  isSandboxActivated:async()=>false
}
globalThis.mockStore={PRODUCT_ID,validOrder,iap,canIUse:()=>enabled,verifyReceipt:async v=>{
  if (v === 'broken') throw new Error('invalid certificate')
  return v
}}
const {Commerce,Transaction}=await load('Membership','const {PRODUCT_ID,validOrder,iap,canIUse,verifyReceipt}=globalThis.mockStore;')
delete globalThis.mockStore
const store=new Commerce()
store.attach(context)
assert.equal(await store.price(),'')
enabled=true
store.attach(context)
assert.equal(await store.purchase(),Transaction.Unavailable)
assert.equal(checkouts,0)
assert.equal(await store.price(),'Test price')
errorCode=1
assert.equal(await store.purchase(),Transaction.Canceled)
errorCode=3
assert.equal(await store.purchase(),Transaction.Pending)
errorCode=0
assert.equal(await store.restore(),Transaction.Empty)
orders=[{...order,applicationId:appId,revocationTime:123},{...order,applicationId:appId,productId:'other'}]
assert.equal(await store.restore(),Transaction.Empty)
assert.equal(ack,0)
orders=[{...order,applicationId:appId}]
assert.equal(await store.purchase(),Transaction.Owned)
assert.equal(ack,1)
orders=[{...orders[0],finishStatus:'1'}]
assert.equal(await store.restore(),Transaction.Owned)
assert.equal(ack,1)
const owned = {...order,applicationId:appId}
orders = ['broken']
assert.equal(await store.restore(), Transaction.Failed)
orders.push(owned)
assert.equal(await store.restore(), Transaction.Owned)
assert.equal(ack,2)
errorCode=2
assert.equal(await store.purchase(), Transaction.Owned)
errorCode=0
orders=[]
assert.equal(await store.purchase(), Transaction.Pending)
iap.createPurchase=async()=>({purchaseData:owned})
iap.queryPurchases=async()=>{throw new Error('offline')}
assert.equal(await store.purchase(), Transaction.Owned)
assert.equal(ack,4)
assert.equal(await store.restore(), Transaction.Failed)
iap.createPurchase=async()=>({purchaseData:'broken'})
assert.equal(await store.purchase(), Transaction.Failed)
iap.queryPurchases=async()=>({purchaseDataList:[],continuationToken:'loop'})
assert.equal(await store.restore(), Transaction.Failed)
iap.queryPurchases=async()=>({purchaseDataList:[owned]})
iap.finishPurchase=async()=>{ack++;throw new Error('offline')}
assert.equal(await store.restore(), Transaction.Owned)
assert.equal(await store.restore(), Transaction.Owned)
assert.equal(ack,6)
iap.queryEnvironmentStatus=async()=>{throw {code:1001860054}}
await assert.rejects(store.price())
assert.equal(await store.purchase(), Transaction.Unavailable)
iap.queryEnvironmentStatus=async()=>{}
iap.queryPurchases=async()=>{throw new Error('no orders service')}
assert.equal(await store.restore(),Transaction.Failed)
assert.equal(await store.price(),'Test price')
console.log('Lifetime membership simulator passed')
