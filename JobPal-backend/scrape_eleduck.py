#!/usr/bin/env python3
"""
电鸭定期抓取脚本（使用 Feed API）

建议每小时运行一次
"""
import asyncio
from datetime import datetime
from app.services.scraper.sources.eleduck import EleduckScraper
from app.database import SessionLocal
from app.models.job_listing import JobListing


async def main():
    timestamp = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    print(f"[{timestamp}] 🦆 开始抓取电鸭...")
    
    scraper = EleduckScraper()
    
    try:
        jobs = await scraper.fetch_job_list()
        print(f"   抓取到 {len(jobs)} 个职位")
        
        if not jobs:
            print("   ⚠️  未找到新职位")
            return
        
        db = SessionLocal()
        new_count = 0
        duplicate_count = 0
        
        try:
            for job in jobs:
                # 检查是否已存在
                existing = db.query(JobListing).filter_by(
                    source='eleduck',
                    source_id=job.source_id
                ).first()
                
                if not existing:
                    db_job = JobListing(
                        title=job.title,
                        company=job.company,
                        url=job.url,
                        source=job.source,
                        source_id=job.source_id,
                        city=job.city,
                        salary_min=job.salary_min,
                        salary_max=job.salary_max,
                        description=job.description,
                        is_remote=job.is_remote,
                        pub_date=job.pub_date or datetime.now(),
                    )
                    db.add(db_job)
                    new_count += 1
                else:
                    duplicate_count += 1
            
            db.commit()
            print(f"   ✅ 新增 {new_count} 个职位")
            if duplicate_count > 0:
                print(f"   ⏭️  跳过 {duplicate_count} 个（已存在）")
        
        finally:
            db.close()
    
    finally:
        await scraper.close()


if __name__ == "__main__":
    asyncio.run(main())
