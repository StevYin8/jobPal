#!/usr/bin/env python3
"""
自动获取 Eleduck Cookies（带自动验证）

这个脚本会：
1. 打开浏览器（非 headless）
2. 访问电鸭网站
3. 等待 Cloudflare 验证完成（可能需要手动点击）
4. 自动保存 cookies
5. 关闭浏览器

使用方法：
    python3 auto_get_cookies.py
"""
import asyncio
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))

from playwright.async_api import async_playwright
from loguru import logger


async def get_cookies_auto():
    """自动获取 cookies"""
    
    logger.info("=" * 60)
    logger.info("自动获取 Eleduck Cookies")
    logger.info("=" * 60)
    logger.info("")
    
    playwright = await async_playwright().start()
    
    try:
        # 启动浏览器（非 headless，让用户看到）
        logger.info("🌐 启动浏览器...")
        browser = await playwright.chromium.launch(
            headless=False,  # 非 headless 模式
            args=[
                "--disable-blink-features=AutomationControlled",
                "--disable-dev-shm-usage",
                "--no-sandbox",
            ]
        )
        
        context = await browser.new_context(
            user_agent="Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
            viewport={"width": 1920, "height": 1080},
            locale='zh-CN',
        )
        
        page = await context.new_page()
        
        # 访问电鸭
        url = "https://eleduck.com/jobs-channel"
        logger.info(f"📡 访问: {url}")
        logger.info("")
        logger.info("⏳ 等待页面加载...")
        logger.info("💡 如果出现 Cloudflare 验证，请手动完成")
        logger.info("💡 验证完成后，脚本会自动保存 cookies 并关闭")
        logger.info("")
        
        try:
            await page.goto(url, wait_until='domcontentloaded', timeout=30000)
        except Exception as e:
            logger.warning(f"页面加载超时: {e}")
        
        # 等待一段时间让用户完成验证
        logger.info("⏳ 等待 30 秒让 Cloudflare 验证完成...")
        logger.info("💡 如果看到验证页面，请点击验证")
        logger.info("")
        
        for i in range(30, 0, -5):
            await asyncio.sleep(5)
            
            # 检查是否还在验证页面
            title = await page.title()
            url_now = page.url
            
            if "verification" not in url_now.lower() and "challenge" not in url_now.lower():
                logger.info(f"✅ 验证完成！当前页面: {title}")
                break
            else:
                logger.info(f"⏳ 还剩 {i} 秒... (当前: {title})")
        
        # 最终检查
        final_url = page.url
        final_title = await page.title()
        
        if "verification" in final_url.lower() or "challenge" in final_url.lower():
            logger.warning("⚠️  似乎还在验证页面")
            logger.warning("⚠️  请手动完成验证，然后按 Enter 继续...")
            input()
        
        # 保存 cookies
        logger.info("")
        logger.info("💾 保存 cookies...")
        cookies = await context.cookies()
        
        cookies_file = "eleduck_cookies.json"
        with open(cookies_file, 'w') as f:
            json.dump(cookies, f, indent=2)
        
        logger.info(f"✅ Cookies 已保存到: {cookies_file}")
        logger.info(f"📝 共 {len(cookies)} 个 cookies")
        logger.info("")
        logger.info("=" * 60)
        logger.info("✅ 完成！现在可以运行爬虫了")
        logger.info("=" * 60)
        logger.info("")
        logger.info("运行爬虫:")
        logger.info("  python3 tests/scraper/test_scheduled_tasks.py eleduck")
        logger.info("")
        
        await browser.close()
        await playwright.stop()
        
    except Exception as e:
        logger.error(f"❌ 错误: {e}")
        import traceback
        traceback.print_exc()
        try:
            await browser.close()
            await playwright.stop()
        except:
            pass


if __name__ == "__main__":
    asyncio.run(get_cookies_auto())
