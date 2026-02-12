"""诊断4: 捕获渲染后的DOM结构，找出Moka等平台的CSS选择器"""
import asyncio
from playwright.async_api import async_playwright


SITES = {
    "zhihu_moka": "https://app.mokahr.com/apply/zhihu/3819#/jobs",
    "weibo_moka": "https://career.sina.com.cn/",
    "vipshop_moka": "https://app-tc.mokahr.com/social-recruitment/vipshophr/10038#/jobs",
    "ctrip": "https://job.ctrip.com/jobList",
    "vivo": "https://hr.vivo.com/wt/vivo/web/templet1000/index/corpwebPosition1000vivo!gotoSocialList.action",
    "qihoo360": "https://hr.360.cn/hr/job/list",
}


async def capture_dom(name, url, browser):
    print(f"\n{'='*60}")
    print(f"  {name}: {url}")
    print(f"{'='*60}")
    ctx = await browser.new_context(
        user_agent="Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 Chrome/120 Safari/537.36",
        viewport={"width": 1280, "height": 800},
    )
    page = await ctx.new_page()
    try:
        try:
            await page.goto(url, timeout=20000, wait_until="networkidle")
        except:
            await page.goto(url, timeout=15000, wait_until="domcontentloaded")
        await asyncio.sleep(5)

        # Get the job-related DOM structure
        result = await page.evaluate("""
            (() => {
                // Find all elements that look like job items
                const selectors = [
                    // Moka platform
                    '[class*="job"]', '[class*="Job"]',
                    '[class*="position"]', '[class*="Position"]',
                    'a[href*="job"]', 'a[href*="position"]',
                    // Generic
                    '[class*="card"]', '[class*="Card"]',
                    '[class*="item"]', '[class*="Item"]',
                    '[class*="list-"]',
                    // Table rows
                    'tr', 'li',
                ];
                const results = {};
                for (const sel of selectors) {
                    try {
                        const els = document.querySelectorAll(sel);
                        if (els.length > 0 && els.length < 200) {
                            // Get sample HTML of first element
                            const firstEl = els[0];
                            const html = firstEl.outerHTML;
                            // Get text content
                            const text = firstEl.textContent?.trim()?.slice(0, 100) || '';
                            // Get children info
                            const childTags = [...firstEl.children].map(c => c.tagName + (c.className ? '.' + c.className.split(' ')[0] : '')).slice(0, 5);
                            results[sel] = {
                                count: els.length,
                                tag: firstEl.tagName,
                                className: firstEl.className?.slice(0, 100),
                                text: text,
                                childTags: childTags,
                                htmlSnippet: html.slice(0, 200),
                            };
                        }
                    } catch {}
                }
                // Also count links that look job-related
                const links = [...document.querySelectorAll('a')].filter(a => {
                    const h = a.href || '';
                    const t = a.textContent?.trim() || '';
                    return (h.includes('job') || h.includes('position') || h.includes('detail'))
                        && t.length > 2 && t.length < 200;
                });
                results['_job_links'] = {
                    count: links.length,
                    samples: links.slice(0, 5).map(a => ({
                        href: a.href?.slice(0, 100),
                        text: a.textContent?.trim()?.slice(0, 60),
                        className: a.className?.slice(0, 80),
                    })),
                };
                return results;
            })()
        """)
        
        for sel, info in result.items():
            if sel == '_job_links':
                print(f"\n  Job-like links: {info['count']}")
                for s in info.get('samples', []):
                    print(f"    {s.get('text')} -> {s.get('href')}")
                    if s.get('className'):
                        print(f"      class: {s['className']}")
            else:
                if info['count'] > 0:
                    print(f"\n  {sel}: {info['count']} elements")
                    print(f"    tag={info['tag']}, class={info.get('className', '')[:80]}")
                    print(f"    text: {info['text'][:80]}")
                    if info.get('childTags'):
                        print(f"    children: {info['childTags']}")

    except Exception as e:
        print(f"  ERROR: {e}")
    finally:
        await ctx.close()


async def main():
    import sys
    targets = sys.argv[1:] if len(sys.argv) > 1 else list(SITES.keys())
    async with async_playwright() as p:
        browser = await p.firefox.launch(headless=True)
        for name in targets:
            if name in SITES:
                await capture_dom(name, SITES[name], browser)
        await browser.close()


if __name__ == "__main__":
    asyncio.run(main())
