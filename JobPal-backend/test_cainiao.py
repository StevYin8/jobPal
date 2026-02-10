#!/usr/bin/env python3
"""Test Cainiao scraper fix."""
import sys, os, asyncio
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from app.services.scraper.sources.company_career_scraper import CompanyCareerScraper
from app.services.scraper.sources.company_configs import COMPANY_CONFIGS

async def test():
    config = COMPANY_CONFIGS['cainiao']
    print(f"Config: selector={config.job_item_selector}, wait_for={config.wait_for}", flush=True)
    scraper = CompanyCareerScraper(config=config, headless=True)
    try:
        jobs = await scraper.fetch_all_jobs(max_pages=1, fetch_details=False)
        total = len(jobs)
        has_url = sum(1 for j in jobs if j.url)
        has_city = sum(1 for j in jobs if j.city)
        print(f"\n{'='*60}", flush=True)
        print(f"RESULT: Total={total} URL={has_url}/{total} City={has_city}/{total}", flush=True)
        print(f"{'='*60}", flush=True)
        for j in jobs[:8]:
            print(f"  {j.title}", flush=True)
            print(f"    URL:  {j.url[:80] if j.url else 'NO_URL'}", flush=True)
            print(f"    City: {j.city or 'NO_CITY'}", flush=True)
    finally:
        await scraper.close()

if __name__ == "__main__":
    asyncio.run(test())
