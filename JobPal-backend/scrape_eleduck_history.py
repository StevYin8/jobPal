#!/usr/bin/env python3
"""
电鸭历史数据抓取脚本（优化版）

🚀 优化特性：
1. 解析前批量检查重复：先提取所有帖子 URL，一次性查询数据库
2. 批量保存：每解析 N 个职位就保存一次数据库
3. 节省 LLM 调用：重复的职位不进入详情页解析

使用 Playwright 滚动加载获取历史数据
"""
import asyncio
import argparse
from datetime import datetime, timedelta
from app.services.scraper.sources.eleduck_playwright import EleduckPlaywrightScraper
from app.database import SessionLocal
from app.models.job_listing import JobListing


async def scrape_history(scrolls=10, save_to_db=True, batch_size=10):
    """
    抓取历史数据（优化版）
    
    Args:
        scrolls: 滚动次数（每次约 30 条帖子）
        save_to_db: 是否保存到数据库
        batch_size: 每多少个保存一次数据库
    """
    print(f"🦆 开始抓取电鸭历史数据（优化版）...")
    print(f"   滚动次数: {scrolls}")
    print(f"   预计帖子数: ~{scrolls * 30}")
    print(f"   预计时间: ~{scrolls * 5} 秒")
    print(f"   批量保存: 每 {batch_size} 个保存一次")
    print("=" * 60)
    print("🚀 优化特性：")
    print("   ✅ 解析前批量检查重复（节省 LLM 调用）")
    print(f"   ✅ 每 {batch_size} 个保存一次数据库")
    print("=" * 60)
    
    scraper = EleduckPlaywrightScraper(headless=True)
    
    try:
        # 使用新的优化参数
        # - check_duplicate=True: 解析前批量检查重复
        # - save_batch_size: 每 N 个保存一次（不保存时设为 0）
        jobs = await scraper.fetch_job_list(
            page=scrolls,
            check_duplicate=True,  # 解析前检查重复，避免浪费 LLM 调用
            save_batch_size=batch_size if save_to_db else 0,
        )
        
        print(f"\n✅ 抓取完成！找到 {len(jobs)} 个职位")
        
        # 注意：save_batch_size > 0 时，jobs 已经在 fetch_job_list 中自动保存了
        if save_to_db and jobs:
            print(f"\n💾 数据已在抓取过程中批量保存（每 {batch_size} 个一批）")
        
        # 显示统计
        if jobs:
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
            if len(jobs) > 0:
                print(f"\n   远程职位: {remote_count} 个 ({remote_count/len(jobs)*100:.1f}%)")
        
    finally:
        await scraper.close()
    
    print(f"\n✅ 完成！")


def main():
    parser = argparse.ArgumentParser(description='抓取电鸭历史数据（优化版）')
    parser.add_argument('--scrolls', type=int, default=10, 
                       help='滚动次数（默认 10，约 300 条帖子）')
    parser.add_argument('--no-save', action='store_true',
                       help='不保存到数据库（仅测试）')
    parser.add_argument('--batch-size', type=int, default=10,
                       help='每多少个保存一次数据库（默认10）')
    
    args = parser.parse_args()
    
    asyncio.run(scrape_history(
        scrolls=args.scrolls,
        save_to_db=not args.no_save,
        batch_size=args.batch_size
    ))


if __name__ == "__main__":
    main()
