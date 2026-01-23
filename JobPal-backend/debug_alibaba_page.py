#!/usr/bin/env python3
"""
调试阿里巴巴页面结构
"""
import asyncio
from playwright.async_api import async_playwright

async def debug_page():
    async with async_playwright() as p:
        browser = await p.chromium.launch(headless=False)
        page = await browser.new_page()
        
        url = "https://careers.aliyun.com/campus/position-list?campusType=freshman&lang=zh"
        print(f"访问: {url}")
        
        await page.goto(url, wait_until="networkidle")
        await asyncio.sleep(5)  # 等待页面完全加载
        
        # 滚动加载更多
        for i in range(3):
            await page.evaluate("window.scrollTo(0, document.body.scrollHeight)")
            await asyncio.sleep(2)
        
        print("\n" + "="*60)
        print("查找可能的职位列表容器")
        print("="*60)
        
        # 尝试各种选择器
        selectors = [
            "li[class*='item']",
            "div[class*='job']",
            "div[class*='position']",
            "div[class*='card']",
            "div[class*='list']",
            ".job-list",
            ".position-list",
            "[class*='JobCard']",
            "[class*='PositionCard']",
        ]
        
        for selector in selectors:
            try:
                elements = await page.query_selector_all(selector)
                if elements:
                    print(f"\n✅ {selector}: 找到 {len(elements)} 个元素")
                    
                    # 显示前3个元素的文本
                    for i, el in enumerate(elements[:3], 1):
                        text = await el.inner_text()
                        text = text.replace('\n', ' ').strip()[:100]
                        print(f"   [{i}] {text}")
            except Exception as e:
                print(f"❌ {selector}: {e}")
        
        print("\n" + "="*60)
        print("保存页面HTML")
        print("="*60)
        
        content = await page.content()
        with open("alibaba_position_list.html", "w", encoding="utf-8") as f:
            f.write(content)
        print("✅ 已保存到 alibaba_position_list.html")
        
        print("\n按回车关闭浏览器...")
        input()
        
        await browser.close()

if __name__ == "__main__":
    asyncio.run(debug_page())
