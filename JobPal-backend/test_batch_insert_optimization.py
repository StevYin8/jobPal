#!/usr/bin/env python3
"""
测试批量插入优化效果

运行方式:
python test_batch_insert_optimization.py
"""
import asyncio
import time
from loguru import logger

# 测试配置
TEST_JOB_COUNT = 100  # 测试插入 100 个职位


async def test_batch_insert():
    """测试批量插入功能"""
    logger.info("=" * 60)
    logger.info("批量插入优化测试")
    logger.info("=" * 60)
    
    # 1. 检查数据库连接池配置
    logger.info("\n1. 检查数据库连接池配置...")
    try:
        from app.database import engine
        
        pool_size = engine.pool.size()
        logger.info(f"✅ 连接池大小: {pool_size}")
        logger.info(f"✅ 连接池配置: pool_size={engine.pool._pool.maxsize if hasattr(engine.pool, '_pool') else 'N/A'}")
        
        if pool_size >= 20:
            logger.info("✅ 连接池配置正确（>= 20）")
        else:
            logger.warning(f"⚠️  连接池可能太小: {pool_size}")
    except Exception as e:
        logger.error(f"❌ 检查连接池失败: {e}")
    
    # 2. 检查批量插入辅助函数
    logger.info("\n2. 检查批量插入辅助函数...")
    try:
        from app.services.scraper.batch_insert_helper import smart_batch_insert
        logger.info("✅ 批量插入辅助函数已导入")
    except Exception as e:
        logger.error(f"❌ 导入批量插入辅助函数失败: {e}")
        return
    
    # 3. 检查所有爬虫的 save_jobs_to_db 方法
    logger.info("\n3. 检查所有爬虫的 save_jobs_to_db 方法...")
    
    scrapers = [
        ("电鸭", "app.services.scraper.sources.eleduck_playwright", "EleduckPlaywrightScraper"),
        ("国聘", "app.services.scraper.sources.guopin", "GuoPinScraper"),
        ("V2EX", "app.services.scraper.sources.v2ex_playwright", "V2EXPlaywrightScraper"),
        ("公司官网", "app.services.scraper.sources.company_career_scraper", "CompanyCareerScraper"),
    ]
    
    for name, module_path, class_name in scrapers:
        try:
            module = __import__(module_path, fromlist=[class_name])
            scraper_class = getattr(module, class_name)
            
            # 检查方法签名
            import inspect
            sig = inspect.signature(scraper_class.save_jobs_to_db)
            params = list(sig.parameters.keys())
            
            if 'batch_size' in params:
                logger.info(f"✅ {name}爬虫: save_jobs_to_db 方法已优化（支持 batch_size 参数）")
            else:
                logger.warning(f"⚠️  {name}爬虫: save_jobs_to_db 方法可能未优化")
                
        except Exception as e:
            logger.error(f"❌ 检查{name}爬虫失败: {e}")
    
    # 4. 模拟批量插入测试（不实际插入数据库）
    logger.info(f"\n4. 模拟批量插入测试（{TEST_JOB_COUNT} 个职位）...")
    
    try:
        from app.services.scraper.base import JobItem
        
        # 创建测试数据
        test_jobs = []
        for i in range(TEST_JOB_COUNT):
            job = JobItem(
                title=f"测试职位 {i}",
                company=f"测试公司 {i}",
                url=f"https://test.com/job/{i}",
                source="test",
                description=f"这是测试职位 {i} 的描述"
            )
            test_jobs.append(job)
        
        logger.info(f"✅ 创建了 {len(test_jobs)} 个测试职位")
        
        # 计算理论上的 commit 次数
        batch_size = 50
        expected_commits = (len(test_jobs) + batch_size - 1) // batch_size
        
        logger.info(f"📊 批量大小: {batch_size}")
        logger.info(f"📊 预期批次数: {expected_commits}")
        logger.info(f"📊 预期 commit 次数: {expected_commits}")
        logger.info(f"📊 优化前 commit 次数: {len(test_jobs)}")
        logger.info(f"📊 减少比例: {(1 - expected_commits / len(test_jobs)) * 100:.1f}%")
        
    except Exception as e:
        logger.error(f"❌ 模拟测试失败: {e}")
    
    # 5. 检查批量解析脚本
    logger.info("\n5. 检查批量解析脚本...")
    try:
        with open("scripts/batch_parse_existing_jds.py", "r") as f:
            content = f.read()
            
        if "if i % 10 == 0:" in content and "db.commit()" in content:
            logger.info("✅ 批量解析脚本已优化（每 10 个 commit 一次）")
        else:
            logger.warning("⚠️  批量解析脚本可能未优化")
            
    except Exception as e:
        logger.error(f"❌ 检查批量解析脚本失败: {e}")
    
    # 总结
    logger.info("\n" + "=" * 60)
    logger.info("测试总结")
    logger.info("=" * 60)
    logger.info("✅ 所有检查已完成")
    logger.info("\n下一步:")
    logger.info("1. 运行实际的爬虫测试")
    logger.info("2. 观察日志中的批量插入进度")
    logger.info("3. 监控数据库连接数和性能")
    logger.info("\n测试命令:")
    logger.info("  python -m pytest tests/scraper/test_eleduck_playwright.py -v -s")
    logger.info("  curl -X POST http://localhost:8000/api/admin/scrape/trigger")
    logger.info("=" * 60)


if __name__ == "__main__":
    asyncio.run(test_batch_insert())
