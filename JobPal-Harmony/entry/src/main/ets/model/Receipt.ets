import { util } from '@kit.ArkTS'
import { cert } from '@kit.DeviceCertificateKit'
import { cryptoFramework } from '@kit.CryptoArchitectureKit'

export const PRODUCT_ID = 'com.jobpal.new.lifetime.pro'
// Huawei CBG Root CA G2, https://pki.consumer.huawei.com/ca/cer/RootCaG2Ecdsa.cer
const ROOT_G2 = 'MIICGjCCAaGgAwIBAgIIShhpn519jNAwCgYIKoZIzj0EAwMwUzELMAkGA1UEBhMCQ04xDzANBgNVBAoMBkh1YXdlaTETMBEGA1UECwwKSHVhd2VpIENCRzEeMBwGA1UEAwwVSHVhd2VpIENCRyBSb290IENBIEcyMB4XDTIwMDMxNjAzMDQzOVoXDTQ5MDMxNjAzMDQzOVowUzELMAkGA1UEBhMCQ04xDzANBgNVBAoMBkh1YXdlaTETMBEGA1UECwwKSHVhd2VpIENCRzEeMBwGA1UEAwwVSHVhd2VpIENCRyBSb290IENBIEcyMHYwEAYHKoZIzj0CAQYFK4EEACIDYgAEWidkGnDSOw3/HE2y2GHl+fpWBIa5S+IlnNrsGUvwC1I2QWvtqCHWmwFlFK95zKXiM8s9yV3VVXh7ivN8ZJO3SC5N1TCrvB2lpHMBwcz4DA0kgHCMm/wDec6kOHx1xvCRo0IwQDAOBgNVHQ8BAf8EBAMCAQYwDwYDVR0TAQH/BAUwAwEB/zAdBgNVHQ4EFgQUo45a9Vq8cYwqaiVyfkiS4pLcIAAwCgYIKoZIzj0EAwMDZwAwZAIwMypeB7P0IbY7c6gpWcClhRznOJFj8uavrNu2PIoz9KIqr3jnBlBHJs0myI7ntYpEAjBbm8eDMZY5zq5iMZUC6H7UzYSix4Uy1YlsLVV738PtKP9hFTjgDHctXJlC5L7+ZDY='
const IAP_OID = '1.3.6.1.4.1.2011.2.415.1.1'

interface Receipt { jwsPurchaseOrder: string }
interface Header { alg: string; x5c: string[] }
export interface Order {
  applicationId: string
  productId: string
  productType: string
  purchaseOrderId: string
  purchaseToken: string
  environment: string
  purchaseOrderRevocationReasonCode?: string
  revocationTime?: number
  finishStatus?: string
}

function decode(value: string): Uint8Array {
  const padded = value.replace(/-/g, '+').replace(/_/g, '/')
  return new util.Base64Helper().decodeSync(padded.padEnd(Math.ceil(padded.length / 4) * 4, '='))
}

function utf8(bytes: Uint8Array): string {
  return util.TextDecoder.create('utf-8').decodeToString(bytes)
}

// JOSE encodes two fixed-width integers. CryptoArchitectureKit expects ASN.1 DER.
function integer(bytes: Uint8Array): number[] {
  let i = 0
  while (i < bytes.length - 1 && bytes[i] === 0) i++
  const value = Array.from(bytes.slice(i))
  if (value[0] >= 128) value.unshift(0)
  return [2, value.length].concat(value)
}

export function der(signature: Uint8Array): Uint8Array {
  if (signature.length !== 64) throw new Error('signature')
  const body = integer(signature.slice(0, 32)).concat(integer(signature.slice(32)))
  return new Uint8Array([48, body.length].concat(body))
}

export function validOrder(order: Order, appId: string, sandbox: boolean): boolean {
  return appId.length > 0 && order.applicationId === appId && order.productId === PRODUCT_ID &&
    String(order.productType) === '1' && (order.environment === 'NORMAL' || (sandbox && order.environment === 'SANDBOX')) &&
    typeof order.purchaseOrderId === 'string' && order.purchaseOrderId.length > 0 &&
    typeof order.purchaseToken === 'string' && order.purchaseToken.length > 0 &&
    (order.purchaseOrderRevocationReasonCode === undefined || order.purchaseOrderRevocationReasonCode === '') &&
    !order.revocationTime
}

async function certificate(data: string): Promise<cert.X509Cert> {
  return cert.createX509Cert({ data: decode(data), encodingFormat: cert.EncodingFormat.FORMAT_DER })
}

export async function verifyReceipt(data: string): Promise<Order> {
  if (typeof data !== 'string' || !data || data.length > 131072) throw new Error('receipt')
  const jws = (JSON.parse(data) as Receipt)?.jwsPurchaseOrder
  if (typeof jws !== 'string') throw new Error('receipt')
  const parts = jws.split('.')
  if (parts.length !== 3 || !parts.every((part: string) => /^[A-Za-z0-9_-]+$/.test(part))) throw new Error('receipt')
  const signature = der(decode(parts[2]))
  const header = JSON.parse(utf8(decode(parts[0]))) as Header
  if (header.alg !== 'ES256' || !Array.isArray(header.x5c) || header.x5c.length !== 3 ||
    !header.x5c.every((item: string) => typeof item === 'string' && item.length > 0) || header.x5c[2] !== ROOT_G2) throw new Error('chain')
  const root = await certificate(ROOT_G2)
  const leaf = await certificate(header.x5c[0])
  const issuer = await certificate(header.x5c[1])
  const chain = cert.createX509CertChain([leaf, issuer])
  await chain.validate({ trustAnchors: [{ CACert: root }] })
  const extensions = leaf.getExtensionsObject().getOidList(cert.ExtensionOidType.EXTENSION_OID_TYPE_ALL)
  if (!extensions.data.some((oid: Uint8Array) => utf8(oid).replace(/\0+$/, '') === IAP_OID)) throw new Error('purpose')
  const verify = cryptoFramework.createVerify('ECC256|SHA256')
  // Import the certificate's SubjectPublicKeyInfo into CryptoArchitectureKit.
  const keys = await cryptoFramework.createAsyKeyGenerator('ECC256').convertKey(leaf.getPublicKey().getEncoded(), null)
  await verify.init(keys.pubKey)
  const input = util.TextEncoder.create('utf-8').encodeInto(parts[0] + '.' + parts[1])
  if (!await verify.verify({ data: input }, { data: signature })) throw new Error('signature')
  return JSON.parse(utf8(decode(parts[1]))) as Order
}
