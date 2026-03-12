#!/usr/bin/env python3
"""Quick smoke test for specific companies"""

import asyncio
import sys
sys.path.insert(0, '.')

from app.services.scraper.sources.company_career_scraper import CompanyCareerScraper
from app.services.scraper.sources.company_configs import get_config_by_id


async def test_company(company_id: str):
    """Test a single company and return results"""
    config = get_config_by_id(company_id)
    if not config:
        print(f"❌ {company_id}: 配置不存在")
        return None
    
    print(f"\n{'='*60}")
    print(f"测试: {config.company_name} ({company_id})")
    print(f"URL: {config.career_url}")
    print(f"{'='*60}")
    
    scraper = CompanyCareerScraper(config)
    
    try:
        jobs = await scraper.fetch_all_jobs()
        
        if not jobs:
            print(f"⚠️  0 个职位")
            return {"jobs": 0, "url": 0, "city": 0, "desc": 0}
        
        # 统计字段覆盖率
        total = len(jobs)
        url_count = sum(1 for j in jobs if j.get('url'))
        city_count = sum(1 for j in jobs if j.get('city'))
        desc_count = sum(1 for j in jobs if j.get('description'))
        
        url_pct = int(url_count / total * 100) if total > 0 else 0
        city_pct = int(city_count / total * 100) if total > 0 else 0
        desc_pct = int(desc_count / total * 100) if total > 0 else 0
        
        print(f"\n✅ 职位={total}  url={url_pct}%  city={city_pct}%  desc={desc_pct}%")
        
        # 显示前3个职位
        for i, job in enumerate(jobs[:3]):
            print(f"\n  #{i+1}: {job.get('title', '-')[:40]}")
            print(f"       City: {job.get('city', '-')[:20]}")
            print(f"       URL:  {job.get('url', '-')[:60]}")
            desc = job.get('description', '')
            if desc:
                print(f"       Desc: {len(desc)}字")
        
        return {
            "jobs": total,
            "url": url_pct,
            "city": city_pct,
            "desc": desc_pct
        }
        
    except Exception as e:
        print(f"❌ 错误: {e}")
        import traceback
        traceback.print_exc()
        return None


async def main():
    companies = sys.argv[1:] if len(sys.argv) > 1 else ["tencent_games", "netease_games"]
    
    print("🦞 Quick Smoke Test")
    print(f"测试公司: {', '.join(companies)}")
    
    results = {}
    for company_id in companies:
        result = await test_company(company_id)
        results[company_id] = result
    
    print("\n" + "="*60)
    print("汇总")
    print("="*60)
    for cid, r in results.items():
        if r:
            status = "✅" if r['city'] > 0 else "❌"
            print(f"  {status} {cid}: jobs={r['jobs']} city={r['city']}% desc={r['desc']}%")
        else:
            print(f"  ❌ {cid}: 失败")


if __name__ == "__main__":
    asyncio.run(main())