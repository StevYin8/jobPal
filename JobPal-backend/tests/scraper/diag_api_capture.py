"""诊断脚本: 抓取各公司招聘页面的 API 响应, 帮助配置正确的爬虫参数"""
import asyncio
import json
from playwright.async_api import async_playwright

COMPANIES = {
    "zhihu": "https://app.mokahr.com/apply/zhihu/3819#/jobs",
    "xiaohongshu": "https://job.xiaohongshu.com/social/position",
    "ctrip": "https://job.ctrip.com/jobList",
    "beike_italent": "https://neitui.italent.cn/join-lianjia/",
    "oppo_social": "https://careers.oppo.com/social/oppo/social/post",
    "oppo_campus": "https://careers.oppo.com/university/oppo/campus/post",
    "vivo": "https://hr.vivo.com/wt/vivo/web/templet1000/index/corpwebPosition1000vivo!gotoSocialList.action",
    "weibo": "https://career.sina.com.cn/",
    "qihoo360": "https://hr.360.cn/hr/job/list",
    "vipshop_moka": "https://app-tc.mokahr.com/social-recruitment/vipshophr/10038#/jobs",
    "vipshop_wt": "https://recruitment.corp.vipshop.com/wt/VIPS/web/index",
}


async def capture_apis(name: str, url: str, browser):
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
            await page.goto(url, timeout=15000, wait_until="networkidle")
        except Exception as e:
            print(f"  networkidle timeout: {e}")
            try:
                await page.goto(url, timeout=15000, wait_until="domcontentloaded")
            except Exception as e2:
                print(f"  FAILED: {e2}")
                await ctx.close()
                return

        await asyncio.sleep(3)

        # Print title
        title = await page.title()
        print(f"  Page title: {title}")
        print(f"  API responses captured: {len(api_responses)}")

        for i, resp in enumerate(api_responses):
            resp_url = resp["url"]
            data = resp["data"]
            # Truncate URL for display
            short_url = resp_url[:120] + ("..." if len(resp_url) > 120 else "")
            print(f"\n  [{i}] {short_url}")

            # Find arrays of objects in the response
            def find_arrays(d, path="", depth=0):
                if depth > 5:
                    return
                if isinstance(d, list):
                    if d and isinstance(d[0], dict):
                        keys = list(d[0].keys())[:12]
                        print(f"      {path}: List[{len(d)}] keys={keys}")
                        # Print first item sample
                        sample = {}
                        for k in keys[:8]:
                            v = d[0].get(k)
                            if isinstance(v, str):
                                sample[k] = v[:60]
                            elif isinstance(v, (int, float, bool)):
                                sample[k] = v
                            elif v is None:
                                sample[k] = None
                            else:
                                sample[k] = f"<{type(v).__name__}>"
                        print(f"      sample: {json.dumps(sample, ensure_ascii=False)}")
                elif isinstance(d, dict):
                    for k, v in d.items():
                        find_arrays(v, f"{path}.{k}" if path else k, depth + 1)

            find_arrays(data)

    except Exception as e:
        print(f"  ERROR: {e}")
    finally:
        await ctx.close()


async def main():
    import sys
    targets = sys.argv[1:] if len(sys.argv) > 1 else list(COMPANIES.keys())

    async with async_playwright() as p:
        browser = await p.firefox.launch(headless=True)
        for name in targets:
            if name in COMPANIES:
                await capture_apis(name, COMPANIES[name], browser)
        await browser.close()


if __name__ == "__main__":
    asyncio.run(main())
