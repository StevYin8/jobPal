#!/usr/bin/env python3
"""
手动获取电鸭 Cookies

这个脚本会：
1. 打开浏览器（可见）
2. 访问电鸭网站
3. 等待你手动完成 Cloudflare 验证
4. 保存 cookies 到 eleduck_cookies.json
5. 后续运行会自动加载这些 cookies
"""
import asyncio
import json
from playwright.async_api import async_playwright

async def get_cookies():
    """手动获取 cookies"""
    
    print("=" * 60)
    print("电鸭 Cookies 获取工具")
    print("=" * 60)
    
    playwright = await async_playwright().start()
    
    # 使用系统 Chrome
    browser = await playwright.chromium.launch(
        headless=False,
        executable_path="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
        args=[
            "--disable-blink-features=AutomationControlled",
        ]
    )
    
    context = await browser.new_context(
        user_agent="Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
        viewport={"width": 1920, "height": 1080},
        locale='zh-CN',
    )
    
    # 注入反检测脚本
    await context.add_init_script("""
        Object.defineProperty(navigator, 'webdriver', {
            get: () => undefined
        });
        
        Object.defineProperty(navigator, 'plugins', {
            get: () => [1, 2, 3, 4, 5]
        });
        
        delete window.cdc_adoQpoasnfa76pfcZLmcfl_Array;
        delete window.cdc_adoQpoasnfa76pfcZLmcfl_Promise;
        delete window.cdc_adoQpoasnfa76pfcZLmcfl_Symbol;
    """)
    
    page = await context.new_page()
    
    print("\n1. 正在打开电鸭网站...")
    print("   URL: https://eleduck.com/jobs-channel")
    
    # 访问首页
    await page.goto("https://eleduck.com", wait_until='domcontentloaded')
    await asyncio.sleep(2)
    
    # 访问招聘页
    await page.goto("https://eleduck.com/jobs-channel", wait_until='domcontentloaded')
    
    print("\n2. 浏览器已打开！")
    print("=" * 60)
    print("请按照以下步骤操作：")
    print("=" * 60)
    print("1. 如果看到 Cloudflare 验证框，请手动点击复选框")
    print("2. 等待验证通过（通常 1-2 秒）")
    print("3. 确认页面显示招聘列表")
    print("4. 回到终端，按 Enter 键保存 cookies")
    print("=" * 60)
    
    input("\n按 Enter 键保存 cookies...")
    
    # 保存 cookies
    cookies = await context.cookies()
    
    with open('eleduck_cookies.json', 'w', encoding='utf-8') as f:
        json.dump(cookies, f, indent=2, ensure_ascii=False)
    
    print(f"\n✅ 成功保存 {len(cookies)} 个 cookies 到 eleduck_cookies.json")
    print("\n现在可以运行测试了：")
    print("   python3 tests/scraper/test_scheduled_tasks.py eleduck")
    print("\n这些 cookies 会自动加载，跳过 Cloudflare 验证！")
    
    await browser.close()
    await playwright.stop()

if __name__ == "__main__":
    asyncio.run(get_cookies())
