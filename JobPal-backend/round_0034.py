#!/usr/bin/env python3
"""JobPal whitelist expand — 2026-05-03 00:34 round
Focus: Quick HTTP checks + sinopec Playwright
"""
import asyncio, sys, json, os, time, re
from datetime import datetime

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
os.environ.setdefault('COMPANY_SCRAPER_BATCH', '1')
os.environ.setdefault('COMPANY_SCRAPER_TIMEOUT', '30')

import httpx

# ---- FIVE-CONDITION CHECK ----
def check_five(j):
    has_url = bool(j.get("url") or j.get("detail_url"))
    has_title = bool(j.get("title"))
    has_company = bool(j.get("company") or j.get("company_name"))
    jd = (j.get("description") or j.get("requirements") or j.get("responsibilities") or j.get("job_requirements") or "")
    jd_ok = len(jd.strip()) > 50 if jd else False
    return has_url and has_title and has_company and jd_ok, {"url": has_url, "title": has_title, "company": has_company, "jd>50": jd_ok, "jd_len": len(jd)}

async def quick_http_check(cid, url, timeout=30):
    """Quick HTTP GET to check if URL is alive and has job content"""
    try:
        async with httpx.AsyncClient(verify=False, timeout=timeout, follow_redirects=True) as client:
            headers = {"User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36"}
            r = await client.get(url, headers=headers)
            text = r.text
            html_len = len(text)
            
            if r.status_code == 200 and html_len > 200:
                title_m = re.search(r'<title>([^<]+)</title>', text)
                title = title_m.group(1) if title_m else "N/A"
                
                # Check for job-related patterns
                job_links = re.findall(r'href="([^"]*(?:jobDetail|jobdetail|socialxq|detail|position)[^"]*)"', text)
                api_endpoints = re.findall(r'(?:/api/|/job-app/|/search|/recruit)[\w/\-?&=]*', text)
                
                # Detect page type
                is_spa = html_len < 8000 and bool(re.search(r'(?:__NEXT|window\.__|createApp|ReactDOM|vue|angular)', text))
                has_jobs = len(job_links) > 0
                
                return {
                    "id": cid, "url": url, "status": r.status_code, "html_len": html_len,
                    "title": title, "job_links": len(job_links), "job_samples": job_links[:3],
                    "is_spa": is_spa, "api_hints": list(set(api_endpoints))[:5],
                    "alive": True, "has_jobs": has_jobs
                }
            else:
                return {"id": cid, "url": url, "status": r.status_code, "html_len": html_len, "alive": False}
    except Exception as e:
        return {"id": cid, "url": url, "error": str(e)[:200], "alive": False}

async def test_zhiye_ssr(cid, prefix, name, timeout=30):
    """Test zhiye.com SSR template"""
    url = f"https://{prefix}.zhiye.com/social"
    r = await quick_http_check(cid, url, timeout)
    if r.get("alive") and r.get("html_len", 0) > 1000:
        try:
            async with httpx.AsyncClient(verify=False, timeout=timeout, follow_redirects=True) as client:
                headers = {"User-Agent": "Mozilla/5.0"}
                resp = await client.get(url, headers=headers)
                text = resp.text
                # Check for SSR job table rows
                tr_count = len(re.findall(r'<tr[^>]*>', text))
                job_items = len(re.findall(r'(?:joblist-item|jobDetail|socialxq)', text))
                r["tr_count"] = tr_count
                r["job_items"] = job_items
                r["zhiye_viable"] = tr_count > 5 or job_items > 5
        except:
            pass
    return r

async def test_sinopec_playwright():
    """Test Sinopec with Playwright rendering"""
    from playwright.async_api import async_playwright
    results = {"id": "sinopec", "status": "testing"}
    
    try:
        async with async_playwright() as p:
            browser = await p.chromium.launch(headless=True, args=['--no-sandbox', '--disable-gpu', '--disable-dev-shm-usage'])
            page = await browser.new_page()
            
            api_calls = []
            async def handle_response(response):
                url = response.url
                if any(k in url for k in ['api', 'search', 'position', 'job', 'recruit']):
                    try:
                        body = await response.text()
                        if 100 < len(body) < 200000:
                            api_calls.append({"url": url[:200], "len": len(body), "preview": body[:150]})
                    except:
                        pass
            page.on('response', handle_response)
            
            await page.goto("http://job.sinopec.com/", timeout=30000, wait_until='networkidle')
            await asyncio.sleep(4)
            
            title = await page.title()
            content = await page.content()
            results["title"] = title
            results["html_len"] = len(content)
            results["api_count"] = len(api_calls)
            results["api_samples"] = [{"url": a["url"], "preview": a["preview"]} for a in api_calls[:5]]
            
            # Look for job links
            links = await page.query_selector_all('a[href*="job"], a[href*="position"], a[href*="detail"]')
            if links:
                job_urls = []
                for link in links[:10]:
                    href = await link.get_attribute('href')
                    text = (await link.inner_text())[:100]
                    if href:
                        job_urls.append(f"{href} | {text}")
                results["job_links"] = job_urls
            
            await browser.close()
    except Exception as e:
        results["error"] = str(e)[:400]
    
    return results

async def test_china_mobile():
    """Quick China Mobile API test"""
    import httpx
    results = {"id": "china_mobile", "status": "testing"}
    base = "https://hr.10086.cn"
    headers = {"User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36",
               "Content-Type": "application/x-www-form-urlencoded"}
    
    try:
        async with httpx.AsyncClient(verify=False, timeout=30, follow_redirects=True) as client:
            # Get main page
            r = await client.get(f"{base}/", headers=headers)
            results["main_page"] = f"{r.status_code} ({len(r.text)}B)"
            
            # Try various API endpoints
            endpoints = [
                ("GET", "/job-app/job/getHotJobs.do"),
                ("POST", "/job-app/job/getHotJobs.do"),
                ("POST", "/job-app/job/searchJobs.do"),
                ("GET", "/job-app/job/showJobInfo.do"),
                ("POST", "/job-app/job/listJobs.do"),
            ]
            
            for method, ep in endpoints:
                try:
                    ts = str(int(time.time() * 1000))
                    if method == "GET":
                        r2 = await client.get(f"{base}{ep}?timestamp={ts}", headers=headers)
                    else:
                        r2 = await client.post(f"{base}{ep}", headers=headers, data={"timestamp": ts, "pageNo": "1", "pageSize": "10"})
                    resp_text = r2.text[:300] if len(r2.text) < 10000 else r2.text[:300] + "..."
                    results[f"{method} {ep}"] = f"{r2.status_code} ({len(r2.text)}B): {resp_text}"
                except Exception as e2:
                    results[f"{method} {ep}"] = f"Error: {str(e2)[:100]}"
    except Exception as e:
        results["error"] = str(e)[:400]
    
    return results

async def main():
    print("=== JobPal 白名单扩充 2026-05-03 00:34 ===")
    
    from app.services.scraper.sources.company_configs import COMPANY_P0_IDS, COMPANY_P1_IDS, COMPANY_CONFIGS
    p0 = set(COMPANY_P0_IDS); p1 = set(COMPANY_P1_IDS)
    current_total = len(p0) + len(p1)
    all_ids = set(COMPANY_CONFIGS.keys())
    not_wl = sorted(all_ids - p0 - p1)
    print(f"当前白名单: P0={len(p0)}, P1={len(p1)}, 总计={current_total}")
    print(f"未入白名单: {len(not_wl)} 家")
    print(f"本轮重点: sinopec (Playwright), china_mobile (API), + zhiye SSR 候补")
    print()
    
    # === Test 1: zhiye.com SSR candidates (fast HTTP) ===
    print("--- 1. zhiye.com SSR 快速检查 ---")
    zhiye_cands = [
        ("casc", "casc", "中国航天科技"),
        ("cec", "cec", "中国电子"),
        ("cmhk", "cmhk", "招商局集团"),
        ("cscec", "cscec", "中国建筑"),
        ("comac", "comac", "中国商飞"),
        ("picc", "picc", "中国人保"),
        ("sgcc", "sgcc", "国家电网"),
    ]
    zhiye_results = []
    for cid, prefix, name in zhiye_cands:
        r = await test_zhiye_ssr(cid, prefix, name)
        zhiye_results.append(r)
        status = "✅ SSR" if r.get("zhiye_viable") else ("⚠️ SPA" if r.get("is_spa") else "❌ dead/empty")
        print(f"  {cid:15s} {status:10s} | HTML={r.get('html_len',0):,}B | TRs={r.get('tr_count',0)} | jobItems={r.get('job_items',0)} | jobs={r.get('job_links',0)}")
    print()
    
    # === Test 2: China Mobile API ===
    print("--- 2. China Mobile API 测试 ---")
    cm_r = await test_china_mobile()
    for k, v in cm_r.items():
        print(f"  {k}: {v}")
    print()
    
    # === Test 3: Sinopec Playwright (if playwright available) ===
    print("--- 3. Sinopec Playwright 渲染 ---")
    try:
        import playwright
        print("  Playwright available, running...")
        sinopec_r = await test_sinopec_playwright()
        for k, v in sinopec_r.items():
            if k != "api_samples":
                print(f"  {k}: {v}")
        if sinopec_r.get("api_samples"):
            print("  API calls found:")
            for a in sinopec_r["api_samples"][:5]:
                print(f"    {a['url']}")
                print(f"    → {a['preview'][:120]}")
    except ImportError:
        print("  Playwright not installed, skipping")
        sinopec_r = {"id": "sinopec", "error": "playwright not installed"}
    print()
    
    # === Test 4: Quick URL checks for remaining SOE/banks ===
    print("--- 4. 其他央企/银行快速连通性检查 ---")
    remaining = [
        ("abc", "http://job.abchina.com/", "中国农业银行"),
        ("boc", "https://campus.chinahr.com/boc", "中国银行"),
        ("bocom", "http://job.bankcomm.com/", "交通银行"),
        ("ccb", "http://job.ccb.com/", "中国建设银行"),
        ("icbc", "http://job.icbc.com.cn/", "中国工商银行"),
        ("psbc", "http://job.psbc.com/", "邮储银行"),
        ("cnpc", "https://zhaopin.cnpc.com.cn/", "中国石油"),
        ("crc", "https://hr.crc.com.cn/", "华润集团"),
        ("crec", "http://job.crec.cn/", "中国中铁"),
        ("china_telecom", "https://www.chinatelecom.com.cn/jobs/", "中国电信"),
        ("china_unicom", "http://hr.chinaunicom.com/", "中国联通"),
        ("china_life", "http://job.e-chinalife.com/", "中国人寿"),
        ("catl", "https://hr.catl.com/", "宁德时代"),
        ("microsoft_cn", "https://apply.careers.microsoft.com/careers", "微软中国"),
    ]
    alive = []
    dead = []
    for cid, url, name in remaining:
        r = await quick_http_check(cid, url, timeout=15)
        if r.get("alive"):
            print(f"  ✅ {cid:20s} {name:10s} | {r['status']} | {r['html_len']:,}B | {'SPA' if r.get('is_spa') else 'SSR'}")
            alive.append(r)
        else:
            print(f"  ❌ {cid:20s} {name:10s} | {r.get('status','?')} | {r.get('html_len',0):,}B | {r.get('error','')}")
            dead.append(r)
    print()
    
    # === Summary ===
    print("=" * 60)
    print("📊 本轮汇总")
    print(f"当前白名单总数: {current_total} (P0={len(p0)}, P1={len(p1)})")
    
    viable_zhiye = [r for r in zhiye_results if r.get("zhiye_viable")]
    print(f"\nzhiye.com SSR 可用候补: {len(viable_zhiye)}")
    for r in viable_zhiye:
        print(f"  ➕ {r['id']} | {r.get('title','')} | {r.get('html_len',0):,}B | {r.get('tr_count',0)} rows")
    
    print(f"\n可连通但需 Playwright/API 的候选: {len([r for r in alive if r.get('is_spa')])} 家 SPA")
    for r in [r for r in alive if r.get('is_spa')]:
        print(f"  ⚙️ {r['id']:25s} | {r.get('title','')[:50]}")
    
    print(f"\n完全不可达: {len(dead)} 家")
    for r in dead:
        print(f"  ❌ {r['id']:25s} | {r.get('status','?')} | {r.get('error','')}")

asyncio.run(main())
