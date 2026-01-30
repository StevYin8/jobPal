#!/usr/bin/env python3
"""调试电鸭页面加载"""
import asyncio
from playwright.async_api import async_playwright

async def debug():
    """调试页面加载"""
    async with async_playwright() as p:
        browser = await p.chromium.launch(
            headless=False,  # 显示浏览器，方便调试
            executable_path="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
        )
        
        context = await browser.new_context(
            user_agent="Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
            viewport={"width": 1920, "height": 1080},
            locale='zh-CN',
        )
        
        page = await context.new_page()
        
        print("1. 访问首页...")
        await page.goto("https://eleduck.com", wait_until='domcontentloaded', timeout=30000)
        await asyncio.sleep(2)
        
        print("2. 访问招聘频道...")
        await page.goto("https://eleduck.com/jobs-channel", wait_until='domcontentloaded', timeout=30000)
        await asyncio.sleep(3)
        
        print("3. 检查页面内容...")
        
        # 检查 .post-item 是否存在
        try:
            await page.wait_for_selector('.post-item', timeout=5000)
            post_items = await page.query_selector_all('.post-item')
            print(f"   ✅ 找到 {len(post_items)} 个 .post-item")
        except Exception as e:
            print(f"   ❌ 找不到 .post-item: {e}")
            
            # 保存页面 HTML
            html = await page.content()
            with open('debug_page.html', 'w', encoding='utf-8') as f:
                f.write(html)
            print("   已保存页面到 debug_page.html")
            
            # 截图
            await page.screenshot(path='debug_page.png')
            print("   已保存截图到 debug_page.png")
        
        # 检查第一个 post-item 的结构
        if post_items:
            first_item = post_items[0]
            
            # 检查 .post-title a
            title_link = await first_item.query_selector('.post-title a')
            if title_link:
                title = await title_link.inner_text()
                href = await title_link.get_attribute('href')
                print(f"   ✅ 第一个职位:")
                print(f"      标题: {title[:50]}...")
                print(f"      链接: {href}")
            else:
                print(f"   ❌ 找不到 .post-title a")
                
                # 打印第一个元素的 HTML
                html = await first_item.inner_html()
                print(f"   第一个 .post-item 的 HTML:")
                print(html[:500])
        
        print("\n等待 10 秒，你可以手动检查浏览器...")
        await asyncio.sleep(10)
        
        await browser.close()

if __name__ == "__main__":
    asyncio.run(debug())
