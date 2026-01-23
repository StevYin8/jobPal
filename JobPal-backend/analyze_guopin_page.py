"""
分析国聘网页面结构

使用 Playwright 访问页面并分析结构
"""
import asyncio
import json
from playwright.async_api import async_playwright


async def analyze_guopin():
    """分析国聘网页面"""
    
    url = "https://www.iguopin.com/job/list?keyword=Python"
    
    print("=" * 80)
    print(f"分析国聘网页面: {url}")
    print("=" * 80)
    
    async with async_playwright() as p:
        # 启动浏览器
        print("\n1. 启动浏览器...")
        browser = await p.chromium.launch(headless=True)
        context = await browser.new_context(
            user_agent="Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36"
        )
        page = await context.new_page()
        
        # 访问页面
        print(f"2. 访问页面: {url}")
        try:
            response = await page.goto(url, wait_until='networkidle', timeout=30000)
            print(f"   状态码: {response.status}")
        except Exception as e:
            print(f"   访问失败: {e}")
            await browser.close()
            return
        
        # 等待内容加载
        print("\n3. 等待内容加载...")
        await asyncio.sleep(3)
        
        # 获取页面标题
        title = await page.title()
        print(f"   页面标题: {title}")
        
        # 截图
        print("\n4. 截图...")
        await page.screenshot(path='/tmp/guopin_page.png')
        print("   截图保存到: /tmp/guopin_page.png")
        
        # 分析页面结构
        print("\n5. 分析页面结构...")
        
        # 查找职位列表容器
        print("\n   查找职位列表容器...")
        selectors_to_try = [
            '.job-list',
            '.position-list',
            '[class*="job"]',
            '[class*="position"]',
            '[class*="list"]',
            'ul',
            'li',
        ]
        
        for selector in selectors_to_try:
            try:
                elements = await page.query_selector_all(selector)
                if elements:
                    print(f"   ✓ 找到 {len(elements)} 个元素: {selector}")
                    if len(elements) < 50:  # 只显示合理数量的元素
                        # 获取第一个元素的 HTML
                        if elements:
                            html = await elements[0].inner_html()
                            print(f"     第一个元素 HTML (前200字符): {html[:200]}")
            except Exception as e:
                print(f"   ✗ 选择器失败 {selector}: {e}")
        
        # 查找职位卡片
        print("\n   查找职位卡片...")
        card_selectors = [
            '.job-card',
            '.job-item',
            '.position-card',
            '.position-item',
            '[class*="JobCard"]',
            '[class*="job-card"]',
        ]
        
        for selector in card_selectors:
            try:
                elements = await page.query_selector_all(selector)
                if elements:
                    print(f"   ✓ 找到 {len(elements)} 个职位卡片: {selector}")
                    break
            except:
                pass
        
        # 获取所有 class 名称
        print("\n   获取页面中的 class 名称...")
        classes = await page.evaluate('''() => {
            const elements = document.querySelectorAll('[class]');
            const classes = new Set();
            elements.forEach(el => {
                el.className.split(' ').forEach(c => {
                    if (c && (c.includes('job') || c.includes('position') || c.includes('list') || c.includes('card'))) {
                        classes.add(c);
                    }
                });
            });
            return Array.from(classes);
        }''')
        print(f"   相关 class 名称: {classes[:20]}")
        
        # 检查是否有 API 请求
        print("\n6. 监听网络请求...")
        api_requests = []
        
        async def handle_request(request):
            if 'api' in request.url or 'job' in request.url:
                api_requests.append({
                    'url': request.url,
                    'method': request.method,
                    'headers': dict(request.headers)
                })
        
        page.on('request', handle_request)
        
        # 重新加载页面以捕获请求
        await page.reload(wait_until='networkidle')
        await asyncio.sleep(2)
        
        if api_requests:
            print(f"   找到 {len(api_requests)} 个 API 请求:")
            for req in api_requests[:5]:
                print(f"   - {req['method']} {req['url']}")
        else:
            print("   未找到 API 请求")
        
        # 获取页面 HTML
        print("\n7. 获取页面 HTML...")
        html = await page.content()
        print(f"   HTML 长度: {len(html)} 字符")
        
        # 保存 HTML
        with open('/tmp/guopin_page.html', 'w', encoding='utf-8') as f:
            f.write(html)
        print("   HTML 保存到: /tmp/guopin_page.html")
        
        # 尝试提取职位信息
        print("\n8. 尝试提取职位信息...")
        jobs = await page.evaluate('''() => {
            const jobs = [];
            
            // 尝试多种选择器
            const selectors = [
                '.job-item',
                '.job-card',
                '.position-item',
                '[class*="JobCard"]',
                '[class*="job-item"]',
            ];
            
            for (const selector of selectors) {
                const elements = document.querySelectorAll(selector);
                if (elements.length > 0) {
                    elements.forEach(el => {
                        const job = {
                            html: el.outerHTML.substring(0, 500),
                            text: el.innerText.substring(0, 200),
                            classes: el.className
                        };
                        jobs.push(job);
                    });
                    break;
                }
            }
            
            return jobs;
        }''')
        
        if jobs:
            print(f"   ✓ 找到 {len(jobs)} 个职位")
            print(f"\n   第一个职位示例:")
            print(f"   Classes: {jobs[0]['classes']}")
            print(f"   Text: {jobs[0]['text'][:150]}")
        else:
            print("   ✗ 未找到职位")
        
        # 关闭浏览器
        await browser.close()
        
        print("\n" + "=" * 80)
        print("分析完成")
        print("=" * 80)
        print("\n查看结果:")
        print("  - 截图: /tmp/guopin_page.png")
        print("  - HTML: /tmp/guopin_page.html")
        
        if api_requests:
            print("\n发现的 API 端点:")
            for req in api_requests[:10]:
                print(f"  {req['method']} {req['url']}")


if __name__ == "__main__":
    asyncio.run(analyze_guopin())
