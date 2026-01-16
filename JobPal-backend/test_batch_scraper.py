#!/usr/bin/env python3
"""
测试批量写入爬虫功能

验证：
1. 每爬取5条数据就写入数据库一次
2. 如果中断，已写入的数据不会丢失
3. 重新运行时会跳过已存在的数据
"""
import asyncio
import sys
import os

# Add parent directory to path
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from loguru import logger
from app.services.scraper.sources.v2ex import V2EXScraper


async def test_batch_scraping():
    """测试批量写入功能"""
    logger.info("=" * 60)
    logger.info("测试批量写入爬虫功能")
    logger.info("=" * 60)
    
    scraper = V2EXScraper()
    
    # 计数器
    job_count = [0]
    
    def on_job_fetched(job, count):
        """每获取一个职位的回调"""
        job_count[0] = count
        logger.info(f"✓ 已获取 {count} 个职位: {job.title[:40]}...")
        return False  # 继续爬取
    
    try:
        logger.info("\n开始爬取（每5条写入一次数据库）...\n")
        
        jobs = await scraper.fetch_all_jobs_with_details(
            max_pages=2,  # 只爬2页用于测试
            days_limit=30,
            save_to_db=True,  # 启用数据库保存
            on_job_fetched=on_job_fetched,
            batch_size=5  # 每5条写入一次
        )
        
        logger.info("\n" + "=" * 60)
        logger.info(f"爬取完成！共获取 {len(jobs)} 个职位")
        logger.info("=" * 60)
        
        # 显示前5个职位
        if jobs:
            logger.info("\n前5个职位：")
            for i, job in enumerate(jobs[:5], 1):
                logger.info(f"{i}. {job.title} - {job.company} ({job.city or '未知'})")
        
    except KeyboardInterrupt:
        logger.warning("\n\n用户中断爬取！")
        logger.info(f"已获取 {job_count[0]} 个职位（部分已保存到数据库）")
    except Exception as e:
        logger.error(f"爬取失败: {e}", exc_info=True)
    finally:
        await scraper.close()


async def test_resume_scraping():
    """测试恢复爬取（验证去重功能）"""
    logger.info("\n" + "=" * 60)
    logger.info("测试恢复爬取（验证去重）")
    logger.info("=" * 60)
    
    scraper = V2EXScraper()
    
    try:
        logger.info("\n再次爬取相同页面，应该跳过已存在的数据...\n")
        
        jobs = await scraper.fetch_all_jobs_with_details(
            max_pages=2,
            days_limit=30,
            save_to_db=True,
            batch_size=5
        )
        
        logger.info(f"\n第二次爬取完成！共获取 {len(jobs)} 个新职位")
        logger.info("（如果数量为0或很少，说明去重功能正常工作）")
        
    except Exception as e:
        logger.error(f"爬取失败: {e}", exc_info=True)
    finally:
        await scraper.close()


if __name__ == "__main__":
    print("""
╔════════════════════════════════════════════════════════════╗
║          JobPal 批量写入爬虫测试                           ║
╚════════════════════════════════════════════════════════════╝

测试内容：
1. 每爬取5条数据就写入数据库一次
2. 中断后重新运行，已保存的数据不会丢失
3. 自动跳过数据库中已存在的职位

提示：
- 可以按 Ctrl+C 中断爬取，测试断点续传功能
- 重新运行脚本，验证去重功能
""")
    
    # 运行测试
    asyncio.run(test_batch_scraping())
    
    # 询问是否测试恢复爬取
    print("\n" + "=" * 60)
    response = input("是否测试恢复爬取（验证去重）？[y/N]: ").strip().lower()
    if response == 'y':
        asyncio.run(test_resume_scraping())
    
    print("\n测试完成！")
