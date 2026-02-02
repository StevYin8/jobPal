#!/usr/bin/env python3
"""
对比电鸭爬虫的两个版本
"""
import asyncio
import time
from app.services.scraper.sources.eleduck import EleduckScraper
from app.services.scraper.sources.eleduck_playwright import EleduckPlaywrightScraper


async def test_basic_version():
    """测试基础版本"""
    print("\n" + "=" * 60)
    print("测试基础版本（API 方式）")
    print("=" * 60)
    
    scraper = EleduckScraper()
    
    start = time.time()
    jobs = await scraper.fetch_job_list(page=1)
    elapsed = time.time() - start
    
    print(f"\n结果:")
    print(f"  - 找到职位: {len(jobs)} 个")
    print(f"  - 耗时: {elapsed:.2f} 秒")
    print(f"  - 状态: {'✅ 正常（返回空列表）' if len(jobs) == 0 else '❌ 异常'}")
    
    await scraper.close()
    return len(jobs), elapsed


async def test_playwright_version():
    """测试 Playwright 版本"""
    print("\n" + "=" * 60)
    print("测试 Playwright 版本（浏览器方式）")
    print("=" * 60)
    
    scraper = EleduckPlaywrightScraper(headless=True)
    
    try:
        start = time.time()
        jobs = await scraper.fetch_job_list(page=1)
        elapsed = time.time() - start
        
        print(f"\n结果:")
        print(f"  - 找到职位: {len(jobs)} 个")
        print(f"  - 耗时: {elapsed:.2f} 秒")
        print(f"  - 状态: {'✅ 成功' if len(jobs) > 0 else '⚠️  未找到数据'}")
        
        if jobs:
            print(f"\n示例职位:")
            for i, job in enumerate(jobs[:2], 1):
                print(f"  {i}. {job.title} - {job.company}")
        
        return len(jobs), elapsed
    
    finally:
        await scraper.close()


async def main():
    print("\n🦆 电鸭爬虫版本对比测试")
    print("=" * 60)
    
    # 测试基础版本
    basic_count, basic_time = await test_basic_version()
    
    # 询问是否测试 Playwright 版本
    print("\n" + "=" * 60)
    print("⚠️  Playwright 版本需要启动浏览器，速度较慢")
    response = input("是否测试 Playwright 版本？(y/n): ").strip().lower()
    
    if response == 'y':
        playwright_count, playwright_time = await test_playwright_version()
        
        # 对比总结
        print("\n" + "=" * 60)
        print("📊 对比总结")
        print("=" * 60)
        print(f"\n基础版本:")
        print(f"  - 职位数: {basic_count}")
        print(f"  - 速度: {basic_time:.2f}秒")
        print(f"  - 资源: 极低")
        
        print(f"\nPlaywright 版本:")
        print(f"  - 职位数: {playwright_count}")
        print(f"  - 速度: {playwright_time:.2f}秒")
        print(f"  - 资源: 高（浏览器）")
        
        if playwright_time > 0:
            print(f"\n速度差异: Playwright 版本慢 {playwright_time/max(basic_time, 0.01):.1f}x")
    else:
        print("\n✅ 跳过 Playwright 测试")
    
    print("\n" + "=" * 60)
    print("💡 建议:")
    print("=" * 60)
    print("  - 短期：使用基础版本（不会崩溃）")
    print("  - 需要数据：使用 Playwright 版本")
    print("  - 长期：等待官方 API 或寻求合作")
    print()


if __name__ == "__main__":
    asyncio.run(main())
