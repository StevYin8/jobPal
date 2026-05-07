#!/usr/bin/env python3
"""JobPal quick focus: BOC deep parse + Sinopec Playwright test"""
import asyncio, re, sys, os
sys.path.insert(0, "/Users/stev/Projects/jobPal/JobPal-backend")
import httpx

async def check_boc():
    """Deep check BOC ChinaHR campus page for job listings"""
    url = "https://campus.chinahr.com/boc"
    async with httpx.AsyncClient(verify=False, timeout=30, follow_redirects=True) as c:
        r = await c.get(url, headers={"User-Agent": "Mozilla/5.0"})
        text = r.text
        
        print(f"=== BOC 中国银行 ===")
        print(f"URL: {url} → Status: {r.status_code}, Size: {len(text):,}B")
        
        # Title
        t = re.search(r'<title>([^<]+)</title>', text)
        print(f"Title: {t.group(1) if t else 'N/A'}")
        
        # Look for job-related links
        jobs = re.findall(r'href="([^"]*(?:job|position|detail|zwxq|zw)[^"]*)"', text, re.I)
        print(f"Job-like links: {len(jobs)}")
        for j in jobs[:10]:
            print(f"  {j[:150]}")
        
        # Look for script data / JSON embedded
        scripts = re.findall(r'<script[^>]*>([^<]{50,2000})</script>', text)
        job_data_scripts = [s for s in scripts if any(k in s for k in ['job', 'position', 'zw', '招聘'])]
        print(f"Job-data scripts: {len(job_data_scripts)}")
        for s in job_data_scripts[:3]:
            print(f"  {s[:200]}")
        
        # Check for SSR job cards/items
        job_cards = re.findall(r'(?:class="[^"]*(?:job-card|job-item|position-card|zw-card|joblist)[^"]*)"', text, re.I)
        print(f"Job card classes: {len(job_cards)}")
        
        # API endpoints
        apis = re.findall(r'["\']([^"\']*(?:/api/)[^"\']*)["\']', text)
        api_jobs = [a for a in apis if any(k in a for k in ['job', 'position', 'list', 'search'])]
        print(f"Job API hints: {api_jobs[:10]}")
        
        return {"id": "boc", "status": "checked", "html_len": len(text), "job_links": len(jobs)}

async def check_cmhk():
    """Deep check CMHK page"""
    url = "http://job.cmhk.com/"
    try:
        async with httpx.AsyncClient(verify=False, timeout=30, follow_redirects=True) as c:
            r = await c.get(url, headers={"User-Agent": "Mozilla/5.0"})
            text = r.text
            
            print(f"\n=== CMHK 招商局 ===")
            print(f"URL: {url} → Status: {r.status_code}, Size: {len(text):,}B")
            
            t = re.search(r'<title>([^<]+)</title>', text)
            print(f"Title: {t.group(1) if t else 'N/A'}")
            
            jobs = re.findall(r'href="([^"]*(?:job|position|detail|recruit)[^"]*)"', text, re.I)
            print(f"Job-like links: {len(jobs)}")
            for j in jobs[:10]:
                print(f"  {j[:150]}")
            
            apis = re.findall(r'["\']([^"\']*(?:/api/)[^"\']*)["\']', text)
            print(f"API hints: {apis[:10]}")
            
            return {"id": "cmhk", "status": "checked", "html_len": len(text), "job_links": len(jobs)}
    except Exception as e:
        print(f"  Error: {e}")
        return {"id": "cmhk", "error": str(e)[:200]}

async def test_sinopec_pw():
    """Test Sinopec with Playwright"""
    from playwright.async_api import async_playwright
    print(f"\n=== Sinopec 中国石化 (Playwright) ===")
    
    try:
        async with async_playwright() as p:
            browser = await p.chromium.launch(headless=True, args=['--no-sandbox', '--disable-gpu'])
            page = await browser.new_page()
            
            api_calls = []
            async def handle_resp(response):
                url = response.url
                if any(k in url for k in ['api', 'job', 'position', 'search', 'recruit']):
                    try:
                        body = await response.text()
                        if 100 < len(body) < 100000:
                            api_calls.append({"url": url[:200], "len": len(body), "preview": body[:200]})
                    except:
                        pass
            page.on('response', handle_resp)
            
            await page.goto("http://job.sinopec.com/", timeout=30000, wait_until='networkidle')
            await asyncio.sleep(5)
            
            title = await page.title()
            content = await page.content()
            print(f"Title: {title}, HTML: {len(content):,}B")
            
            # Check for Vue/React app rendered content
            text_content = await page.inner_text('body')
            # Look for job-related text
            job_lines = [l for l in text_content.split('\n') if l.strip() and len(l) < 200]
            print(f"Text lines (~body): {len(job_lines)}")
            for line in job_lines[:30]:
                line = line.strip()
                if line:
                    print(f"  {line[:120]}")
            
            # Check API calls
            print(f"\nAPI calls captured: {len(api_calls)}")
            for ac in api_calls[:10]:
                print(f"  {ac['url']}")
                print(f"  → {ac['preview'][:150]}")
            
            # Look for clickable elements
            links = await page.query_selector_all('a[href]')
            job_links = []
            for link in links:
                href = await link.get_attribute('href')
                text = (await link.inner_text()).strip()
                if href and any(k in (href+text).lower() for k in ['job', 'position', 'recruit', 'social', '校园', '社会', '招聘', '岗位']):
                    job_links.append(f"{href[:120]} | {text[:60]}")
            print(f"\nJob-related links: {len(job_links)}")
            for l in job_links[:20]:
                print(f"  {l}")
            
            await browser.close()
            return {"id": "sinopec", "title": title, "html_len": len(content), "api_count": len(api_calls), 
                    "job_links": len(job_links), "job_link_samples": job_links[:10]}
    except Exception as e:
        print(f"  Error: {e}")
        return {"id": "sinopec", "error": str(e)[:400]}

async def main():
    boc_r = await check_boc()
    cmhk_r = await check_cmhk()
    sinopec_r = await test_sinopec_pw()
    
    print("\n=== SUMMARY ===")
    print(f"BOC: {boc_r}")
    print(f"CMHK: {cmhk_r}")
    print(f"Sinopec: {sinopec_r}")

asyncio.run(main())
