"""
国聘网每日爬取脚本

定时任务：每天爬取国聘网的最新职位并保存到数据库

运行方式:
    python scripts/scrape_guopin_daily.py
"""
import asyncio
import sys
from pathlib import Path
from datetime import datetime

# 添加项目根目录到路径
project_root = Path(__file__).parent.parent
sys.path.insert(0, str(project_root))

from loguru import logger
from sqlalchemy import select
from app.services.scraper.factory import ScraperFactory
from app.models.job import Job
from app.database import get_db


async def scrape_and_save_jobs(
    keyword: str = None,
    city: str = None,
    max_pages: int = 5
):
    """
    爬取国聘网职位并保存到数据库
    
    Args:
        keyword: 搜索关键词
        city: 城市筛选
        max_pages: 最大爬取页数
    """
    scraper = ScraperFactory.create("guopin")
    db = next(get_db())
    
    total_jobs = 0
    new_jobs = 0
    duplicate_jobs = 0
    
    try:
        logger.info(f"开始爬取国聘网职位 (关键词: {keyword}, 城市: {city}, 页数: {max_pages})")
        
        for page in range(1, max_pages + 1):
            logger.info(f"爬取第 {page} 页...")
            
            try:
                jobs = await scraper.fetch_job_list(
                    keyword=keyword,
                    city=city,
                    page=page
                )
                
                logger.info(f"第 {page} 页获取到 {len(jobs)} 个职位")
                total_jobs += len(jobs)
                
                # 保存到数据库
                for job in jobs:
                    try:
                        # 检查是否已存在（根据URL去重）
                        existing = db.execute(
                            select(Job).where(Job.url == job.url)
                        ).scalar_one_or_none()
                        
                        if existing:
                            duplicate_jobs += 1
                            logger.debug(f"职位已存在: {job.title}")
                            continue
                        
                        # 创建新职位记录
                        job_data = job.to_dict()
                        db_job = Job(**job_data)
                        db.add(db_job)
                        db.commit()
                        
                        new_jobs += 1
                        logger.debug(f"保存新职位: {job.title} @ {job.company}")
                    
                    except Exception as e:
                        logger.error(f"保存职位失败: {job.title}, 错误: {e}")
                        db.rollback()
                        continue
                
                # 速率限制
                await asyncio.sleep(2)
            
            except Exception as e:
                logger.error(f"爬取第 {page} 页失败: {e}")
                continue
        
        # 输出统计信息
        logger.info("=" * 80)
        logger.info("爬取完成")
        logger.info(f"总计爬取: {total_jobs} 个职位")
        logger.info(f"新增职位: {new_jobs} 个")
        logger.info(f"重复职位: {duplicate_jobs} 个")
        logger.info("=" * 80)
    
    finally:
        await scraper.close()
        db.close()


async def scrape_multiple_keywords():
    """爬取多个关键词的职位"""
    keywords = [
        "Python",
        "Java",
        "前端",
        "后端",
        "算法",
        "数据分析",
        "产品经理",
    ]
    
    for keyword in keywords:
        logger.info(f"\n开始爬取关键词: {keyword}")
        await scrape_and_save_jobs(keyword=keyword, max_pages=3)
        await asyncio.sleep(5)  # 关键词之间间隔5秒


async def scrape_major_cities():
    """爬取主要城市的职位"""
    cities = [
        "北京",
        "上海",
        "深圳",
        "广州",
        "杭州",
        "成都",
    ]
    
    for city in cities:
        logger.info(f"\n开始爬取城市: {city}")
        await scrape_and_save_jobs(city=city, max_pages=3)
        await asyncio.sleep(5)  # 城市之间间隔5秒


async def main():
    """主函数"""
    start_time = datetime.now()
    logger.info("=" * 80)
    logger.info(f"国聘网每日爬取任务开始 - {start_time.strftime('%Y-%m-%d %H:%M:%S')}")
    logger.info("=" * 80)
    
    try:
        # 选择爬取策略
        print("\n选择爬取策略:")
        print("1. 爬取所有职位（前5页）")
        print("2. 按关键词爬取")
        print("3. 按城市爬取")
        print("4. 自定义搜索")
        
        choice = input("\n请选择 (1-4): ").strip()
        
        if choice == "1":
            # 爬取所有职位
            await scrape_and_save_jobs(max_pages=5)
        
        elif choice == "2":
            # 按关键词爬取
            await scrape_multiple_keywords()
        
        elif choice == "3":
            # 按城市爬取
            await scrape_major_cities()
        
        elif choice == "4":
            # 自定义搜索
            keyword = input("输入关键词 (留空跳过): ").strip() or None
            city = input("输入城市 (留空跳过): ").strip() or None
            max_pages = int(input("输入最大页数 (默认5): ").strip() or "5")
            
            await scrape_and_save_jobs(
                keyword=keyword,
                city=city,
                max_pages=max_pages
            )
        
        else:
            logger.error("无效的选择")
            return
    
    except KeyboardInterrupt:
        logger.warning("\n任务被用户中断")
    
    except Exception as e:
        logger.error(f"任务执行失败: {e}", exc_info=True)
    
    finally:
        end_time = datetime.now()
        duration = (end_time - start_time).total_seconds()
        logger.info("=" * 80)
        logger.info(f"任务结束 - 耗时: {duration:.2f} 秒")
        logger.info("=" * 80)


if __name__ == "__main__":
    # 配置日志
    logger.remove()
    logger.add(
        sys.stdout,
        format="<green>{time:HH:mm:ss}</green> | <level>{level: <8}</level> | <level>{message}</level>",
        level="INFO"
    )
    
    # 添加文件日志
    log_file = project_root / "logs" / f"guopin_scrape_{datetime.now().strftime('%Y%m%d')}.log"
    log_file.parent.mkdir(exist_ok=True)
    logger.add(
        log_file,
        format="{time:YYYY-MM-DD HH:mm:ss} | {level: <8} | {message}",
        level="DEBUG",
        rotation="1 day",
        retention="7 days"
    )
    
    # 运行任务
    asyncio.run(main())
