#!/usr/bin/env python3
"""
电鸭爬虫 - 日常运行脚本（增量更新）

每天凌晨 1 点运行，获取最新的 25 条帖子
"""
import asyncio
import sys
from pathlib import Path
from datetime import datetime

# 添加项目路径
sys.path.insert(0, str(Path(__file__).parent.parent))

from app.services.scraper.sources.eleduck import EleduckScraper
from app.database import SessionLocal
from app.models.job_listing import JobListing


async def main():
    """日常运行：增量更新"""
    timestamp = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    print(f"[{timestamp}] 🦆 电鸭爬虫 - 日常运行（增量更新）")
    
    scraper = EleduckScraper()
    
    try:
        # 获取最新 25 条
        jobs = await scraper.fetch_job_list()
        
        if not jobs:
            print(f"[{timestamp}] ⚠️  未找到新职位")
            return True
        
        print(f"[{timestamp}] 抓取到 {len(jobs)} 条帖子")
        
        # 保存到数据库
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
                        raw_title=job.raw_title,
                        company=job.company,
                        url=job.url,
                        source=job.source,
                        source_id=job.source_id,
                        city=job.city,
                        salary_min=job.salary_min,
                        salary_max=job.salary_max,
                        salary_raw=job.salary_raw,
                        description=job.description,
                        is_remote=job.is_remote,
                        pub_date=job.pub_date or datetime.now(),
                    )
                    db.add(db_job)
                    new_count += 1
                else:
                    duplicate_count += 1
            
            db.commit()
            print(f"[{timestamp}] ✅ 新增 {new_count} 个职位", end="")
            if duplicate_count > 0:
                print(f"，跳过 {duplicate_count} 个（已存在）")
            else:
                print()
        
        finally:
            db.close()
        
        return True
    
    except Exception as e:
        print(f"[{timestamp}] ❌ 错误: {e}")
        return False
    
    finally:
        await scraper.close()


if __name__ == "__main__":
    success = asyncio.run(main())
    sys.exit(0 if success else 1)
