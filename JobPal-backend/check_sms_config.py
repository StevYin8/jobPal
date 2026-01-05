#!/usr/bin/env python3
"""
检查阿里云短信配置
"""
import sys
import os

# 添加项目路径
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from app.config import get_settings

def main():
    print("=" * 60)
    print("阿里云短信配置检查")
    print("=" * 60)
    print()
    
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
        
        # 检查格式
        if template_code.startswith("SMS_"):
            print("   ✅ 格式正确（SMS_开头）")
        else:
            print("   ⚠️  格式可能不正确（应该以SMS_开头）")
            print("   建议: 从阿里云控制台复制完整的模板CODE")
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
        print()
        print("下一步:")
        print("1. 确保签名和模板在阿里云控制台已审核通过")
        print("2. 访问: https://dysms.console.aliyun.com/")
        print("3. 检查签名管理和模板管理")
        print("4. 测试发送: curl -X POST http://localhost:8000/api/auth/send-code \\")
        print("              -H 'Content-Type: application/json' \\")
        print("              -d '{\"phone\":\"13800138000\"}'")
    else:
        print("❌ 配置不完整")
        print()
        print("请在 .env 文件中配置以下变量:")
        if not settings.aliyun_access_key_id:
            print("- ALIYUN_ACCESS_KEY_ID")
        if not settings.aliyun_access_key_secret:
            print("- ALIYUN_ACCESS_KEY_SECRET")
        if not settings.aliyun_sms_sign_name:
            print("- ALIYUN_SMS_SIGN_NAME")
        if not settings.aliyun_sms_template_code:
            print("- ALIYUN_SMS_TEMPLATE_CODE")
        print()
        print("参考文档: SMS_TEMPLATE_FIX.md")
    
    print("=" * 60)

if __name__ == "__main__":
    main()
