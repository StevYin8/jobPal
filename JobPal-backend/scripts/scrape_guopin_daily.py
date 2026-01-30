#!/usr/bin/env python3
"""
国聘爬虫 - 日常运行脚本（增量更新）

每天凌晨 1 点运行，抓取最新职位数据
- 爬取 50 页
- 连续 5 页没有新数据时自动停止
- 每 10 个职位一批存入数据库
- 使用 SSH 隧道连接数据库
- 记录爬虫日志到 job_scrape_logs 表
"""
import asyncio
import sys
from pathlib import Path
from datetime import datetime, timedelta

# 添加项目路径
sys.path.insert(0, str(Path(__file__).parent.parent))

from app.services.scraper.sources.guopin import GuoPinScraper
from app.database import SessionLocal
from app.models.job import JobScrapeLog
from loguru import logger


async def daily_scrape_guopin(
    keyword: str = None,
    max_pages: int = 50,
    batch_size: int = 10,
    max_consecutive_empty: int = 5
):
    """
    国聘日常爬虫 - 增量更新
    
    Args:
        keyword: 搜索关键词（None 表示全部职位）
        max_pages: 最大抓取页数
        batch_size: 每批保存的职位数量
        max_consecutive_empty: 连续多少页无新数据时停止
    
    Returns:
        bool: 是否成功
    """
    timestamp = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    logger.info("=" * 60)
    logger.info(f"[{timestamp}] 🏢 国聘爬虫 - 日常运行（增量更新）")
    logger.info("=" * 60)
    logger.info(f"关键词: {keyword or '全部'}")
    logger.info(f"最大页数: {max_pages}")
    logger.info(f"批量大小: {batch_size}")
    logger.info(f"停止条件: 连续 {max_consecutive_empty} 页无新数据")
    logger.info("=" * 60)
    
    # 创建爬虫日志记录
    db = SessionLocal()
    scrape_log = JobScrapeLog(
        source='guopin',
        keyword=keyword,
        status='running',
        started_at=datetime.now()
    )
    db.add(scrape_log)
    db.commit()
    log_id = scrape_log.id
    db.close()
    
    scraper = GuoPinScraper()
    
    stats = {
        "total_found": 0,
        "already_exists": 0,
        "to_fetch": 0,
        "fetched": 0,
        "saved": 0,
        "failed": 0,
        "pages_processed": 0,
    }
    
    consecutive_empty_pages = 0
    start_time = datetime.now()
    
    try:
        for page in range(1, max_pages + 1):
            logger.info(f"\n{'='*60}")
            logger.info(f"第 {page}/{max_pages} 页")
            logger.info(f"{'='*60}")
            
            # 1. 获取职位列表
            jobs = await scraper.fetch_job_list(keyword=keyword, page=page, page_size=20)
            
            if not jobs:
                logger.info("没有更多职位，停止抓取")
                break
            
            stats["total_found"] += len(jobs)
            stats["pages_processed"] = page
            logger.info(f"找到 {len(jobs)} 个职位")
            
            # 2. 检查数据库，过滤已存在的职位
            job_urls = [job.url for job in jobs]
            existing_urls = await scraper.check_existing_jobs(job_urls)
            
            # 过滤出需要抓取详情的职位
            new_jobs = [job for job in jobs if job.url not in existing_urls]
            stats["already_exists"] += len(existing_urls)
            
            logger.info(f"过滤后: {len(new_jobs)} 个新职位")
            
            if not new_jobs:
                consecutive_empty_pages += 1
                logger.info(f"⚠️  本页没有新职位 (连续 {consecutive_empty_pages}/{max_consecutive_empty} 页)")
                
                if consecutive_empty_pages >= max_consecutive_empty:
                    logger.info(f"\n🛑 连续 {max_consecutive_empty} 页无新数据，自动停止抓取")
                    break
                
                await asyncio.sleep(2)
                continue
            else:
                consecutive_empty_pages = 0  # 重置计数
            
            # 3. 抓取详情并按批次保存
            logger.info(f"\n开始抓取详情...")
            
            valid_jobs = []  # 当前批次的职位
            
            for i in range(0, len(new_jobs), batch_size):
                batch = new_jobs[i:i + batch_size]
                batch_num = i // batch_size + 1
                total_batches = (len(new_jobs) + batch_size - 1) // batch_size
                
                logger.info(f"\n批次 {batch_num}/{total_batches}: 处理 {len(batch)} 个职位")
                
                for j, job in enumerate(batch, 1):
                    try:
                        logger.info(f"  [{j}/{len(batch)}] {job.title[:40]}...")
                        detail = await scraper.fetch_job_detail(job.url)
                        
                        if detail:
                            stats["fetched"] += 1
                            valid_jobs.append(detail)
                            logger.info(f"    ✓ 成功")
                        else:
                            stats["failed"] += 1
                            logger.info(f"    ✗ 获取详情失败")
                        
                        await asyncio.sleep(1)
                        
                    except Exception as e:
                        stats["failed"] += 1
                        logger.error(f"    ✗ 错误: {e}")
                
                # 保存当前批次
                if valid_jobs:
                    logger.info(f"\n  💾 保存 {len(valid_jobs)} 个职位到数据库...")
                    saved_count = await scraper.save_jobs_to_db(valid_jobs)
                    stats["saved"] += saved_count
                    logger.info(f"  ✅ 成功保存 {saved_count} 个职位")
                    valid_jobs = []  # 清空已保存的
            
            stats["to_fetch"] += len(new_jobs)
            
            # 页面间延迟
            if page < max_pages:
                await asyncio.sleep(2)
        
        # 计算耗时
        end_time = datetime.now()
        duration = int((end_time - start_time).total_seconds())
        
        # 打印最终统计
        logger.info(f"\n{'='*60}")
        logger.info(f"抓取完成 - 详细统计")
        logger.info(f"{'='*60}")
        logger.info(f"\n📊 职位统计:")
        logger.info(f"  处理页数: {stats['pages_processed']}")
        logger.info(f"  找到职位: {stats['total_found']}")
        logger.info(f"  已存在: {stats['already_exists']}")
        logger.info(f"  需要抓取: {stats['to_fetch']}")
        
        logger.info(f"\n🔍 抓取统计:")
        logger.info(f"  成功抓取: {stats['fetched']}")
        logger.info(f"  失败: {stats['failed']}")
        if stats['to_fetch'] > 0:
            logger.info(f"  成功率: {stats['fetched']*100//stats['to_fetch']}%")
        
        logger.info(f"\n💾 保存统计:")
        logger.info(f"  成功保存: {stats['saved']}")
        if stats['fetched'] > 0:
            logger.info(f"  保存率: {stats['saved']*100//stats['fetched']}%")
        
        logger.info(f"\n⏱️  耗时: {duration} 秒 ({duration/60:.1f} 分钟)")
        logger.info("=" * 60)
        
        # 更新爬虫日志
        db = SessionLocal()
        try:
            log = db.query(JobScrapeLog).filter_by(id=log_id).first()
            if log:
                log.status = 'completed'
                log.total_found = stats['total_found']
                log.new_added = stats['saved']
                log.failed = stats['failed']
                log.finished_at = end_time
                log.duration_seconds = duration
                db.commit()
        finally:
            db.close()
        
        return True
    
    except Exception as e:
        logger.error(f"❌ 错误: {e}", exc_info=True)
        
        # 更新爬虫日志为失败状态
        db = SessionLocal()
        try:
            log = db.query(JobScrapeLog).filter_by(id=log_id).first()
            if log:
                log.status = 'failed'
                log.error_message = str(e)
                log.total_found = stats['total_found']
                log.new_added = stats['saved']
                log.failed = stats['failed']
                log.finished_at = datetime.now()
                log.duration_seconds = int((datetime.now() - start_time).total_seconds())
                db.commit()
        finally:
            db.close()
        
        return False
    
    finally:
        await scraper.close()


def main():
    """主函数"""
    import argparse
    
    parser = argparse.ArgumentParser(description='国聘爬虫 - 日常运行脚本')
    parser.add_argument('--keyword', type=str, default=None,
                       help='搜索关键词（默认: 全部职位）')
    parser.add_argument('--max-pages', type=int, default=50,
                       help='最大抓取页数（默认: 50）')
    parser.add_argument('--batch-size', type=int, default=10,
                       help='每批保存的职位数量（默认: 10）')
    parser.add_argument('--max-empty', type=int, default=5,
                       help='连续多少页无新数据时停止（默认: 5）')
    
    args = parser.parse_args()
    
    try:
        success = asyncio.run(daily_scrape_guopin(
            keyword=args.keyword,
            max_pages=args.max_pages,
            batch_size=args.batch_size,
            max_consecutive_empty=args.max_empty
        ))
        sys.exit(0 if success else 1)
    except KeyboardInterrupt:
        logger.info("\n\n⚠️  用户中断")
        sys.exit(1)
    except Exception as e:
        logger.error(f"\n❌ 错误: {e}", exc_info=True)
        sys.exit(1)


if __name__ == "__main__":
    main()
