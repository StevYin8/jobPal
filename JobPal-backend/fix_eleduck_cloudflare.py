#!/usr/bin/env python3
"""
修复电鸭 Cloudflare 验证问题

方案：使用 playwright-stealth + 手动验证 + cookies 保存
"""
import asyncio
import json
import os
from pathlib import Path
from playwright.async_api import async_playwright
from loguru import logger

COOKIES_FILE = "eleduck_cookies.json"


async def save_cookies(context):
    """保存 cookies 到文件"""
    cookies = await context.cookies()
    with open(COOKIES_FILE, 'w') as f:
        json.dump(cookies, f, indent=2)
    logger.info(f"✅ Cookies 已保存到 {COOKIES_FILE}")


async def load_cookies(context):
    """从文件加载 cookies"""
    if not os.path.exists(COOKIES_FILE):
        return False
    
    try:
        with open(COOKIES_FILE, 'r') as f:
            cookies = json.load(f)
        await context.add_cookies(cookies)
        logger.info(f"✅ Cookies 已从 {COOKIES_FILE} 加载")
        return True
    except Exception as e:
        logger.warning(f"加载 cookies 失败: {e}")
        return False


async def manual_solve_cloudflare():
    """
    手动解决 Cloudflare 验证并保存 cookies
    
    使用方法：
    1. 运行此脚本
    2. 浏览器会自动打开电鸭网站
    3. 手动完成 Cloudflare 验证（点击验证框）
    4. 等待页面加载完成
    5. Cookies 会自动保存
    """
    async with async_playwright() as p:
        # 启动浏览器（非 headless 模式）
        browser = await p.chromium.launch(
            headless=False,
            args=[
                "--disable-blink-features=AutomationControlled",
                "--disable-dev-shm-usage",
                "--no-sandbox",
                "--disable-setuid-sandbox",
                "--disable-gpu",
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
            
            Object.defineProperty(navigator, 'plugins', {
                get: () => [1, 2, 3, 4, 5]
            });
            
            Object.defineProperty(navigator, 'languages', {
                get: () => ['zh-CN', 'zh', 'en']
            });
            
            window.chrome = {
                runtime: {}
            };
        """)
        
        logger.info("🌐 正在访问电鸭网站...")
        logger.info("⏳ 如果出现 Cloudflare 验证，请手动完成验证")
        
        try:
            # 访问网站
            await page.goto('https://eleduck.com/jobs-channel', wait_until='domcontentloaded', timeout=60000)
            
            # 等待用户手动完成验证
            logger.info("⏳ 等待页面加载...")
            
            # 尝试等待职位列表出现（最多 120 秒）
            try:
                await page.wait_for_selector('.post-item', timeout=120000)
                logger.info("✅ 页面加载成功！")
                
                # 保存 cookies
                await save_cookies(context)
                
                # 提取一些职位验证
                posts = await page.query_selector_all('.post-item')
                logger.info(f"✅ 找到 {len(posts)} 个职位")
                
                # 显示前 3 个职位标题
                for i, post in enumerate(posts[:3]):
                    try:
                        title_elem = await post.query_selector('.post-title a')
                        if title_elem:
                            title = await title_elem.inner_text()
                            logger.info(f"  {i+1}. {title[:50]}...")
                    except:
                        pass
                
            except Exception as e:
                logger.error(f"❌ 等待超时或出错: {e}")
                logger.info("💡 提示：请确保手动完成了 Cloudflare 验证")
            
            # 保持浏览器打开 5 秒，让用户看到结果
            await asyncio.sleep(5)
            
        finally:
            await browser.close()


async def test_with_cookies():
    """使用保存的 cookies 测试访问"""
    if not os.path.exists(COOKIES_FILE):
        logger.error(f"❌ Cookies 文件不存在: {COOKIES_FILE}")
        logger.info("💡 请先运行 manual_solve_cloudflare() 获取 cookies")
        return
    
    async with async_playwright() as p:
        browser = await p.chromium.launch(
            headless=False,  # 可以改为 True 测试 headless 模式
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
        
        # 加载 cookies
        await load_cookies(context)
        
        page = await context.new_page()
        
        # 添加反检测脚本
        await page.add_init_script("""
            Object.defineProperty(navigator, 'webdriver', {
                get: () => undefined
            });
        """)
        
        try:
            logger.info("🌐 使用 cookies 访问电鸭...")
            await page.goto('https://eleduck.com/jobs-channel', wait_until='domcontentloaded', timeout=30000)
            
            # 等待职位列表
            await page.wait_for_selector('.post-item', timeout=30000)
            
            posts = await page.query_selector_all('.post-item')
            logger.info(f"✅ 成功！找到 {len(posts)} 个职位")
            
            # 显示前 5 个职位
            for i, post in enumerate(posts[:5]):
                try:
                    title_elem = await post.query_selector('.post-title a')
                    if title_elem:
                        title = await title_elem.inner_text()
                        href = await title_elem.get_attribute('href')
                        logger.info(f"  {i+1}. {title[:60]}...")
                        logger.info(f"     URL: https://eleduck.com{href}")
                except:
                    pass
            
            await asyncio.sleep(3)
            
        except Exception as e:
            logger.error(f"❌ 访问失败: {e}")
            logger.info("💡 Cookies 可能已过期，请重新运行 manual_solve_cloudflare()")
        
        finally:
            await browser.close()


async def main():
    """主函数"""
    import sys
    
    if len(sys.argv) > 1 and sys.argv[1] == 'test':
        # 测试模式：使用已保存的 cookies
        await test_with_cookies()
    else:
        # 默认模式：手动解决验证并保存 cookies
        await manual_solve_cloudflare()


if __name__ == "__main__":
    print("""
╔══════════════════════════════════════════════════════════════╗
║          电鸭 Cloudflare 验证解决工具                        ║
╠══════════════════════════════════════════════════════════════╣
║  使用方法：                                                  ║
║  1. 首次运行: python fix_eleduck_cloudflare.py              ║
║     - 浏览器会自动打开                                       ║
║     - 手动完成 Cloudflare 验证                              ║
║     - Cookies 会自动保存                                    ║
║                                                              ║
║  2. 测试 cookies: python fix_eleduck_cloudflare.py test    ║
║     - 使用保存的 cookies 访问                               ║
║                                                              ║
║  3. Cookies 保存在: eleduck_cookies.json                    ║
╚══════════════════════════════════════════════════════════════╝
    """)
    
    asyncio.run(main())
