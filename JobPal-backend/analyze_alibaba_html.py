#!/usr/bin/env python3
"""
分析阿里巴巴页面HTML，找出正确的选择器
"""
import asyncio
from playwright.async_api import async_playwright
from bs4 import BeautifulSoup

async def analyze():
    async with async_playwright() as p:
        browser = await p.chromium.launch(headless=True)
        page = await browser.new_page()
        
        url = "https://careers.aliyun.com/campus/position-list?campusType=freshman&lang=zh"
        print(f"访问: {url}\n")
        
        await page.goto(url, wait_until="networkidle")
        await asyncio.sleep(5)
        
        # 滚动加载
        for i in range(2):
            await page.evaluate("window.scrollTo(0, document.body.scrollHeight)")
            await asyncio.sleep(2)
        
        content = await page.content()
        soup = BeautifulSoup(content, 'html.parser')
        
        # 保存HTML
        with open("alibaba_page.html", "w", encoding="utf-8") as f:
            f.write(content)
        print("✅ HTML已保存到 alibaba_page.html\n")
        
        print("="*60)
        print("分析页面结构")
        print("="*60)
        
        # 查找包含"阿里云智能工程师"的元素
        target_text = "阿里云智能工程师"
        elements_with_text = soup.find_all(string=lambda text: text and target_text in text)
        
        if elements_with_text:
            print(f"\n✅ 找到包含'{target_text}'的元素: {len(elements_with_text)}个\n")
            
            for i, text_node in enumerate(elements_with_text[:3], 1):
                parent = text_node.parent
                print(f"[{i}] 父元素: <{parent.name}>")
                print(f"    class: {parent.get('class', [])}")
                print(f"    id: {parent.get('id', 'N/A')}")
                
                # 向上找3层
                for level in range(1, 4):
                    parent = parent.parent if parent.parent else None
                    if parent:
                        print(f"    祖先{level}: <{parent.name}> class={parent.get('class', [])}")
                print()
        else:
            print(f"❌ 未找到包含'{target_text}'的元素")
        
        # 尝试各种选择器
        print("\n" + "="*60)
        print("测试各种选择器")
        print("="*60 + "\n")
        
        selectors = [
            ("div[class*='Card']", "职位卡片（Card）"),
            ("div[class*='card']", "职位卡片（card）"),
            ("div[class*='position']", "职位（position）"),
            ("div[class*='job']", "职位（job）"),
            ("li[class*='item']", "列表项（item）"),
            ("[class*='Position']", "任意Position元素"),
            ("[class*='Job']", "任意Job元素"),
            ("div[class*='list'] > div", "列表容器的直接子元素"),
            ("div[class*='List'] > div", "列表容器的直接子元素（大写）"),
        ]
        
        for selector, desc in selectors:
            try:
                elements = soup.select(selector)
                print(f"{desc:30} | {selector:40} | 找到 {len(elements):3} 个")
                
                if elements and len(elements) > 5:
                    # 显示第一个元素的文本
                    first_text = elements[0].get_text(strip=True)[:50]
                    print(f"{'':30} | 第1个: {first_text}")
            except Exception as e:
                print(f"{desc:30} | {selector:40} | 错误: {e}")
        
        await browser.close()
        
        print("\n" + "="*60)
        print("建议")
        print("="*60)
        print("\n1. 查看 alibaba_page.html 文件")
        print("2. 搜索'阿里云智能工程师'，查看其父元素的class")
        print("3. 更新配置中的 job_item_selector")

if __name__ == "__main__":
    asyncio.run(analyze())
