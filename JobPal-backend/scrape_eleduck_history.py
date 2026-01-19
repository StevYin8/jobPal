#!/usr/bin/env python3
"""
电鸭历史数据抓取脚本

使用 Playwright 滚动加载获取历史数据
"""
import asyncio
import argparse
from datetime import datetime, timedelta
from app.services.scraper.sources.eleduck_playwright import EleduckPlaywrightScraper
from app.database import SessionLocal
from app.models.job_listing import JobListing


async def scrape_history(scrolls=10, save_to_db=True):
    """
    抓取历史数据
    
    Args:
        scrolls: 滚动次数（每次约 30 条帖子）
        save_to_db: 是否保存到数据库
    """
    print(f"🦆 开始抓取电鸭历史数据...")
    print(f"   滚动次数: {scrolls}")
    print(f"   预计帖子数: ~{scrolls * 30}")
    print(f"   预计时间: ~{scrolls * 5} 秒")
    print("=" * 60)
    
    scraper = EleduckPlaywrightScraper(headless=True)
    
    try:
        # 使用滚动次数作为 page 参数
        jobs = await scraper.fetch_job_list(page=scrolls)
        
        print(f"\n✅ 抓取完成！找到 {len(jobs)} 个职位")
        
        if save_to_db and jobs:
            print(f"\n💾 保存到数据库...")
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
                print(f"   ✅ 新增: {new_count} 个")
                print(f"   ⏭️  跳过: {duplicate_count} 个（已存在）")
            
            finally:
                db.close()
        
        # 显示统计
        print(f"\n📊 数据统计:")
        print(f"   总职位数: {len(jobs)}")
        
        # 按日期统计
        from collections import Counter
        dates = [job.pub_date.date() if job.pub_date else None for job in jobs]
        date_counts = Counter(dates)
        
        print(f"\n   最近发布:")
        for date, count in sorted(date_counts.items(), reverse=True)[:5]:
            if date:
                print(f"     {date}: {count} 个")
        
        # 按城市统计
        cities = [job.city for job in jobs if job.city]
        city_counts = Counter(cities)
        
        if city_counts:
            print(f"\n   热门城市:")
            for city, count in city_counts.most_common(5):
                print(f"     {city}: {count} 个")
        
        # 远程职位
        remote_count = sum(1 for job in jobs if job.is_remote)
        print(f"\n   远程职位: {remote_count} 个 ({remote_count/len(jobs)*100:.1f}%)")
        
    finally:
        await scraper.close()
    
    print(f"\n✅ 完成！")


def main():
    parser = argparse.ArgumentParser(description='抓取电鸭历史数据')
    parser.add_argument('--scrolls', type=int, default=10, 
                       help='滚动次数（默认 10，约 300 条帖子）')
    parser.add_argument('--no-save', action='store_true',
                       help='不保存到数据库（仅测试）')
    
    args = parser.parse_args()
    
    asyncio.run(scrape_history(
        scrolls=args.scrolls,
        save_to_db=not args.no_save
    ))


if __name__ == "__main__":
    main()
