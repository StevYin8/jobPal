#!/usr/bin/env python3
"""
检查电鸭招聘频道的页面结构
"""
import asyncio
from playwright.async_api import async_playwright

async def check_jobs_channel():
    """检查招聘频道页面结构"""
    
    async with async_playwright() as p:
        browser = await p.chromium.launch(
            headless=True,
            executable_path="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
        )
        
        context = await browser.new_context(
            user_agent="Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
            viewport={"width": 1920, "height": 1080},
            locale='zh-CN',
        )
        
        page = await context.new_page()
        
        print("=" * 80)
        print("检查电鸭招聘频道")
        print("=" * 80)
        
        # 先访问首页建立session
        print(f"\n1. 先访问首页...")
        await page.goto("https://eleduck.com", wait_until='domcontentloaded', timeout=30000)
        await asyncio.sleep(2)
        
        # 再访问招聘频道
        url = "https://eleduck.com/jobs-channel"
        print(f"\n2. 访问招聘频道: {url}")
        await page.goto(url, wait_until='domcontentloaded', timeout=30000)
        await asyncio.sleep(3)
        
        # 检查页面标题
        title = await page.title()
        print(f"页面标题: {title}")
        
        # 尝试不同的选择器
        selectors = [
            '.post-item',
            '.job-item',
            '.job-card',
            '[class*="post"]',
            '[class*="job"]',
            'article',
            '.card',
            '[class*="card"]',
        ]
        
        print("\n尝试不同的选择器:")
        print("-" * 80)
        
        for selector in selectors:
            try:
                elements = await page.query_selector_all(selector)
                print(f"  {selector:30} : 找到 {len(elements)} 个元素")
                
                if len(elements) > 0 and len(elements) < 100:
                    # 显示第一个元素的内容
                    first = elements[0]
                    text = await first.inner_text()
                    print(f"    第一个元素内容: {text[:100]}...")
            except Exception as e:
                print(f"  {selector:30} : 错误 - {e}")
        
        # 获取页面HTML保存
        html = await page.content()
        with open('jobs_channel_page.html', 'w', encoding='utf-8') as f:
            f.write(html)
        print(f"\n✓ 页面HTML已保存到: jobs_channel_page.html")
        
        print("\n" + "=" * 80)
        print("检查完成")
        print("=" * 80)
        
        await browser.close()

if __name__ == "__main__":
    asyncio.run(check_jobs_channel())
