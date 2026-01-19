#!/usr/bin/env python3
"""
快速测试电鸭 Playwright 爬虫
"""
import asyncio
import sys
from pathlib import Path

# 添加项目路径
sys.path.insert(0, str(Path(__file__).parent))

from app.services.scraper.sources.eleduck_playwright import EleduckPlaywrightScraper


async def main():
    print("🦆 测试电鸭 Playwright 爬虫")
    print("=" * 60)
    
    scraper = EleduckPlaywrightScraper(headless=True)
    
    try:
        print("\n📥 正在抓取第1页...")
        jobs = await scraper.fetch_job_list(page=1)
        
        print(f"\n✅ 成功抓取 {len(jobs)} 个职位")
        
        if jobs:
            print("\n前3个职位:")
            for i, job in enumerate(jobs[:3], 1):
                print(f"\n{i}. {job.title}")
                print(f"   公司: {job.company}")
                print(f"   链接: {job.url}")
        else:
            print("\n⚠️  未找到职位，可能需要调整选择器")
    
    except Exception as e:
        print(f"\n❌ 错误: {e}")
        import traceback
        traceback.print_exc()
    
    finally:
        await scraper.close()
        print("\n✅ 测试完成")


if __name__ == "__main__":
    asyncio.run(main())
