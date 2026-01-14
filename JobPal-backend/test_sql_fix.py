#!/usr/bin/env python3
"""
测试 SQL 插入修复

验证：
1. 处理空字段（None）
2. 处理空列表（tags, skills）
3. 正确转换 JSON 字段
4. 动态构建 INSERT 语句
"""
import asyncio
import sys
import os

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from loguru import logger
from app.services.scraper.sources.v2ex import V2EXScraper


async def test_sql_insert():
    """测试 SQL 插入修复"""
    logger.info("=" * 60)
    logger.info("测试 SQL 插入修复")
    logger.info("=" * 60)
    
    scraper = V2EXScraper()
    
    try:
        logger.info("\n开始爬取少量数据测试 SQL 插入...\n")
        
        # 只爬取1页，快速测试
        jobs = await scraper.fetch_all_jobs_with_details(
            max_pages=1,
            days_limit=30,
            save_to_db=True,
            batch_size=3  # 小批次，快速看到结果
        )
        
        logger.info("\n" + "=" * 60)
        logger.info(f"测试完成！共获取 {len(jobs)} 个职位")
        logger.info("=" * 60)
        
        if jobs:
            logger.info("\n成功保存的职位示例：")
            for i, job in enumerate(jobs[:3], 1):
                logger.info(f"{i}. {job.title} - {job.company}")
                logger.info(f"   Tags: {job.tags}")
                logger.info(f"   Skills: {job.skills}")
                logger.info(f"   Remote: {job.is_remote}")
        
        logger.info("\n✅ 如果没有 SQL 错误，说明修复成功！")
        
    except Exception as e:
        logger.error(f"测试失败: {e}", exc_info=True)
    finally:
        await scraper.close()


if __name__ == "__main__":
    print("""
╔════════════════════════════════════════════════════════════╗
║          SQL 插入修复测试                                  ║
╚════════════════════════════════════════════════════════════╝

测试内容：
1. 处理空字段（None 值）
2. 处理空列表（tags, skills）
3. 正确转换 JSON 字段
4. 动态构建 INSERT 语句，只插入非空字段

预期结果：
- 不应该出现 SQL 语法错误
- 所有职位都能成功保存
- 日志中显示 "Saved: xxx"
""")
    
    asyncio.run(test_sql_insert())
    
    print("\n测试完成！")
