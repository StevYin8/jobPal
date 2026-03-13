#!/usr/bin/env python3
"""
Test PRD stage-2 P0/P1 company configurations - verify the 14 target companies can be scraped.
"""
import sys
import os
import asyncio
from typing import List, Tuple

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from app.services.scraper.sources.company_configs import (
    COMPANY_CONFIGS,
    COMPANY_P0_IDS,
    COMPANY_P1_IDS,
)
from app.services.scraper.sources.company_career_scraper import CompanyCareerScraper


# PRD stage-2 target companies: P0(8) + P1(6) = 14
P0_P1_COMPANIES = [*COMPANY_P0_IDS, *COMPANY_P1_IDS]


async def test_company(company_id: str, timeout: int = 30) -> Tuple[bool, str, int]:
    """Test a single company scraper."""
    try:
        config = COMPANY_CONFIGS.get(company_id)
        if not config:
            return False, f"Config not found for {company_id}", 0
            
        scraper = CompanyCareerScraper(config)
        
        # Set shorter timeout for testing
        scraper.config.wait_time = min(scraper.config.wait_time, 10000)
        
        print(f"Testing {config.company_name} ({company_id})...")
        
        # Use asyncio.wait_for to enforce timeout
        jobs = await asyncio.wait_for(scraper.fetch_job_list(page=1), timeout=timeout)
        
        job_count = len(jobs) if jobs else 0
        success = job_count > 0
        
        await scraper.close()
        
        if success:
            return True, f"✅ {config.company_name}: {job_count} jobs", job_count
        else:
            return False, f"❌ {config.company_name}: 0 jobs", 0
            
    except asyncio.TimeoutError:
        return False, f"⏰ {company_id}: Timeout", 0
    except Exception as e:
        return False, f"❌ {company_id}: Error - {str(e)[:100]}", 0


async def main():
    """Test all P0/P1 companies."""
    print(f"Testing {len(P0_P1_COMPANIES)} P0/P1 companies...\n")
    
    results = []
    successful = 0
    
    # Test companies in batches to avoid overwhelming the system
    batch_size = 5
    for i in range(0, len(P0_P1_COMPANIES), batch_size):
        batch = P0_P1_COMPANIES[i:i + batch_size]
        print(f"Batch {i//batch_size + 1}/{(len(P0_P1_COMPANIES) + batch_size - 1)//batch_size}")
        
        batch_tasks = [test_company(company_id) for company_id in batch]
        batch_results = await asyncio.gather(*batch_tasks, return_exceptions=True)
        
        for j, result in enumerate(batch_results):
            if isinstance(result, Exception):
                company_id = batch[j]
                error_msg = f"❌ {company_id}: Exception - {str(result)[:100]}"
                results.append((False, error_msg, 0))
            else:
                results.append(result)
                if result[0]:
                    successful += 1
        
        # Wait between batches
        if i + batch_size < len(P0_P1_COMPANIES):
            await asyncio.sleep(2)
    
    # Print summary
    print("\n" + "="*60)
    print("TEST RESULTS SUMMARY")
    print("="*60)
    
    for success, message, count in results:
        print(message)
    
    print(f"\nTotal: {len(P0_P1_COMPANIES)} companies")
    print(f"Successful: {successful} companies")
    print(f"Failed: {len(P0_P1_COMPANIES) - successful} companies")
    print(f"Success rate: {successful/len(P0_P1_COMPANIES)*100:.1f}%")
    
    if successful == len(P0_P1_COMPANIES):
        print("\n🎉 All P0/P1 companies are working correctly!")
        return True
    else:
        print(f"\n⚠️  {len(P0_P1_COMPANIES) - successful} companies need attention")
        return False


if __name__ == "__main__":
    success = asyncio.run(main())
    sys.exit(0 if success else 1)