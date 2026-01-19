#!/usr/bin/env python3
"""
网络诊断脚本 - 检查 V2EX 连接问题
"""
import sys
import asyncio
import httpx
from loguru import logger

async def test_connection():
    """测试各种连接方式"""
    
    print("=" * 60)
    print("V2EX 网络连接诊断")
    print("=" * 60)
    print()
    
    test_url = "https://www.v2ex.com/go/jobs"
    
    # 测试 1: 基本连接
    print("【测试 1】基本 HTTPS 连接")
    try:
        async with httpx.AsyncClient(timeout=10.0) as client:
            response = await client.get(test_url)
            print(f"✅ 成功！状态码: {response.status_code}")
            print(f"   响应大小: {len(response.text)} 字节")
    except Exception as e:
        print(f"❌ 失败: {type(e).__name__}")
        print(f"   错误详情: {str(e)}")
    print()
    
    # 测试 2: 禁用 SSL 验证
    print("【测试 2】禁用 SSL 验证")
    try:
        async with httpx.AsyncClient(timeout=10.0, verify=False) as client:
            response = await client.get(test_url)
            print(f"✅ 成功！状态码: {response.status_code}")
            print(f"   响应大小: {len(response.text)} 字节")
    except Exception as e:
        print(f"❌ 失败: {type(e).__name__}")
        print(f"   错误详情: {str(e)}")
    print()
    
    # 测试 3: 使用自定义 headers
    print("【测试 3】使用浏览器 User-Agent")
    headers = {
        "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
        "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,*/*;q=0.8",
        "Accept-Language": "zh-CN,zh;q=0.9,en;q=0.8",
        "Accept-Encoding": "gzip, deflate, br",
        "Connection": "keep-alive",
        "Upgrade-Insecure-Requests": "1",
    }
    try:
        async with httpx.AsyncClient(timeout=10.0, headers=headers, verify=False) as client:
            response = await client.get(test_url)
            print(f"✅ 成功！状态码: {response.status_code}")
            print(f"   响应大小: {len(response.text)} 字节")
    except Exception as e:
        print(f"❌ 失败: {type(e).__name__}")
        print(f"   错误详情: {str(e)}")
    print()
    
    # 测试 4: 测试详情页
    print("【测试 4】测试详情页连接")
    detail_url = "https://www.v2ex.com/t/1175466"
    try:
        async with httpx.AsyncClient(timeout=10.0, headers=headers, verify=False) as client:
            response = await client.get(detail_url)
            print(f"✅ 成功！状态码: {response.status_code}")
            print(f"   响应大小: {len(response.text)} 字节")
    except Exception as e:
        print(f"❌ 失败: {type(e).__name__}")
        print(f"   错误详情: {str(e)}")
    print()
    
    # 测试 5: 检查 SSL 信息
    print("【测试 5】SSL/TLS 信息")
    try:
        import ssl
        print(f"   OpenSSL 版本: {ssl.OPENSSL_VERSION}")
        print(f"   SSL 版本: {ssl.OPENSSL_VERSION_INFO}")
    except Exception as e:
        print(f"   无法获取 SSL 信息: {e}")
    print()
    
    print("=" * 60)
    print("诊断完成")
    print("=" * 60)

if __name__ == "__main__":
    asyncio.run(test_connection())
