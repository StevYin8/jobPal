#!/usr/bin/env python3
"""
批量写入爬虫使用示例

展示如何使用新的批量写入功能
"""
import asyncio
import sys
import os

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from loguru import logger
from app.services.scraper.sources.v2ex import V2EXScraper


async def example_1_basic_batch_scraping():
    """示例1：基本的批量爬取（默认每5条写入）"""
    logger.info("示例1：基本批量爬取")
    
    scraper = V2EXScraper()
    
    try:
        jobs = await scraper.fetch_all_jobs_with_details(
            max_pages=3,
            days_limit=30,
            save_to_db=True,  # 启用数据库保存
            batch_size=5      # 每5条写入一次（默认值）
        )
        
        logger.info(f"完成！共获取 {len(jobs)} 个职位")
        
    finally:
        await scraper.close()


async def example_2_custom_batch_size():
    """示例2：自定义批次大小"""
    logger.info("示例2：自定义批次大小")
    
    scraper = V2EXScraper()
    
    try:
        # 每10条写入一次（适合网络稳定的环境）
        jobs = await scraper.fetch_all_jobs_with_details(
            max_pages=5,
            days_limit=30,
            save_to_db=True,
            batch_size=10  # 自定义批次大小
        )
        
        logger.info(f"完成！共获取 {len(jobs)} 个职位")
        
    finally:
        await scraper.close()


async def example_3_with_callback():
    """示例3：带回调函数的批量爬取"""
    logger.info("示例3：带回调函数")
    
    scraper = V2EXScraper()
    
    # 自定义回调函数
    def on_job_fetched(job, count):
        logger.info(f"✓ [{count}] {job.title} - {job.company}")
        
        # 可以在这里添加自定义逻辑
        # 例如：达到一定数量后停止
        if count >= 20:
            logger.info("达到20个职位，停止爬取")
            return True  # 返回 True 停止爬取
        
        return False  # 继续爬取
    
    try:
        jobs = await scraper.fetch_all_jobs_with_details(
            max_pages=10,
            days_limit=30,
            save_to_db=True,
            on_job_fetched=on_job_fetched,
            batch_size=5
        )
        
        logger.info(f"完成！共获取 {len(jobs)} 个职位")
        
    finally:
        await scraper.close()


async def example_4_safe_mode():
    """示例4：安全模式（每条立即写入）"""
    logger.info("示例4：安全模式")
    
    scraper = V2EXScraper()
    
    try:
        # 每条立即写入（最安全，但性能较低）
        jobs = await scraper.fetch_all_jobs_with_details(
            max_pages=2,
            days_limit=30,
            save_to_db=True,
            batch_size=1  # 每条立即写入
        )
        
        logger.info(f"完成！共获取 {len(jobs)} 个职位")
        
    finally:
        await scraper.close()


async def example_5_resume_scraping():
    """示例5：断点续传（重新运行会跳过已存在的数据）"""
    logger.info("示例5：断点续传")
    
    scraper = V2EXScraper()
    
    try:
        logger.info("第一次运行...")
        jobs1 = await scraper.fetch_all_jobs_with_details(
            max_pages=2,
            days_limit=30,
            save_to_db=True,
            batch_size=5
        )
        logger.info(f"第一次完成！获取 {len(jobs1)} 个职位")
        
        await scraper.close()
        
        # 重新创建爬虫实例
        scraper = V2EXScraper()
        
        logger.info("\n第二次运行（应该跳过已存在的数据）...")
        jobs2 = await scraper.fetch_all_jobs_with_details(
            max_pages=2,
            days_limit=30,
            save_to_db=True,
            batch_size=5
        )
        logger.info(f"第二次完成！获取 {len(jobs2)} 个新职位")
        
        if len(jobs2) == 0:
            logger.info("✓ 去重功能正常工作！")
        
    finally:
        await scraper.close()


if __name__ == "__main__":
    print("""
╔════════════════════════════════════════════════════════════╗
║          批量写入爬虫使用示例                              ║
╚════════════════════════════════════════════════════════════╝

选择要运行的示例：
1. 基本批量爬取（默认每5条写入）
2. 自定义批次大小（每10条写入）
3. 带回调函数（实时监控进度）
4. 安全模式（每条立即写入）
5. 断点续传（验证去重功能）
0. 退出
""")
    
    choice = input("请选择 [1-5]: ").strip()
    
    examples = {
        "1": example_1_basic_batch_scraping,
        "2": example_2_custom_batch_size,
        "3": example_3_with_callback,
        "4": example_4_safe_mode,
        "5": example_5_resume_scraping,
    }
    
    if choice in examples:
        asyncio.run(examples[choice]())
    else:
        print("无效选择")
