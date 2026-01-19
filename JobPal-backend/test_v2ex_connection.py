#!/usr/bin/env python3
"""
测试 V2EX 连接问题
"""
import asyncio
import httpx
from loguru import logger

async def test_v2ex_connection():
    """测试不同的连接配置"""
    
    url = "https://www.v2ex.com/go/jobs"
    
    headers = {
        "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
        "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,*/*;q=0.8",
        "Accept-Language": "zh-CN,zh;q=0.9,en;q=0.8",
        "Referer": "https://www.v2ex.com/",
    }
    
    # 测试1: 基本连接（禁用SSL验证）
    logger.info("=" * 60)
    logger.info("测试1: 基本连接（禁用SSL验证）")
    logger.info("=" * 60)
    try:
        async with httpx.AsyncClient(
            headers=headers,
            timeout=30.0,
            follow_redirects=True,
            verify=False
        ) as client:
            response = await client.get(url)
            logger.info(f"✅ 成功! Status: {response.status_code}")
            logger.info(f"Content length: {len(response.text)}")
            logger.info(f"Headers: {dict(response.headers)}")
    except Exception as e:
        logger.error(f"❌ 失败: {type(e).__name__}: {e}", exc_info=True)
    
    await asyncio.sleep(2)
    
    # 测试2: 启用SSL验证
    logger.info("\n" + "=" * 60)
    logger.info("测试2: 启用SSL验证")
    logger.info("=" * 60)
    try:
        async with httpx.AsyncClient(
            headers=headers,
            timeout=30.0,
            follow_redirects=True,
            verify=True
        ) as client:
            response = await client.get(url)
            logger.info(f"✅ 成功! Status: {response.status_code}")
            logger.info(f"Content length: {len(response.text)}")
    except Exception as e:
        logger.error(f"❌ 失败: {type(e).__name__}: {e}", exc_info=True)
    
    await asyncio.sleep(2)
    
    # 测试3: 更长的超时时间
    logger.info("\n" + "=" * 60)
    logger.info("测试3: 更长的超时时间（60秒）")
    logger.info("=" * 60)
    try:
        async with httpx.AsyncClient(
            headers=headers,
            timeout=60.0,
            follow_redirects=True,
            verify=False
        ) as client:
            response = await client.get(url)
            logger.info(f"✅ 成功! Status: {response.status_code}")
            logger.info(f"Content length: {len(response.text)}")
    except Exception as e:
        logger.error(f"❌ 失败: {type(e).__name__}: {e}", exc_info=True)
    
    await asyncio.sleep(2)
    
    # 测试4: HTTP/1.1 only
    logger.info("\n" + "=" * 60)
    logger.info("测试4: 强制使用 HTTP/1.1")
    logger.info("=" * 60)
    try:
        async with httpx.AsyncClient(
            headers=headers,
            timeout=30.0,
            follow_redirects=True,
            verify=False,
            http2=False
        ) as client:
            response = await client.get(url)
            logger.info(f"✅ 成功! Status: {response.status_code}")
            logger.info(f"Content length: {len(response.text)}")
    except Exception as e:
        logger.error(f"❌ 失败: {type(e).__name__}: {e}", exc_info=True)
    
    await asyncio.sleep(2)
    
    # 测试5: 不使用代理，简单配置
    logger.info("\n" + "=" * 60)
    logger.info("测试5: 最简单配置")
    logger.info("=" * 60)
    try:
        async with httpx.AsyncClient() as client:
            response = await client.get(url, timeout=30.0)
            logger.info(f"✅ 成功! Status: {response.status_code}")
            logger.info(f"Content length: {len(response.text)}")
    except Exception as e:
        logger.error(f"❌ 失败: {type(e).__name__}: {e}", exc_info=True)
    
    # 测试6: 使用 requests 库作为对比
    logger.info("\n" + "=" * 60)
    logger.info("测试6: 使用 requests 库（同步）")
    logger.info("=" * 60)
    try:
        import requests
        response = requests.get(url, headers=headers, timeout=30, verify=False)
        logger.info(f"✅ 成功! Status: {response.status_code}")
        logger.info(f"Content length: {len(response.text)}")
    except Exception as e:
        logger.error(f"❌ 失败: {type(e).__name__}: {e}", exc_info=True)

if __name__ == "__main__":
    logger.info("开始测试 V2EX 连接...")
    asyncio.run(test_v2ex_connection())
    logger.info("\n测试完成!")
