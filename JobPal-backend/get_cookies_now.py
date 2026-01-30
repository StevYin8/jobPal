#!/usr/bin/env python3
"""
快速获取电鸭 Cookies
"""
import asyncio
import json
import os
from playwright.async_api import async_playwright
from loguru import logger

COOKIES_FILE = "eleduck_cookies.json"


async def main():
    """获取 cookies"""
    logger.info("=" * 70)
    logger.info("电鸭 Cookies 获取工具")
    logger.info("=" * 70)
    logger.info("\n步骤：")
    logger.info("  1. 浏览器会自动打开电鸭网站")
    logger.info("  2. 如果出现 Cloudflare 验证，请手动点击验证框")
    logger.info("  3. 等待页面加载完成（看到职位列表）")
    logger.info("  4. Cookies 会自动保存\n")
    
    async with async_playwright() as p:
        # 启动浏览器（非 headless）
        browser = await p.chromium.launch(
            headless=False,
            args=[
                "--disable-blink-features=AutomationControlled",
                "--no-sandbox",
            ]
        )
        
        # 创建上下文
        context = await browser.new_context(
            user_agent="Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
            viewport={"width": 1920, "height": 1080},
            locale='zh-CN',
        )
        
        # 创建页面
        page = await context.new_page()
        
        # 添加反检测脚本
        await page.add_init_script("""
            Object.defineProperty(navigator, 'webdriver', {
                get: () => undefined
            });
        """)
        
        try:
            logger.info("🌐 正在访问电鸭网站...")
            logger.info("⏳ 如果出现 Cloudflare 验证，请手动完成验证\n")
            
            # 访问网站
            await page.goto('https://eleduck.com/jobs-channel', timeout=60000)
            
            # 等待用户手动完成验证
            logger.info("⏳ 等待页面加载...")
            logger.info("💡 如果看到验证框，请点击完成验证\n")
            
            # 尝试等待职位列表出现（最多 120 秒）
            try:
                await page.wait_for_selector('.post-item', timeout=120000)
                logger.info("✅ 页面加载成功！\n")
                
                # 保存 cookies
                cookies = await context.cookies()
                with open(COOKIES_FILE, 'w') as f:
                    json.dump(cookies, f, indent=2)
                logger.info(f"✅ Cookies 已保存到 {COOKIES_FILE}\n")
                
                # 提取一些职位验证
                posts = await page.query_selector_all('.post-item')
                logger.info(f"✅ 找到 {len(posts)} 个职位\n")
                
                # 显示前 3 个职位标题
                logger.info("前 3 个职位：")
                for i, post in enumerate(posts[:3], 1):
                    try:
                        title_elem = await post.query_selector('.post-title a')
                        if title_elem:
                            title = await title_elem.inner_text()
                            logger.info(f"  {i}. {title[:60]}...")
                    except:
                        pass
                
                logger.info("\n" + "=" * 70)
                logger.info("✅ 成功！Cookies 已保存")
                logger.info("=" * 70)
                logger.info("\n下一步：")
                logger.info("  运行测试: python3 test_eleduck_with_cookies.py")
                
            except Exception as e:
                logger.error(f"\n❌ 等待超时或出错: {e}")
                logger.info("\n💡 提示：")
                logger.info("  1. 确保手动完成了 Cloudflare 验证")
                logger.info("  2. 等待页面完全加载")
                logger.info("  3. 如果一直卡住，关闭浏览器重试")
            
            # 保持浏览器打开 5 秒
            await asyncio.sleep(5)
            
        finally:
            await browser.close()


if __name__ == "__main__":
    asyncio.run(main())
