#!/usr/bin/env python3
"""
检查电鸭网站结构，确认招聘分类是否正确
"""
import asyncio
from playwright.async_api import async_playwright

async def check_eleduck_structure():
    """检查电鸭网站的分类结构"""
    
    async with async_playwright() as p:
        # 启动浏览器
        browser = await p.chromium.launch(
            headless=False,  # 显示浏览器窗口
            executable_path="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
        )
        
        context = await browser.new_context(
            user_agent="Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36"
        )
        
        page = await context.new_page()
        
        print("=" * 60)
        print("检查电鸭网站结构")
        print("=" * 60)
        print()
        
        # 访问首页
        print("1. 访问电鸭首页...")
        await page.goto("https://eleduck.com", wait_until='domcontentloaded')
        await asyncio.sleep(2)
        
        # 查找所有分类链接
        print("\n2. 查找所有分类...")
        categories = await page.query_selector_all('a[href*="/categories/"]')
        
        print(f"\n找到 {len(categories)} 个分类链接：")
        print("-" * 60)
        
        for cat in categories[:10]:  # 只显示前10个
            text = await cat.inner_text()
            href = await cat.get_attribute('href')
            print(f"  - {text.strip():20} | {href}")
        
        # 访问招聘分类
        print("\n3. 访问招聘分类 (categories/1)...")
        await page.goto("https://eleduck.com/categories/1", wait_until='domcontentloaded')
        await asyncio.sleep(3)
        
        # 检查页面标题
        title = await page.title()
        print(f"   页面标题: {title}")
        
        # 检查是否有分类名称显示
        category_name = await page.query_selector('h1, .category-name, [class*="category"]')
        if category_name:
            name_text = await category_name.inner_text()
            print(f"   分类名称: {name_text}")
        
        # 提取前5个帖子
        print("\n4. 提取前5个帖子...")
        print("-" * 60)
        
        posts = await page.query_selector_all('.post-item')
        print(f"   找到 {len(posts)} 个帖子")
        
        for i, post in enumerate(posts[:5], 1):
            # 提取标题
            link = await post.query_selector('a[href*="/posts/"]')
            if link:
                title = await link.inner_text()
                href = await link.get_attribute('href')
                
                # 检查是否有标签
                tags = await post.query_selector_all('.tag, [class*="tag"]')
                tag_texts = []
                for tag in tags:
                    tag_text = await tag.inner_text()
                    tag_texts.append(tag_text.strip())
                
                print(f"\n   [{i}] {title[:60]}")
                print(f"       URL: {href}")
                if tag_texts:
                    print(f"       标签: {', '.join(tag_texts)}")
        
        print("\n" + "=" * 60)
        print("检查完成！请查看浏览器窗口确认页面内容")
        print("按 Enter 键关闭浏览器...")
        print("=" * 60)
        
        input()
        
        await browser.close()

if __name__ == "__main__":
    asyncio.run(check_eleduck_structure())
