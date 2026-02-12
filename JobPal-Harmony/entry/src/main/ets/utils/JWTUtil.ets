import { util } from '@kit.ArkTS';

/**
 * JWT 工具类
 * 用于解码华为 IAP Kit 返回的 JWT（JWS）数据
 * 注：仅做 Base64 解码获取 payload，不做签名验证（签名验证应在服务端完成）
 */
export class JWTUtil {
  /**
   * 解码 JWT/JWS 字符串，返回 payload 的 JSON 字符串
   * JWT 格式: header.payload.signature
   * @param jws JWT/JWS 字符串
   * @returns payload 的 JSON 字符串，解码失败返回空字符串
   */
  static decodeJwtObj(jws: string): string {
    try {
      if (!jws) {
        return '';
      }

      const parts = jws.split('.');
      if (parts.length < 2) {
        console.error('JWTUtil: Invalid JWT format');
        return '';
      }

      // 获取 payload 部分（第二段）
      let payload = parts[1];

      // Base64URL 转 Base64
      payload = payload.replace(/-/g, '+').replace(/_/g, '/');

      // 补齐 padding
      const remainder = payload.length % 4;
      if (remainder === 2) {
        payload += '==';
      } else if (remainder === 3) {
        payload += '=';
      }

      // Base64 解码
      const base64Helper = new util.Base64Helper();
      const decodedBytes = base64Helper.decodeSync(payload);
      const textDecoder = util.TextDecoder.create('utf-8');
      const decodedStr = textDecoder.decodeToString(decodedBytes);

      return decodedStr;
    } catch (error) {
      console.error('JWTUtil: Decode error:', JSON.stringify(error));
      return '';
    }
  }

  /**
   * 解码 JWT/JWS 字符串，返回 payload 对象
   * @param jws JWT/JWS 字符串
   * @returns payload 对象，解码失败返回 null
   */
  static decodeJwtPayload<T>(jws: string): T | null {
    try {
      const jsonStr = JWTUtil.decodeJwtObj(jws);
      if (!jsonStr) {
        return null;
      }
      return JSON.parse(jsonStr) as T;
    } catch (error) {
      console.error('JWTUtil: Parse payload error:', JSON.stringify(error));
      return null;
    }
  }
}
