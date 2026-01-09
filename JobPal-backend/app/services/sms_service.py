"""
SMS service for sending verification codes.
使用阿里云号码认证服务 SendSmsVerifyCode API
官方文档: https://help.aliyun.com/document_detail/China
"""
import os
import json
import hmac
import hashlib
import base64
import urllib.parse
import uuid
import random
import httpx
from datetime import datetime, timedelta
from typing import Optional
from loguru import logger
from sqlalchemy.orm import Session

from app.models.sms_code import SmsCode
from app.config import get_settings

settings = get_settings()


class SmsService:
    """
    SMS verification code service.
    使用阿里云号码认证服务，必须使用官方赠送的签名和模板。
    """
    
    CODE_LENGTH = 6
    CODE_EXPIRE_MINUTES = 5
    RATE_LIMIT_SECONDS = 60  # 1分钟内只能发送一次
    
    # 阿里云号码认证服务API端点
    ALIYUN_API_ENDPOINT = "https://dypnsapi.aliyuncs.com/"
    ALIYUN_API_VERSION = "2017-05-25"
    
    def __init__(self, db: Session):
        self.db = db
    
    def can_send_code(self, phone: str) -> tuple[bool, Optional[int]]:
        """
        检查是否可以发送验证码（频率限制：1分钟1次）
        Returns (can_send, seconds_to_wait).
        """
        last_code = self.db.query(SmsCode).filter(
            SmsCode.phone == phone
        ).order_by(SmsCode.created_at.desc()).first()
        
        if last_code:
            elapsed = (datetime.utcnow() - last_code.created_at).total_seconds()
            if elapsed < self.RATE_LIMIT_SECONDS:
                return False, int(self.RATE_LIMIT_SECONDS - elapsed)
        
        return True, None
    
    def create_code(self, phone: str, code: str, ip_address: Optional[str] = None) -> SmsCode:
        """保存验证码到数据库"""
        expires_at = datetime.utcnow() + timedelta(minutes=self.CODE_EXPIRE_MINUTES)
        
        sms_code = SmsCode(
            phone=phone,
            code=code,
            expires_at=expires_at,
            ip_address=ip_address
        )
        self.db.add(sms_code)
        self.db.commit()
        self.db.refresh(sms_code)
        
        return sms_code
    
    async def send_code(self, phone: str, ip_address: Optional[str] = None) -> tuple[bool, str, Optional[str]]:
        """
        发送短信验证码
        使用阿里云号码认证服务 SendSmsVerifyCode API
        验证码由阿里云生成，使用官方赠送的签名和模板
        
        Returns: (success, message, code)
        """
        # 开发模式下模拟发送
        debug_mode = os.environ.get("DEBUG", "false").lower() == "true"
        if debug_mode:
            code = "123456"
            self.create_code(phone, code, ip_address)
            logger.info(f"[DEV] SMS code for {phone}: {code}")
            return True, "验证码已发送", code
        
        # 调用阿里云API
        result = await self._send_via_aliyun(phone)
        
        if result["success"]:
            # 保存验证码到数据库（如果API返回了验证码）
            code = result.get("code")
            if code:
                self.create_code(phone, code, ip_address)
            return True, "验证码已发送", code
        else:
            return False, result.get("message", "发送失败"), None
    
    def _generate_code(self) -> str:
        """生成6位数字验证码"""
        return ''.join([str(random.randint(0, 9)) for _ in range(self.CODE_LENGTH)])
    
    async def _send_via_aliyun(self, phone: str) -> dict:
        """
        调用阿里云短信认证服务 SendSmsVerifyCode API
        使用官方赠送的签名和模板
        
        环境变量配置:
        - ALIYUN_ACCESS_KEY_ID: AccessKey ID
        - ALIYUN_ACCESS_KEY_SECRET: AccessKey Secret
        - ALIYUN_SMS_SIGN_NAME: 签名名称（如"速通互联验证码"）
        - ALIYUN_SMS_TEMPLATE_CODE: 模板CODE（如"100001"）
        
        赠送模板内容: 您的验证码为${code}。尊敬的客户，以上验证码${min}分钟内有效，请注意保密，切勿告知他人。
        """
        access_key_id = settings.aliyun_access_key_id
        access_key_secret = settings.aliyun_access_key_secret
        sign_name = settings.aliyun_sms_sign_name
        template_code = settings.aliyun_sms_template_code
        
        if not access_key_id or not access_key_secret:
            logger.error("阿里云AccessKey未配置")
            return {"success": False, "message": "SMS服务未配置"}
        
        # 构建请求参数 - 使用短信认证服务 SendSmsVerifyCode API
        timestamp = datetime.utcnow().strftime("%Y-%m-%dT%H:%M:%SZ")
        nonce = str(uuid.uuid4())
        
        params = {
            "AccessKeyId": access_key_id,
            "Action": "SendSmsVerifyCode",
            "Format": "JSON",
            "PhoneNumber": phone,  # 注意：短信认证服务用 PhoneNumber（单数）
            "SignName": sign_name,
            "TemplateCode": template_code,
            "TemplateParam": json.dumps({"code": "##code##", "min": str(self.CODE_EXPIRE_MINUTES)}, separators=(',', ':')),
            "CodeLength": str(self.CODE_LENGTH),  # long 类型，转字符串
            "CodeType": "1",  # 纯数字验证码
            "ValidTime": str(self.CODE_EXPIRE_MINUTES * 60),  # 转换为秒，long 类型
            "Interval": str(self.RATE_LIMIT_SECONDS),  # long 类型
            "DuplicatePolicy": "1",  # 覆盖旧验证码
            "ReturnVerifyCode": "true",  # 返回验证码
            "SignatureMethod": "HMAC-SHA1",
            "SignatureNonce": nonce,
            "SignatureVersion": "1.0",
            "Timestamp": timestamp,
            "Version": self.ALIYUN_API_VERSION,
        }
        
        # 计算签名
        signature = self._compute_signature(params, access_key_secret)
        params["Signature"] = signature
        
        try:
            async with httpx.AsyncClient() as client:
                response = await client.get(
                    self.ALIYUN_API_ENDPOINT,
                    params=params,
                    timeout=15.0
                )
                result = response.json()
                
                logger.info(f"Aliyun SMS response: {result}")
                
                if result.get("Code") == "OK":
                    # 短信认证服务返回验证码在 Model 对象中
                    model = result.get("Model", {})
                    verify_code = model.get("VerifyCode")
                    return {
                        "success": True,
                        "code": str(verify_code) if verify_code else None,
                        "biz_id": model.get("BizId")
                    }
                else:
                    error_msg = result.get("Message", "发送失败")
                    logger.error(f"Aliyun SMS error: {result}")
                    return {"success": False, "message": error_msg}
                    
        except Exception as e:
            logger.error(f"Aliyun SMS request failed: {e}")
            return {"success": False, "message": "网络错误，请稍后重试"}
    
    def _compute_signature(self, params: dict, secret: str) -> str:
        """计算阿里云API签名"""
        # 1. 参数排序
        sorted_params = sorted(params.items())
        
        # 2. URL编码
        def encode(s):
            return urllib.parse.quote(str(s), safe='~')
        
        query_string = "&".join(f"{encode(k)}={encode(v)}" for k, v in sorted_params)
        
        # 3. 构造待签名字符串
        string_to_sign = f"GET&{encode('/')}&{encode(query_string)}"
        
        # 4. HMAC-SHA1签名
        key = (secret + "&").encode("utf-8")
        signature = hmac.new(key, string_to_sign.encode("utf-8"), hashlib.sha1).digest()
        
        return base64.b64encode(signature).decode("utf-8")
    
    def verify_code(self, phone: str, code: str) -> tuple[bool, str]:
        """
        验证短信验证码
        Returns (is_valid, message).
        """
        sms_code = self.db.query(SmsCode).filter(
            SmsCode.phone == phone,
            SmsCode.code == code,
            SmsCode.used == False
        ).order_by(SmsCode.created_at.desc()).first()
        
        if not sms_code:
            return False, "验证码错误"
        
        if datetime.utcnow() > sms_code.expires_at:
            return False, "验证码已过期"
        
        # 标记为已使用
        sms_code.used = True
        self.db.commit()
        
        return True, "验证成功"
    
    def cleanup_expired_codes(self) -> int:
        """清理过期的验证码"""
        result = self.db.query(SmsCode).filter(
            SmsCode.expires_at < datetime.utcnow()
        ).delete()
        self.db.commit()
        return result
