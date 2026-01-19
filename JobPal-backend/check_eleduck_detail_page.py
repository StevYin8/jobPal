#!/usr/bin/env python3
"""
检查电鸭详情页的HTML结构
"""
import asyncio
from playwright.async_api import async_playwright

async def check_detail_page():
    """检查详情页结构"""
    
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
        print("检查电鸭详情页结构")
        print("=" * 80)
        
        # 先访问首页
        await page.goto("https://eleduck.com", wait_until='domcontentloaded', timeout=30000)
        await asyncio.sleep(1)
        
        # 访问一个具体的职位详情页
        url = "https://eleduck.com/tposts/98fnqW"
        print(f"\n访问详情页: {url}")
        await page.goto(url, wait_until='domcontentloaded', timeout=30000)
        await asyncio.sleep(3)
        
        # 检查页面标题
        title = await page.title()
        print(f"页面标题: {title}")
        
        # 尝试不同的选择器
        selectors = {
            'h1': 'h1',
            '.post-title': '.post-title',
            '.title': '.title',
            '[class*="title"]': '[class*="title"]',
            '.post-content': '.post-content',
            '.content': '.content',
            '[class*="content"]': '[class*="content"]',
            '.body': '.body',
            '[class*="body"]': '[class*="body"]',
        }
        
        print("\n尝试不同的选择器:")
        print("-" * 80)
        
        for name, selector in selectors.items():
            try:
                elements = await page.query_selector_all(selector)
                print(f"\n{name:30} : 找到 {len(elements)} 个元素")
                
                if len(elements) > 0:
                    first = elements[0]
                    text = await first.inner_text()
                    print(f"  第一个元素内容: {text[:150]}...")
            except Exception as e:
                print(f"{name:30} : 错误 - {e}")
        
        # 获取页面HTML保存
        html = await page.content()
        with open('eleduck_detail_page.html', 'w', encoding='utf-8') as f:
            f.write(html)
        print(f"\n✓ 页面HTML已保存到: eleduck_detail_page.html")
        
        await browser.close()

if __name__ == "__main__":
    asyncio.run(check_detail_page())
