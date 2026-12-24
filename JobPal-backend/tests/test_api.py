#!/usr/bin/env python3
"""
API 调用测试

运行: python3 -m tests.test_api
"""
import asyncio
import sys
import os
import json
import hmac
import hashlib
import base64
import urllib.parse
import uuid
from datetime import datetime

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


async def test_aliyun_sms_api():
    """直接测试阿里云短信认证服务 API 调用"""
    import httpx
    
    print("=" * 60)
    print("测试阿里云短信认证服务 API")
    print("=" * 60)
    
    # 配置
    ACCESS_KEY_ID = os.environ["ALIYUN_ACCESS_KEY_ID"]
    ACCESS_KEY_SECRET = os.environ["ALIYUN_ACCESS_KEY_SECRET"]
    SIGN_NAME = "速通互联验证码"
    TEMPLATE_CODE = "100001"
    PHONE = os.environ["TEST_SMS_PHONE"]
    
    def compute_signature(params: dict, secret: str) -> str:
        sorted_params = sorted(params.items())
        def encode(s):
            return urllib.parse.quote(str(s), safe='~')
        query_string = "&".join(f"{encode(k)}={encode(v)}" for k, v in sorted_params)
        string_to_sign = f"GET&{encode('/')}&{encode(query_string)}"
        key = (secret + "&").encode("utf-8")
        signature = hmac.new(key, string_to_sign.encode("utf-8"), hashlib.sha1).digest()
        return base64.b64encode(signature).decode("utf-8")
    
    print()
    print(f"端点: https://dypnsapi.aliyuncs.com/")
    print(f"签名: {SIGN_NAME}")
    print(f"模板: {TEMPLATE_CODE}")
    print(f"手机号: {PHONE}")
    print()
    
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
            else:
                print("❌ 发送失败!")
                print(f"   错误码: {result.get('Code')}")
                print(f"   错误信息: {result.get('Message')}")
                
    except Exception as e:
        print(f"❌ 请求失败: {e}")


async def test_local_api():
    """测试本地 API 端点"""
    import httpx
    
    print("=" * 60)
    print("测试本地 API")
    print("=" * 60)
    
    base_url = "http://localhost:8000/api"
    
    async with httpx.AsyncClient() as client:
        # 测试健康检查
        print("\n1. 测试健康检查 /api/health")
        try:
            response = await client.get(f"{base_url}/health", timeout=5.0)
            print(f"   状态码: {response.status_code}")
            print(f"   响应: {response.json()}")
        except Exception as e:
            print(f"   ❌ 错误: {e}")
        
        # 测试职位列表
        print("\n2. 测试职位列表 /api/jobs")
        try:
            response = await client.get(f"{base_url}/jobs", timeout=5.0)
            print(f"   状态码: {response.status_code}")
            data = response.json()
            print(f"   总数: {data.get('total', 0)}")
            if data.get('items'):
                print(f"   第一个职位: {data['items'][0].get('title')}")
        except Exception as e:
            print(f"   ❌ 错误: {e}")
        
        # 测试职位统计
        print("\n3. 测试职位统计 /api/jobs/stats")
        try:
            response = await client.get(f"{base_url}/jobs/stats", timeout=5.0)
            print(f"   状态码: {response.status_code}")
            print(f"   响应: {response.json()}")
        except Exception as e:
            print(f"   ❌ 错误: {e}")


def main():
    """主菜单"""
    print("\n" + "=" * 60)
    print("JobPal API 测试工具")
    print("=" * 60)
    print("""
选择要运行的测试:

  1. 测试阿里云短信 API
  2. 测试本地 API（需先启动服务）
  
  0. 退出
""")
    
    while True:
        try:
            choice = input("请选择 [0-2]: ").strip()
            
            if choice == "0":
                print("退出")
                break
            elif choice == "1":
                asyncio.run(test_aliyun_sms_api())
            elif choice == "2":
                asyncio.run(test_local_api())
            else:
                print("无效选择")
            
            print("\n")
        except KeyboardInterrupt:
            print("\n退出")
            break
        except Exception as e:
            print(f"\n❌ 错误: {e}")
            import traceback
            traceback.print_exc()


if __name__ == "__main__":
    if len(sys.argv) > 1:
        arg = sys.argv[1]
        if arg == "1" or arg == "sms":
            asyncio.run(test_aliyun_sms_api())
        elif arg == "2" or arg == "local":
            asyncio.run(test_local_api())
        else:
            print(f"未知参数: {arg}")
    else:
        main()

