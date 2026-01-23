#!/usr/bin/env python3
"""快速检查阿里云招聘页面结构"""
import sys
import asyncio
from pathlib import Path

# 添加项目路径
sys.path.insert(0, str(Path(__file__).parent))

from playwright.async_api import async_playwright

async def main():
    url = "https://careers.aliyun.com/campus/position-list?campusType=freshman&lang=zh"
    
    async with async_playwright() as p:
        browser = await p.chromium.launch(headless=True)
        page = await browser.new_page()
        
        print(f"🌐 访问: {url}\n")
        await page.goto(url, wait_until="networkidle", timeout=30000)
        await asyncio.sleep(5)
        
        # 滚动加载
        print("📜 滚动页面...")
        for i in range(2):
            await page.evaluate("window.scrollTo(0, document.body.scrollHeight)")
            await asyncio.sleep(2)
        
        print("\n" + "="*70)
        print("🔍 测试各种选择器")
        print("="*70 + "\n")
        
        selectors = [
            ("div[class*='Card']", "Card类"),
            ("div[class*='card']", "card类"),
            ("div[class*='position']", "position类"),
            ("div[class*='job']", "job类"),
            ("li[class*='item']", "item类"),
            ("div[class*='Item']", "Item类"),
            (".item-container", "item-container类"),
            ("div[class*='list'] > div", "list子元素"),
            ("div[class*='List'] > div", "List子元素"),
        ]
        
        for selector, desc in selectors:
            try:
                elements = await page.query_selector_all(selector)
                count = len(elements)
                print(f"{desc:20} | {selector:35} | {count:3} 个")
                
                if count > 0 and count < 100:
                    # 显示前3个元素的文本
                    for i, el in enumerate(elements[:3], 1):
                        text = await el.inner_text()
                        text = text.replace('\n', ' ').strip()[:80]
                        print(f"{'':20} | [{i}] {text}")
                    print()
            except Exception as e:
                print(f"{desc:20} | {selector:35} | 错误: {e}\n")
        
        # 保存HTML
        print("="*70)
        print("💾 保存HTML")
        print("="*70 + "\n")
        
        content = await page.content()
        filename = "alibaba_careers_page.html"
        with open(filename, "w", encoding="utf-8") as f:
            f.write(content)
        print(f"✅ 已保存到: {filename}")
        
        # 搜索特定文本
        print("\n" + "="*70)
        print("🔎 搜索职位标题")
        print("="*70 + "\n")
        
        keywords = ["工程师", "开发", "算法", "运维"]
        for keyword in keywords:
            elements = await page.query_selector_all(f"text=/{keyword}/")
            print(f"包含'{keyword}': {len(elements)} 个")
        
        await browser.close()
        print("\n✅ 完成")

if __name__ == "__main__":
    asyncio.run(main())
