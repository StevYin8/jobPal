#!/usr/bin/env python3
"""Test Cainiao scraper fix - writes output to file."""
import sys, os, asyncio, traceback

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
OUTPUT = "/tmp/cainiao_test_result.txt"

def log(msg):
    with open(OUTPUT, "a") as f:
        f.write(msg + "\n")

async def test():
    log("=== Cainiao Scraper Test ===")
    try:
        from app.services.scraper.sources.company_career_scraper import CompanyCareerScraper
        from app.services.scraper.sources.company_configs import COMPANY_CONFIGS
        config = COMPANY_CONFIGS['cainiao']
        log(f"Config: selector={config.job_item_selector}, wait_for={config.wait_for}")
        log(f"Fields: {list(config.list_fields.keys())}")

        scraper = CompanyCareerScraper(config=config, headless=True)
        try:
            jobs = await scraper.fetch_all_jobs(max_pages=1, fetch_details=False)
            total = len(jobs)
            has_url = sum(1 for j in jobs if j.url)
            has_city = sum(1 for j in jobs if j.city)
            log(f"RESULT: Total={total} URL={has_url}/{total} City={has_city}/{total}")
            for j in jobs[:8]:
                log(f"  title: {j.title}")
                log(f"  url:   {j.url[:80] if j.url else 'NO_URL'}")
                log(f"  city:  {j.city or 'NO_CITY'}")
                log("  ---")
        finally:
            await scraper.close()
    except Exception as e:
        log(f"ERROR: {e}")
        log(traceback.format_exc())
    log("=== DONE ===")

if __name__ == "__main__":
    # Clear previous output
    with open(OUTPUT, "w") as f:
        f.write("")
    asyncio.run(test())
