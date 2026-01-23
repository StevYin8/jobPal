"""
调试公司官网页面结构
"""
import asyncio
from playwright.async_api import async_playwright


async def debug_page(url: str, company_name: str):
    """调试页面结构"""
    print(f"\n{'='*60}")
    print(f"调试: {company_name}")
    print(f"URL: {url}")
    print(f"{'='*60}\n")
    
    playwright = await async_playwright().start()
    
    try:
        browser = await playwright.chromium.launch(
            headless=False,  # 显示浏览器
            args=[
                "--disable-blink-features=AutomationControlled",
                "--disable-dev-shm-usage",
            ]
        )
        
        context = await browser.new_context(
            viewport={"width": 1920, "height": 1080},
            user_agent=(
                "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
                "AppleWebKit/537.36 (KHTML, like Gecko) "
                "Chrome/120.0.0.0 Safari/537.36"
            ),
        )
        
        page = await context.new_page()
        
        # 访问页面
        print(f"正在访问页面...")
        await page.goto(url, timeout=60000)
        
        # 等待页面加载
        print(f"等待页面加载...")
        await asyncio.sleep(5)
        
        # 获取页面内容
        content = await page.content()
        
        # 保存HTML
        filename = f"{company_name.replace(' ', '_')}_page.html"
        with open(filename, 'w', encoding='utf-8') as f:
            f.write(content)
        print(f"✅ 页面HTML已保存到: {filename}")
        
        # 尝试查找职位列表元素
        print(f"\n尝试查找职位列表元素...")
        
        selectors_to_try = [
            ".position-item",
            ".job-item",
            ".recruit-list-item",
            ".position-card",
            ".job-card",
            "[class*='position']",
            "[class*='job']",
            "[class*='recruit']",
            "li[class*='item']",
            "div[class*='card']",
        ]
        
        for selector in selectors_to_try:
            try:
                elements = await page.query_selector_all(selector)
                if elements:
                    print(f"  ✅ 找到 {len(elements)} 个元素: {selector}")
                    
                    # 获取第一个元素的HTML
                    if elements:
                        first_html = await elements[0].inner_html()
                        print(f"     第一个元素HTML预览: {first_html[:200]}...")
            except Exception as e:
                pass
        
        # 截图
        screenshot_file = f"{company_name.replace(' ', '_')}_screenshot.png"
        await page.screenshot(path=screenshot_file, full_page=True)
        print(f"✅ 截图已保存到: {screenshot_file}")
        
        # 等待用户查看
        print(f"\n浏览器将保持打开30秒，请查看页面...")
        await asyncio.sleep(30)
        
        await browser.close()
        await playwright.stop()
        
    except Exception as e:
        print(f"❌ 错误: {e}")
        import traceback
        traceback.print_exc()


async def main():
    """主函数"""
    companies = [
        ("https://talent.alibaba.com/off-campus/position-list", "alibaba"),
        ("https://careers.tencent.com/search.html", "tencent"),
    ]
    
    for url, name in companies:
        await debug_page(url, name)
        print(f"\n按回车继续下一个...")
        input()


if __name__ == "__main__":
    asyncio.run(main())
