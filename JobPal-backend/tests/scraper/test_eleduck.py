"""测试电鸭爬虫"""
import asyncio
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent.parent))

from app.services.scraper.sources.eleduck import EleduckScraper


async def test_eleduck():
    print("=" * 60)
    print("测试电鸭爬虫")
    print("=" * 60)
    
    scraper = EleduckScraper()
    
    print("\n正在抓取电鸭社区第1页...")
    print("-" * 40)
    jobs = await scraper.fetch_job_list(page=1)
    
    print(f"✓ 找到 {len(jobs)} 个职位\n")
    
    if jobs:
        for i, job in enumerate(jobs[:3], 1):
            print(f"\n职位 {i}:")
            print(f"  标题: {job.title}")
            print(f"  公司: {job.company}")
            print(f"  城市: {job.city or '未知'}")
            print(f"  薪资: {job.salary_raw or '未提供'}")
            print(f"  远程: {'是' if job.is_remote else '否'}")
            print(f"  链接: {job.url}")
        
        if len(jobs) > 3:
            print(f"\n... 还有 {len(jobs) - 3} 个职位")
    
    await scraper.close()


if __name__ == "__main__":
    asyncio.run(test_eleduck())
