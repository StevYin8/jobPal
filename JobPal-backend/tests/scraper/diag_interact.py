"""诊断3: 模拟用户交互后抓取API响应"""
import asyncio
import json
from playwright.async_api import async_playwright


async def test_company(name, url, browser, interact_fn=None):
    print(f"\n{'='*60}")
    print(f"  {name}: {url}")
    print(f"{'='*60}")
    ctx = await browser.new_context(
        user_agent="Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 Chrome/120 Safari/537.36",
        viewport={"width": 1280, "height": 800},
    )
    page = await ctx.new_page()
    api_responses = []

    async def on_response(response):
        ct = response.headers.get("content-type", "")
        if response.status == 200 and "json" in ct:
            resp_url = response.url
            if not any(resp_url.endswith(ext) for ext in (".js", ".css", ".map")):
                try:
                    body = await response.json()
                    api_responses.append({"url": resp_url, "data": body})
                except:
                    pass

    page.on("response", on_response)

    try:
        try:
            await page.goto(url, timeout=20000, wait_until="networkidle")
        except:
            try:
                await page.goto(url, timeout=15000, wait_until="domcontentloaded")
            except Exception as e:
                print(f"  FAILED: {e}")
                await ctx.close()
                return

        await asyncio.sleep(3)
        print(f"  Page title: {await page.title()}")
        print(f"  APIs before interact: {len(api_responses)}")

        if interact_fn:
            await interact_fn(page)
            await asyncio.sleep(3)
            print(f"  APIs after interact: {len(api_responses)}")

        for i, resp in enumerate(api_responses):
            resp_url = resp["url"]
            # Skip tracking/telemetry/sentry
            if any(kw in resp_url.lower() for kw in ("sentry", "telemetry", "tracker", "apm", "collect", "bee", "sbtsource", "scripting", "shield", "captcha", "login", "config")):
                continue
            short_url = resp_url[:120] + ("..." if len(resp_url) > 120 else "")
            print(f"\n  [{i}] {short_url}")
            def find_arrays(d, path="", depth=0):
                if depth > 5: return
                if isinstance(d, list):
                    if d and isinstance(d[0], dict):
                        keys = list(d[0].keys())[:12]
                        sample = {}
                        for k in keys[:8]:
                            v = d[0].get(k)
                            if isinstance(v, str): sample[k] = v[:60]
                            elif isinstance(v, (int, float, bool)): sample[k] = v
                            elif v is None: sample[k] = None
                            else: sample[k] = f"<{type(v).__name__}>"
                        print(f"      {path}: List[{len(d)}] keys={keys}")
                        print(f"      sample: {json.dumps(sample, ensure_ascii=False)}")
                elif isinstance(d, dict):
                    for k, v in d.items():
                        find_arrays(v, f"{path}.{k}" if path else k, depth + 1)
            find_arrays(resp["data"])

    except Exception as e:
        print(f"  ERROR: {e}")
    finally:
        await ctx.close()


async def ctrip_interact(page):
    """携程: 尝试点击搜索按钮或滚动触发加载"""
    # Try clicking the search button
    for selector in [".search-btn", "button.search", "[class*='search']", "button:has-text('搜索')", "button:has-text('查询')"]:
        try:
            btn = page.locator(selector).first
            if await btn.is_visible(timeout=2000):
                await btn.click()
                print(f"  Clicked: {selector}")
                await asyncio.sleep(2)
                return
        except:
            pass
    # Try scrolling down
    await page.evaluate("window.scrollTo(0, document.body.scrollHeight)")
    print("  Scrolled to bottom")
    await asyncio.sleep(2)

    # Try fetching job list API directly
    result = await page.evaluate("""
        (async () => {
            // Try various ctrip API patterns
            const apis = [
                {url: '/api/oversea/getPositionList', method: 'POST', body: JSON.stringify({pageNo:1,pageSize:20,categoryCode:'',locationCode:''})},
                {url: '/api/hrrecruit/getJobList', method: 'POST', body: JSON.stringify({pageNo:1,pageSize:20})},
                {url: '/api/oversea/jobList', method: 'POST', body: JSON.stringify({pageNo:1,pageSize:20})},
                {url: '/api/oversea/search', method: 'POST', body: JSON.stringify({keyword:'',pageNo:1,pageSize:20})},
            ];
            const results = [];
            for (const api of apis) {
                try {
                    const resp = await fetch(api.url, {
                        method: api.method,
                        headers: {'Content-Type': 'application/json'},
                        body: api.body,
                    });
                    const text = await resp.text();
                    results.push({url: api.url, status: resp.status, body: text.slice(0, 200)});
                } catch(e) {
                    results.push({url: api.url, error: e.message});
                }
            }
            return results;
        })()
    """)
    print(f"  Ctrip API probe results:")
    for r in result:
        print(f"    {r.get('url')}: status={r.get('status')} body={r.get('body', r.get('error', ''))[:100]}")


async def vivo_interact(page):
    """vivo: 尝试触发职位列表加载"""
    # Check HTML for clues
    html = await page.content()
    # Look for any useful patterns in the HTML
    import re
    api_patterns = re.findall(r'["\']([^"\']*(?:position|job|recruit)[^"\']*)["\']', html[:50000], re.IGNORECASE)
    if api_patterns:
        print(f"  HTML API patterns found: {api_patterns[:10]}")

    # Try various vivo API endpoints
    result = await page.evaluate("""
        (async () => {
            const apis = [
                {url: '/api/social/webSite/portal/position/page', method: 'POST', ct: 'application/json', body: JSON.stringify({pageIndex:1,pageSize:20,positionTypeCode:'',cityCode:''})},
                {url: '/api/social/webSite/portal/position/list', method: 'POST', ct: 'application/json', body: JSON.stringify({pageIndex:1,pageSize:20})},
                {url: '/api/social/webSite/portal/position/page', method: 'POST', ct: 'application/json', body: JSON.stringify({current:1,size:20})},
                {url: '/api/social/webSite/portal/position/query', method: 'POST', ct: 'application/json', body: JSON.stringify({pageIndex:1,pageSize:20})},
            ];
            const results = [];
            for (const api of apis) {
                try {
                    const resp = await fetch(api.url, {
                        method: api.method,
                        headers: {'Content-Type': api.ct},
                        body: api.body,
                    });
                    const text = await resp.text();
                    results.push({url: api.url, status: resp.status, body: text.slice(0, 300)});
                } catch(e) {
                    results.push({url: api.url, error: e.message});
                }
            }
            return results;
        })()
    """)
    print(f"  Vivo API probe results:")
    for r in result:
        print(f"    {r.get('url')}: status={r.get('status')} body={r.get('body', r.get('error', ''))[:150]}")


async def q360_interact(page):
    """360: 尝试触发职位列表"""
    # Check HTML
    html = await page.content()
    import re
    api_patterns = re.findall(r'["\']([^"\']*(?:position|job|recruit|list)[^"\']*)["\']', html[:30000], re.IGNORECASE)
    if api_patterns:
        unique = list(set(p for p in api_patterns if '/' in p and len(p) < 100))[:15]
        print(f"  HTML API patterns: {unique}")

    # Try various API endpoints
    result = await page.evaluate("""
        (async () => {
            const apis = [
                {url: '/v2/job/list', method: 'GET'},
                {url: '/v2/job/list?page=1&size=20', method: 'GET'},
                {url: '/hr/v2/job/list?page=1&size=20', method: 'GET'},
                {url: '/v2/position/list?page=1&size=20', method: 'GET'},
                {url: '/api/v2/job/list?page=1&size=20', method: 'GET'},
            ];
            const results = [];
            for (const api of apis) {
                try {
                    const resp = await fetch(api.url, {method: api.method});
                    const text = await resp.text();
                    let parsed = null;
                    try { parsed = JSON.parse(text); } catch {}
                    results.push({url: api.url, status: resp.status, isJson: !!parsed, body: text.slice(0, 200)});
                } catch(e) {
                    results.push({url: api.url, error: e.message});
                }
            }
            return results;
        })()
    """)
    print(f"  360 API probe results:")
    for r in result:
        is_json = r.get('isJson', False)
        body = r.get('body', r.get('error', ''))[:150]
        print(f"    {r.get('url')}: status={r.get('status')} json={is_json} body={body}")


async def oppo_social_test(page):
    """OPPO: 测试social API"""
    result = await page.evaluate("""
        (async () => {
            try {
                const resp = await fetch('/openapi/position/pageNew?recruitmentType=social&currentPage=1&pageSize=20');
                const data = await resp.json();
                const records = data?.data?.records || [];
                return {
                    status: resp.status,
                    total: data?.data?.total,
                    recordCount: records.length,
                    sample: records.length > 0 ? Object.keys(records[0]).slice(0, 15) : [],
                    firstTitle: records.length > 0 ? records[0]?.positionName : null,
                    firstCity: records.length > 0 ? records[0]?.cityName : null,
                };
            } catch(e) { return {error: e.message}; }
        })()
    """)
    print(f"  OPPO social API result: {json.dumps(result, ensure_ascii=False)}")


async def main():
    async with async_playwright() as p:
        browser = await p.firefox.launch(headless=True)
        await test_company("ctrip", "https://job.ctrip.com/jobList", browser, ctrip_interact)
        await test_company("vivo", "https://hr.vivo.com/wt/vivo/web/templet1000/index/corpwebPosition1000vivo!gotoSocialList.action", browser, vivo_interact)
        await test_company("qihoo360", "https://hr.360.cn/hr/job/list", browser, q360_interact)
        await test_company("oppo", "https://careers.oppo.com/university/oppo/campus/post", browser, oppo_social_test)
        await browser.close()


if __name__ == "__main__":
    asyncio.run(main())
