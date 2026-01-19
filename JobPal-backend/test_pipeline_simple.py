#!/usr/bin/env python3
"""
Simple test to verify the pipeline works
"""
import asyncio
import sys
import os

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from app.services.scraper.sources.v2ex import V2EXScraper

async def simple_test():
    """Simple test: fetch 1 page, get 1 detail, check parsing"""
    print("="*60)
    print("Simple Pipeline Test")
    print("="*60)
    
    scraper = V2EXScraper()
    
    # Step 1: Fetch list
    print("\n[1/3] Fetching job list...")
    jobs = await scraper.fetch_job_list(page=1)
    print(f"✓ Found {len(jobs)} jobs")
    
    if not jobs:
        print("❌ No jobs found!")
        return
    
    # Show first job
    first_job = jobs[0]
    print(f"\nFirst job:")
    print(f"  Title: {first_job.title}")
    print(f"  Company: {first_job.company}")
    print(f"  City: {first_job.city}")
    print(f"  URL: {first_job.url}")
    
    # Step 2: Fetch detail
    print(f"\n[2/3] Fetching job detail...")
    detail = await scraper.fetch_job_detail(first_job.url)
    
    if not detail:
        print("❌ Failed to fetch detail!")
        return
    
    print(f"✓ Got detail")
    print(f"  Description length: {len(detail.description or '')} chars")
    
    # Step 3: Test parsing
    print(f"\n[3/3] Testing parsers...")
    
    # Test multi-position detection
    from app.services.multi_position_detector import get_multi_position_detector
    detector = get_multi_position_detector()
    
    is_multi = detector.detect_multiple_positions(detail.description or "")
    print(f"  Multi-position: {is_multi}")
    
    # Test JD parsing
    if detail.description and len(detail.description) > 50:
        from app.services.jd_parser import get_jd_parser
        parser = get_jd_parser()
        
        result = parser.parse_jd(detail.description, title=detail.title)
        print(f"  JD parse success: {result.get('parse_success')}")
        
        if result.get('company_intro'):
            print(f"  ✓ Company intro extracted")
        if result.get('job_requirements'):
            print(f"  ✓ Job requirements extracted")
        if result.get('job_responsibilities'):
            print(f"  ✓ Job responsibilities extracted")
    
    # Test contact extraction
    from app.services.contact_extractor import get_contact_extractor
    contact_extractor = get_contact_extractor()
    
    contacts = contact_extractor.extract_all_contacts(detail.description or "")
    if any(contacts.values()):
        print(f"  ✓ Contacts extracted:")
        if contacts.get('contact_email'):
            print(f"    Email: {contacts['contact_email']}")
        if contacts.get('contact_phone'):
            print(f"    Phone: {contacts['contact_phone']}")
        if contacts.get('contact_wechat'):
            print(f"    WeChat: {contacts['contact_wechat']}")
    
    await scraper.close()
    
    print("\n" + "="*60)
    print("✅ Test completed successfully!")
    print("="*60)

if __name__ == "__main__":
    try:
        asyncio.run(simple_test())
    except KeyboardInterrupt:
        print("\n\n⚠️  Interrupted by user")
    except Exception as e:
        print(f"\n\n❌ Error: {e}")
        import traceback
        traceback.print_exc()
