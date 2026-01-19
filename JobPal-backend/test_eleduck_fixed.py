#!/usr/bin/env python3
"""
测试修复后的电鸭爬虫
"""
import asyncio
import sys
from pathlib import Path

# 添加项目根目录到路径
sys.path.insert(0, str(Path(__file__).parent))

from app.services.scraper.sources.eleduck_playwright import EleduckPlaywrightScraper


async def test_eleduck_scraper():
    """测试电鸭爬虫"""
    print("=" * 80)
    print("测试修复后的电鸭爬虫")
    print("=" * 80)
    
    scraper = EleduckPlaywrightScraper(headless=True)
    
    try:
        # 测试抓取第1页
        print("\n测试1: 抓取第1页...")
        jobs_page1 = await scraper.fetch_job_list(page=1)
        print(f"✓ 第1页抓取到 {len(jobs_page1)} 个职位")
        
        # 显示前5个职位
        print("\n前5个职位:")
        for i, job in enumerate(jobs_page1[:5], 1):
            print(f"\n[{i}] {job.title}")
            print(f"    公司: {job.company}")
            print(f"    薪资: {job.salary_raw or '面议'}")
            print(f"    城市: {job.city or '未知'}")
            print(f"    远程: {'是' if job.is_remote else '否'}")
            print(f"    URL: {job.url}")
        
        # 测试抓取第2页
        print("\n" + "=" * 80)
        print("测试2: 抓取第2页...")
        jobs_page2 = await scraper.fetch_job_list(page=2)
        print(f"✓ 第2页抓取到 {len(jobs_page2)} 个职位")
        
        # 检查是否有重复
        page1_ids = {job.source_id for job in jobs_page1}
        page2_ids = {job.source_id for job in jobs_page2}
        duplicates = page1_ids & page2_ids
        
        if duplicates:
            print(f"⚠️  发现 {len(duplicates)} 个重复职位")
        else:
            print(f"✓ 没有重复职位")
        
        # 统计
        print("\n" + "=" * 80)
        print("统计信息:")
        print("=" * 80)
        
        all_jobs = jobs_page1 + jobs_page2
        
        remote_count = sum(1 for job in all_jobs if job.is_remote)
        has_salary_count = sum(1 for job in all_jobs if job.salary_raw)
        has_city_count = sum(1 for job in all_jobs if job.city)
        
        print(f"总职位数: {len(all_jobs)}")
        print(f"远程职位: {remote_count} ({remote_count/len(all_jobs)*100:.1f}%)")
        print(f"有薪资信息: {has_salary_count} ({has_salary_count/len(all_jobs)*100:.1f}%)")
        print(f"有城市信息: {has_city_count} ({has_city_count/len(all_jobs)*100:.1f}%)")
        
        print("\n✓ 测试完成！")
        
    finally:
        await scraper.close()


if __name__ == "__main__":
    asyncio.run(test_eleduck_scraper())
