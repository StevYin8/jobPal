#!/usr/bin/env python3
"""
快速诊断和测试脚本
1. 测试网络连接（SSL）
2. 测试数据库连接
3. 测试小规模爬取（1页）
"""
import asyncio
import sys

async def test_network():
    """测试网络连接"""
    print("=" * 60)
    print("【1】测试网络连接")
    print("=" * 60)
    
    try:
        import httpx
        import ssl
        
        print(f"SSL版本: {ssl.OPENSSL_VERSION}")
        
        # Test with verify=False
        url = "https://www.v2ex.com/go/jobs"
        print(f"\n测试连接: {url}")
        print("使用 verify=False (禁用SSL验证)...")
        
        async with httpx.AsyncClient(timeout=10.0, verify=False) as client:
            response = await client.get(url)
            print(f"✅ 成功! 状态码: {response.status_code}, 大小: {len(response.text)} 字节")
            return True
    except Exception as e:
        print(f"❌ 失败: {type(e).__name__}: {e}")
        return False

def test_database():
    """测试数据库连接"""
    print("\n" + "=" * 60)
    print("【2】测试数据库连接")
    print("=" * 60)
    
    try:
        from app.database import SessionLocal
        from app.models.job import Job
        
        db = SessionLocal()
        count = db.query(Job).filter(Job.source == 'v2ex').count()
        db.close()
        
        print(f"✅ 数据库连接成功!")
        print(f"   当前 V2EX 职位数: {count}")
        return True
    except Exception as e:
        print(f"❌ 数据库连接失败: {type(e).__name__}: {e}")
        print("\n请确保 MySQL 已启动:")
        print("  brew services start mysql")
        print("  或")
        print("  mysql.server start")
        return False

async def test_scrape():
    """测试小规模爬取"""
    print("\n" + "=" * 60)
    print("【3】测试爬取（1页，不保存）")
    print("=" * 60)
    
    try:
        from app.services.scraper.sources.v2ex import V2EXScraper
        
        scraper = V2EXScraper()
        jobs = await scraper.fetch_job_list(page=1)
        
        print(f"✅ 爬取成功!")
        print(f"   获取职位数: {len(jobs)}")
        
        if jobs:
            job = jobs[0]
            print(f"\n示例职位:")
            print(f"  标题: {job.title}")
            print(f"  公司: {job.company}")
            print(f"  城市: {job.city}")
            print(f"  薪资: {job.salary_raw or '未知'}")
        
        return True
    except Exception as e:
        print(f"❌ 爬取失败: {type(e).__name__}: {e}")
        import traceback
        traceback.print_exc()
        return False

async def test_save():
    """测试保存到数据库"""
    print("\n" + "=" * 60)
    print("【4】测试保存到数据库（1条）")
    print("=" * 60)
    
    try:
        from app.services.scraper.sources.v2ex import V2EXScraper
        
        scraper = V2EXScraper()
        
        # Fetch 1 page
        print("正在爬取第1页...")
        jobs = await scraper.fetch_job_list(page=1)
        
        if not jobs:
            print("⚠️  没有获取到职位")
            return False
        
        # Try to save first job
        print(f"\n尝试保存第1个职位: {jobs[0].title}")
        saved = await scraper._save_jobs_to_db([jobs[0]])
        
        if saved > 0:
            print(f"✅ 保存成功! 已保存 {saved} 个职位")
            return True
        else:
            print("⚠️  职位已存在或保存失败")
            return False
            
    except Exception as e:
        print(f"❌ 保存失败: {type(e).__name__}: {e}")
        import traceback
        traceback.print_exc()
        return False

async def main():
    print("\n" + "=" * 60)
    print("V2EX 爬虫诊断工具")
    print("=" * 60)
    
    # Test 1: Network
    network_ok = await test_network()
    if not network_ok:
        print("\n❌ 网络测试失败，请检查网络连接")
        return
    
    # Test 2: Database
    db_ok = test_database()
    if not db_ok:
        print("\n❌ 数据库测试失败，请先启动 MySQL")
        return
    
    # Test 3: Scrape
    scrape_ok = await test_scrape()
    if not scrape_ok:
        print("\n❌ 爬取测试失败")
        return
    
    # Test 4: Save
    save_ok = await test_save()
    
    print("\n" + "=" * 60)
    if network_ok and db_ok and scrape_ok and save_ok:
        print("✅ 所有测试通过!")
        print("\n现在可以运行完整爬取:")
        print("  python tests/test_scraper.py")
        print("  选择选项 8 或 12")
    else:
        print("⚠️  部分测试失败，请检查上述错误信息")
    print("=" * 60)

if __name__ == "__main__":
    asyncio.run(main())
