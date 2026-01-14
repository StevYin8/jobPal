#!/usr/bin/env python3
"""
短信功能测试集合

运行: python3 -m tests.test_sms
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


def check_sms_config():
    """检查阿里云短信配置"""
    print("=" * 60)
    print("阿里云短信配置检查")
    print("=" * 60)
    print()
    
    from app.config import get_settings
    settings = get_settings()
    
    # 检查AccessKey
    print("1. AccessKey配置:")
    if settings.aliyun_access_key_id:
        print(f"   ✅ AccessKey ID: {settings.aliyun_access_key_id[:10]}...")
    else:
        print("   ❌ AccessKey ID: 未配置")
    
    if settings.aliyun_access_key_secret:
        print(f"   ✅ AccessKey Secret: {settings.aliyun_access_key_secret[:10]}...")
    else:
        print("   ❌ AccessKey Secret: 未配置")
    
    print()
    
    # 检查签名
    print("2. 短信签名:")
    if settings.aliyun_sms_sign_name:
        print(f"   ✅ 签名名称: {settings.aliyun_sms_sign_name}")
    else:
        print("   ❌ 签名名称: 未配置")
    
    print()
    
    # 检查模板
    print("3. 短信模板:")
    if settings.aliyun_sms_template_code:
        template_code = settings.aliyun_sms_template_code
        print(f"   模板CODE: {template_code}")
        
        if template_code.startswith("SMS_"):
            print("   ✅ 格式正确（SMS_开头）")
        else:
            print("   ⚠️  格式可能不正确（应该以SMS_开头）")
    else:
        print("   ❌ 模板CODE: 未配置")
    
    print()
    
    # 检查DEBUG模式
    print("4. 运行模式:")
    debug_mode = os.environ.get("DEBUG", "false").lower() == "true"
    if debug_mode:
        print("   ⚠️  开发模式（DEBUG=true）")
        print("   说明: 使用固定验证码123456，不会真实发送短信")
    else:
        print("   ✅ 生产模式（DEBUG=false）")
        print("   说明: 会真实调用阿里云API发送短信")
    
    print()
    print("=" * 60)
    
    # 配置完整性检查
    all_configured = all([
        settings.aliyun_access_key_id,
        settings.aliyun_access_key_secret,
        settings.aliyun_sms_sign_name,
        settings.aliyun_sms_template_code
    ])
    
    if all_configured:
        print("✅ 配置完整")
    else:
        print("❌ 配置不完整，请检查 .env 文件")


async def test_send_sms_direct():
    """直接测试阿里云短信API（不经过服务层）"""
    print("=" * 60)
    print("测试阿里云短信认证服务 API")
    print("=" * 60)
    
    import httpx
    from app.config import get_settings
    settings = get_settings()
    
    ACCESS_KEY_ID = settings.aliyun_access_key_id
    ACCESS_KEY_SECRET = settings.aliyun_access_key_secret
    SIGN_NAME = settings.aliyun_sms_sign_name
    TEMPLATE_CODE = settings.aliyun_sms_template_code
    PHONE = "13800000000"
    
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


async def test_send_sms_service():
    """测试通过服务层发送短信"""
    print("=" * 60)
    print("短信发送测试（服务层）")
    print("=" * 60)
    print()
    
    from app.services.sms_service import SmsService
    from app.config import get_settings
    from sqlalchemy import create_engine
    from sqlalchemy.orm import sessionmaker
    
    settings = get_settings()
    
    print("当前配置:")
    print(f"  签名: {settings.aliyun_sms_sign_name}")
    print(f"  模板: {settings.aliyun_sms_template_code}")
    print(f"  DEBUG模式: {os.environ.get('DEBUG', 'false')}")
    print()
    
    test_phone = "13800000000"
    print(f"测试手机号: {test_phone}")
    print()
    
    engine = create_engine(settings.db_url)
    SessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)
    db = SessionLocal()
    
    try:
        sms_service = SmsService(db)
        
        can_send, wait_seconds = sms_service.can_send_code(test_phone)
        if not can_send:
            print(f"⚠️  频率限制: 需要等待 {wait_seconds} 秒")
            print()
        
        print("正在发送验证码...")
        success, message, code = await sms_service.send_code(test_phone, "127.0.0.1")
        
        print()
        print("=" * 60)
        if success:
            print("✅ 发送成功!")
            print(f"   消息: {message}")
            if code:
                print(f"   验证码: {code}")
        else:
            print("❌ 发送失败!")
            print(f"   错误: {message}")
        print("=" * 60)
        
    finally:
        db.close()


def main():
    """主菜单"""
    print("\n" + "=" * 60)
    print("JobPal 短信测试工具")
    print("=" * 60)
    print("""
选择要运行的测试:

  1. 检查短信配置
  2. 测试短信API（直接调用）
  3. 测试短信服务（通过服务层）
  
  0. 退出
""")
    
    while True:
        try:
            choice = input("请选择 [0-3]: ").strip()
            
            if choice == "0":
                print("退出")
                break
            elif choice == "1":
                check_sms_config()
            elif choice == "2":
                asyncio.run(test_send_sms_direct())
            elif choice == "3":
                asyncio.run(test_send_sms_service())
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
        if arg == "1" or arg == "config":
            check_sms_config()
        elif arg == "2" or arg == "direct":
            asyncio.run(test_send_sms_direct())
        elif arg == "3" or arg == "service":
            asyncio.run(test_send_sms_service())
        else:
            print(f"未知参数: {arg}")
            print("可用: 1/config, 2/direct, 3/service")
    else:
        main()

