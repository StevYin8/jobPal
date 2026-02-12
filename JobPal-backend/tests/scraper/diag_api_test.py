"""诊断脚本2: 在页面context中主动调用招聘API，测试返回结构"""
import asyncio
import json
from playwright.async_api import async_playwright

# Moka平台标准API测试
MOKA_TESTS = {
    "zhihu": {
        "url": "https://app.mokahr.com/apply/zhihu/3819#/jobs",
        "api": "https://app.mokahr.com/api/outer/ats-apply/website/jobs",
        "api_v2": "https://app.mokahr.com/api/outer/ats-apply/website/jobs/v2",
    },
    "weibo": {
        "url": "https://career.sina.com.cn/",
        "api": "https://career.sina.com.cn/api/outer/ats-apply/website/jobs",
        "api_v2": "https://career.sina.com.cn/api/outer/ats-apply/website/jobs/v2",
    },
    "vipshop": {
        "url": "https://app-tc.mokahr.com/social-recruitment/vipshophr/10038#/jobs",
        "api": "https://app-tc.mokahr.com/api/outer/ats-apply/website/jobs",
        "api_v2": "https://app-tc.mokahr.com/api/outer/ats-apply/website/jobs/v2",
    },
}

# 其他公司API测试
OTHER_TESTS = {
    "ctrip": {
        "url": "https://job.ctrip.com/jobList",
        "apis": [
            ("POST", "/api/oversea/getPositionList", '{"pageNo":1,"pageSize":20}'),
            ("POST", "/api/hrrecruit/getPositionList", '{"pageNo":1,"pageSize":20}'),
            ("GET", "/api/oversea/search?keyword=&location=&category=&pageNo=1&pageSize=20", None),
        ],
    },
    "xiaohongshu": {
        "url": "https://job.xiaohongshu.com/social/position",
        "apis": [
            ("POST", "/api/social/position/list", '{"pageNo":1,"pageSize":20}'),
            ("POST", "/api/position/list", '{"pageNo":1,"pageSize":20,"channel":"social"}'),
            ("GET", "/api/social/position?page=1&size=20", None),
        ],
    },
    "oppo": {
        "url": "https://careers.oppo.com/university/oppo/campus/post",
        "apis": [
            ("GET", "/openapi/position/pageNew?recruitmentType=social&currentPage=1&pageSize=20", None),
            ("GET", "/openapi/position/pageNew?currentPage=1&pageSize=20", None),
        ],
    },
    "vivo": {
        "url": "https://hr.vivo.com/wt/vivo/web/templet1000/index/corpwebPosition1000vivo!gotoSocialList.action",
        "apis": [
            ("POST", "/api/social/webSite/portal/position/page", '{"pageIndex":1,"pageSize":20}'),
            ("POST", "/wt/vivo/web/json/position/list", "recruitType=social&pageIndex=1&pageSize=20"),
        ],
    },
    "qihoo360": {
        "url": "https://hr.360.cn/hr/job/list",
        "apis": [
            ("GET", "/api/position/list?page=1&size=20", None),
            ("GET", "/hr/api/position/list?page=1&size=20", None),
            ("POST", "/hr/api/position/list", '{"page":1,"size":20}'),
        ],
    },
}


async def test_moka(name, config, browser):
    print(f"\n{'='*60}")
    print(f"  MOKA: {name}")
    print(f"{'='*60}")
    ctx = await browser.new_context(
        user_agent="Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 Chrome/120 Safari/537.36"
    )
    page = await ctx.new_page()
    # Capture all json responses
    api_responses = []
    async def on_response(response):
        ct = response.headers.get("content-type", "")
        if response.status == 200 and "json" in ct:
            url = response.url
            if "jobs" in url.lower():
                try:
                    body = await response.json()
                    api_responses.append({"url": url, "data": body})
                except: pass
    page.on("response", on_response)

    try:
        await page.goto(config["url"], timeout=15000, wait_until="domcontentloaded")
        await asyncio.sleep(5)

        # Try calling the Moka jobs API
        for api_key in ["api", "api_v2"]:
            api_url = config.get(api_key)
            if not api_url: continue
            print(f"\n  Testing {api_key}: {api_url}")
            result = await page.evaluate(f"""
                (async () => {{
                    try {{
                        const resp = await fetch('{api_url}', {{
                            method: 'POST',
                            headers: {{ 'Content-Type': 'application/json' }},
                            body: JSON.stringify({{ pageNo: 1, pageSize: 20 }})
                        }});
                        const data = await resp.json();
                        return {{ status: resp.status, keys: Object.keys(data), dataType: typeof data.data }};
                    }} catch(e) {{
                        return {{ error: e.message }};
                    }}
                }})()
            """)
            print(f"    Result: {json.dumps(result, ensure_ascii=False)}")

        # Also check if any job-related APIs were captured passively
        for r in api_responses:
            print(f"\n  Passive capture: {r['url'][:100]}")
            def show_arrays(d, path="", depth=0):
                if depth > 4: return
                if isinstance(d, list) and d and isinstance(d[0], dict):
                    keys = list(d[0].keys())[:10]
                    sample_vals = {}
                    for k in keys[:6]:
                        v = d[0].get(k)
                        if isinstance(v, str): sample_vals[k] = v[:50]
                        elif isinstance(v, (int, float, bool)): sample_vals[k] = v
                        elif v is None: sample_vals[k] = None
                        else: sample_vals[k] = f"<{type(v).__name__}>"
                    print(f"    {path}: List[{len(d)}] keys={keys}")
                    print(f"    sample: {json.dumps(sample_vals, ensure_ascii=False)}")
                elif isinstance(d, dict):
                    for k, v in d.items():
                        show_arrays(v, f"{path}.{k}" if path else k, depth+1)
            show_arrays(r["data"])

    except Exception as e:
        print(f"  ERROR: {e}")
    finally:
        await ctx.close()


async def test_other(name, config, browser):
    print(f"\n{'='*60}")
    print(f"  OTHER: {name}")
    print(f"{'='*60}")
    ctx = await browser.new_context(
        user_agent="Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 Chrome/120 Safari/537.36"
    )
    page = await ctx.new_page()
    # Capture all json responses
    api_responses = []
    async def on_response(response):
        ct = response.headers.get("content-type", "")
        if response.status == 200 and "json" in ct:
            url = response.url
            if not any(url.endswith(ext) for ext in (".js", ".css", ".map")):
                try:
                    body = await response.json()
                    api_responses.append({"url": url, "data": body})
                except: pass
    page.on("response", on_response)

    try:
        await page.goto(config["url"], timeout=15000, wait_until="domcontentloaded")
        await asyncio.sleep(4)

        for method, path, body in config.get("apis", []):
            print(f"\n  Testing {method} {path}")
            if method == "GET":
                js = f"""
                    (async () => {{
                        try {{
                            const resp = await fetch('{path}');
                            const text = await resp.text();
                            try {{ return {{ status: resp.status, data: JSON.parse(text) }}; }}
                            catch {{ return {{ status: resp.status, raw: text.slice(0, 300) }}; }}
                        }} catch(e) {{ return {{ error: e.message }}; }}
                    }})()
                """
            else:
                ct = "application/json" if body and body.startswith("{") else "application/x-www-form-urlencoded"
                js = f"""
                    (async () => {{
                        try {{
                            const resp = await fetch('{path}', {{
                                method: 'POST',
                                headers: {{ 'Content-Type': '{ct}' }},
                                body: {repr(body) if body else 'null'}
                            }});
                            const text = await resp.text();
                            try {{ return {{ status: resp.status, data: JSON.parse(text) }}; }}
                            catch {{ return {{ status: resp.status, raw: text.slice(0, 300) }}; }}
                        }} catch(e) {{ return {{ error: e.message }}; }}
                    }})()
                """
            result = await page.evaluate(js)
            if "data" in result and isinstance(result["data"], dict):
                data = result["data"]
                print(f"    Status: {result.get('status')}, Keys: {list(data.keys())[:10]}")
                def show(d, path="", depth=0):
                    if depth > 4: return
                    if isinstance(d, list) and d and isinstance(d[0], dict):
                        keys = list(d[0].keys())[:10]
                        sample = {}
                        for k in keys[:6]:
                            v = d[0].get(k)
                            if isinstance(v, str): sample[k] = v[:50]
                            elif isinstance(v, (int, float, bool)): sample[k] = v
                            elif v is None: sample[k] = None
                            else: sample[k] = f"<{type(v).__name__}>"
                        print(f"    {path}: List[{len(d)}] keys={keys}")
                        print(f"    sample: {json.dumps(sample, ensure_ascii=False)}")
                    elif isinstance(d, dict):
                        for k, v in d.items():
                            show(v, f"{path}.{k}" if path else k, depth+1)
                show(data)
            else:
                raw = json.dumps(result, ensure_ascii=False)[:300]
                print(f"    Result: {raw}")

        # Show any passively captured job-related APIs
        for r in api_responses:
            url = r["url"]
            if any(kw in url.lower() for kw in ("position", "job", "recruit")):
                print(f"\n  Passive: {url[:120]}")
                def show2(d, path="", depth=0):
                    if depth > 4: return
                    if isinstance(d, list) and d and isinstance(d[0], dict):
                        keys = list(d[0].keys())[:10]
                        sample = {k: (d[0][k][:50] if isinstance(d[0][k], str) else d[0][k]) for k in keys[:6] if k in d[0]}
                        print(f"    {path}: List[{len(d)}] keys={keys}")
                        print(f"    sample: {json.dumps(sample, ensure_ascii=False, default=str)[:200]}")
                    elif isinstance(d, dict):
                        for k, v in d.items():
                            show2(v, f"{path}.{k}" if path else k, depth+1)
                show2(r["data"])

    except Exception as e:
        print(f"  ERROR: {e}")
    finally:
        await ctx.close()


async def main():
    import sys
    targets = sys.argv[1:] if len(sys.argv) > 1 else list(MOKA_TESTS.keys()) + list(OTHER_TESTS.keys())
    async with async_playwright() as p:
        browser = await p.firefox.launch(headless=True)
        for name in targets:
            if name in MOKA_TESTS:
                await test_moka(name, MOKA_TESTS[name], browser)
            elif name in OTHER_TESTS:
                await test_other(name, OTHER_TESTS[name], browser)
        await browser.close()


if __name__ == "__main__":
    asyncio.run(main())
