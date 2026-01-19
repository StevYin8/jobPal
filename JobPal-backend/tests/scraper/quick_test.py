#!/usr/bin/env python3
"""
Quick test for scrapers - test basic functionality.

Usage:
    python3 tests/scraper/quick_test.py
    python3 tests/scraper/quick_test.py v2ex
    python3 tests/scraper/quick_test.py eleduck
"""
import sys
import os
import asyncio
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))

from app.services.scraper.factory import ScraperFactory


async def test_scraper(source_name):
    """Test a scraper"""
    print(f"\n{'='*60}")
    print(f"Testing {source_name.upper()} scraper")
    print(f"{'='*60}\n")
    
    try:
        scraper = ScraperFactory.create(source_name)
        print(f"✅ Created scraper: {scraper}")
        
        print(f"\nFetching jobs from {source_name}...")
        jobs = await scraper.fetch_job_list(page=1)
        
        print(f"✅ Found {len(jobs)} jobs\n")
        
        if jobs:
            for i, job in enumerate(jobs[:3], 1):
                print(f"[{i}] {job.title}")
                print(f"    Company: {job.company}")
                print(f"    City: {job.city or 'N/A'}")
                print(f"    Salary: {job.salary_raw or 'N/A'}")
                print(f"    Remote: {'Yes' if job.is_remote else 'No'}")
                print()
        
        await scraper.close()
        return True
        
    except Exception as e:
        print(f"❌ Error: {e}")
        import traceback
        traceback.print_exc()
        return False


async def main():
    available = ScraperFactory.get_available_sources()
    print(f"Available scrapers: {', '.join(available)}")
    
    if len(sys.argv) > 1:
        source = sys.argv[1]
        if source in available:
            await test_scraper(source)
        else:
            print(f"Unknown scraper: {source}")
    else:
        for source in available:
            success = await test_scraper(source)
            if not success:
                break
            await asyncio.sleep(2)


if __name__ == "__main__":
    asyncio.run(main())
