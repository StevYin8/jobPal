#!/usr/bin/env python3
import sys
import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

print("Starting test...")

try:
    import asyncio
    print("✓ asyncio imported")
    
    from app.services.scraper.sources.v2ex import V2EXScraper
    print("✓ V2EXScraper imported")
    
    from app.services.multi_position_detector import get_multi_position_detector
    print("✓ MultiPositionDetector imported")
    
    from app.services.jd_parser import get_jd_parser
    print("✓ JDParser imported")
    
    async def quick_test():
        scraper = V2EXScraper()
        print("\n[1] Fetching job list...")
        jobs = await scraper.fetch_job_list(page=1)
        print(f"✓ Found {len(jobs)} jobs")
        
        if jobs:
            job = jobs[0]
            print(f"\n[2] First job:")
            print(f"  Title: {job.title}")
            print(f"  Company: {job.company}")
            print(f"  City: {job.city}")
            print(f"  URL: {job.url}")
            
            print(f"\n[3] Fetching detail...")
            detail = await scraper.fetch_job_detail(job.url)
            
            if detail and detail.description:
                print(f"✓ Got JD: {len(detail.description)} chars")
                print(f"  Preview: {detail.description[:100]}...")
                
                print(f"\n[4] Testing multi-position detection...")
                detector = get_multi_position_detector()
                is_multi = detector.detect_multiple_positions(detail.description)
                print(f"  Multi-position: {is_multi}")
                
                print(f"\n[5] Testing JD parsing...")
                parser = get_jd_parser()
                result = parser.parse_jd(detail.description, title=detail.title)
                print(f"  Parse success: {result.get('parse_success')}")
                
                if result.get('company_intro'):
                    print(f"  Company intro: {len(result['company_intro'])} chars")
                if result.get('job_requirements'):
                    print(f"  Requirements: {len(result['job_requirements'])} chars")
                if result.get('job_responsibilities'):
                    print(f"  Responsibilities: {len(result['job_responsibilities'])} chars")
                if result.get('contact_email'):
                    print(f"  Email: {result['contact_email']}")
            else:
                print("✗ No JD content")
        
        await scraper.close()
        print("\n✓ Test completed!")
    
    asyncio.run(quick_test())
    
except Exception as e:
    print(f"\n❌ Error: {e}")
    import traceback
    traceback.print_exc()
