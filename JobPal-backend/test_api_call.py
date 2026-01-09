#!/usr/bin/env python3
"""
直接测试阿里云短信认证服务 API 调用
"""
import asyncio
import httpx
import json
import hmac
import hashlib
import base64
import urllib.parse
import uuid
from datetime import datetime

# 配置
ACCESS_KEY_ID = "LTAI5t7vPUjEaFEp8jH7Xcko"
ACCESS_KEY_SECRET = "jPDCKWXdH3OchgajkZN4uCcxgbBVpR"
SIGN_NAME = "速通互联验证码"
TEMPLATE_CODE = "100001"
PHONE = "13800138000"

def compute_signature(params: dict, secret: str) -> str:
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

async def test_send_sms():
    """测试发送短信"""
    print("=" * 60)
    print("测试阿里云短信认证服务 API")
    print("=" * 60)
    print()
    print(f"端点: https://dypnsapi.aliyuncs.com/")
    print(f"签名: {SIGN_NAME}")
    print(f"模板: {TEMPLATE_CODE}")
    print(f"手机号: {PHONE}")
    print()
    
    # 构建请求参数
    timestamp = datetime.utcnow().strftime("%Y-%m-%dT%H:%M:%SZ")
    nonce = str(uuid.uuid4())
    
    params = {
        "AccessKeyId": ACCESS_KEY_ID,
        "Action": "SendSmsVerifyCode",
        "Format": "JSON",
        "PhoneNumber": PHONE,
        "SignName": SIGN_NAME,
        "TemplateCode": TEMPLATE_CODE,
        "TemplateParam": json.dumps({"code": "##code##", "min": "5"}, separators=(',', ':')),
        "CodeLength": 6,
        "ValidTime": 300,
        "Interval": 60,
        "ReturnVerifyCode": "true",
        "SignatureMethod": "HMAC-SHA1",
        "SignatureNonce": nonce,
        "SignatureVersion": "1.0",
        "Timestamp": timestamp,
        "Version": "2017-05-25",
    }
    
    # 计算签名
    signature = compute_signature(params, ACCESS_KEY_SECRET)
    params["Signature"] = signature
    
    print("正在发送请求...")
    print()
    
    try:
        async with httpx.AsyncClient() as client:
            response = await client.get(
                "https://dypnsapi.aliyuncs.com/",
                params=params,
                timeout=15.0
            )
            result = response.json()
            
            print("响应:")
            print(json.dumps(result, indent=2, ensure_ascii=False))
            print()
            
            if result.get("Code") == "OK":
                print("✅ 发送成功!")
                verify_code = result.get("VerifyCode")
                if verify_code:
                    print(f"   验证码: {verify_code}")
            else:
                print("❌ 发送失败!")
                print(f"   错误码: {result.get('Code')}")
                print(f"   错误信息: {result.get('Message')}")
                
    except Exception as e:
        print(f"❌ 请求失败: {e}")
    
    print()
    print("=" * 60)

if __name__ == "__main__":
    asyncio.run(test_send_sms())
