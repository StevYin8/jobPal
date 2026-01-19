"""
Debug script to understand Eleduck page structure
"""
import asyncio
from playwright.async_api import async_playwright

async def main():
    playwright = await async_playwright().start()
    browser = await playwright.chromium.launch(
        headless=False,  # 可视化模式
        executable_path='/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
        args=['--no-sandbox', '--disable-blink-features=AutomationControlled']
    )
    
    context = await browser.new_context(
        user_agent="Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
        viewport={"width": 1920, "height": 1080},
    )
    
    page = await context.new_page()
    
    print("🚀 Loading page...")
    await page.goto('https://eleduck.com/categories/1', wait_until='networkidle', timeout=60000)
    
    print("⏳ Waiting for content...")
    await asyncio.sleep(5)
    
    # 尝试不同的选择器
    selectors_to_try = [
        '.post-item',
        '[class*="PostItem"]',
        '[class*="post-item"]',
    ]
    
    for selector in selectors_to_try:
        elements = await page.query_selector_all(selector)
        print(f"\n{selector}: {len(elements)} elements found")
        
        if elements and len(elements) > 0:
            print(f"\n✅ Using selector: {selector}")
            
            # 检查第一个元素
            first = elements[0]
            
            # 尝试提取信息
            print("\n=== Trying to extract data ===")
            
            # 标题
            for title_sel in ['a', 'h2', 'h3', '.title', '[class*="title"]']:
                try:
                    title_elem = await first.query_selector(title_sel)
                    if title_elem:
                        title_text = await title_elem.inner_text()
                        if title_text.strip():
                            print(f"Title ({title_sel}): {title_text[:80]}")
                            break
                except:
                    pass
            
            # 链接
            for link_sel in ['a[href*="/posts/"]', 'a[href*="/tposts/"]', 'a']:
                try:
                    link_elem = await first.query_selector(link_sel)
                    if link_elem:
                        href = await link_elem.get_attribute('href')
                        if href:
                            print(f"Link ({link_sel}): {href}")
                            break
                except:
                    pass
            
            # 打印HTML结构（前500字符）
            html = await first.inner_html()
            print(f"\n=== HTML Structure (first 500 chars) ===")
            print(html[:500])
            
            break
    
    print("\n\n⏸️  Pausing for 30 seconds... (check the browser)")
    await asyncio.sleep(30)
    
    await browser.close()
    await playwright.stop()

if __name__ == "__main__":
    asyncio.run(main())
