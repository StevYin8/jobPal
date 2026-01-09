#!/usr/bin/env python3
"""
本地测试短信发送功能
"""
import asyncio
import sys
import os

# 添加项目路径
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from app.services.sms_service import SmsService
from app.config import get_settings
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

settings = get_settings()

# 创建数据库会话
engine = create_engine(settings.db_url)
SessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)

async def test_send_sms():
    """测试发送短信"""
    print("=" * 60)
    print("短信发送测试")
    print("=" * 60)
    print()
    
    # 显示配置
    print("当前配置:")
    print(f"  签名: {settings.aliyun_sms_sign_name}")
    print(f"  模板: {settings.aliyun_sms_template_code}")
    print(f"  DEBUG模式: {os.environ.get('DEBUG', 'false')}")
    print()
    
    # 测试手机号
    test_phone = "13800000000"
    print(f"测试手机号: {test_phone}")
    print()
    
    # 创建服务
    db = SessionLocal()
    try:
        sms_service = SmsService(db)
        
        # 检查频率限制
        can_send, wait_seconds = sms_service.can_send_code(test_phone)
        if not can_send:
            print(f"⚠️  频率限制: 需要等待 {wait_seconds} 秒")
            print()
        
        # 发送验证码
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

if __name__ == "__main__":
    asyncio.run(test_send_sms())
