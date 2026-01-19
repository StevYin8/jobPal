#!/usr/bin/env python3
"""
电鸭初始化脚本 - 获取 3 个月历史数据

使用 Playwright 滚动加载获取历史数据
首次运行时使用，之后由定时任务维护增量更新
"""
import asyncio
import sys
from pathlib import Path
from datetime import datetime, timedelta

# 添加项目路径
sys.path.insert(0, str(Path(__file__).parent.parent))

from app.services.scraper.sources.eleduck_playwright import EleduckPlaywrightScraper
from app.database import SessionLocal
from app.models.job_listing import JobListing
from loguru import logger


async def init_eleduck_data(scrolls=100, dry_run=False):
    """
    初始化电鸭历史数据
    
    Args:
        scrolls: 滚动次数（100次约3个月数据）
        dry_run: 是否仅测试不保存
    """
    logger.info("=" * 60)
    logger.info("电鸭数据初始化")
    logger.info("=" * 60)
    logger.info(f"滚动次数: {scrolls}")
    logger.info(f"预计帖子数: ~{scrolls * 30}")
    logger.info(f"预计时间: ~{scrolls * 5} 秒 ({scrolls * 5 / 60:.1f} 分钟)")
    logger.info(f"模式: {'测试模式（不保存）' if dry_run else '正式模式（保存到数据库）'}")
    logger.info("=" * 60)
    
    # 确认
    if not dry_run:
        print("\n⚠️  即将开始抓取并保存到数据库")
        confirm = input("确认继续? [y/N]: ").strip().lower()
        if confirm != 'y':
            logger.info("已取消")
            return False
    
    logger.info("\n🚀 开始抓取...")
    start_time = datetime.now()
    
    scraper = EleduckPlaywrightScraper(headless=True)
    
    try:
        # 使用滚动次数作为 page 参数
        jobs = await scraper.fetch_job_list(page=scrolls)
        
        elapsed = (datetime.now() - start_time).total_seconds()
        
        logger.info(f"\n✅ 抓取完成！")
        logger.info(f"   找到: {len(jobs)} 个职位")
        logger.info(f"   耗时: {elapsed:.1f} 秒 ({elapsed/60:.1f} 分钟)")
        
        if not jobs:
            logger.warning("未找到任何职位")
            return False
        
        if dry_run:
            logger.info("\n📊 测试模式 - 数据预览（前5个）:")
            for i, job in enumerate(jobs[:5], 1):
                logger.info(f"\n{i}. {job.title}")
                logger.info(f"   公司: {job.company}")
                logger.info(f"   城市: {job.city or '未知'}")
                logger.info(f"   薪资: {job.salary_raw or '未提供'}")
                logger.info(f"   远程: {'是' if job.is_remote else '否'}")
                logger.info(f"   链接: {job.url}")
            
            if len(jobs) > 5:
                logger.info(f"\n... 还有 {len(jobs) - 5} 个职位")
            
            logger.info("\n💡 测试成功！使用 --save 参数保存到数据库")
            return True
        
        # 保存到数据库
        logger.info(f"\n💾 保存到数据库...")
        db = SessionLocal()
        new_count = 0
        duplicate_count = 0
        error_count = 0
        
        try:
            for job in jobs:
                try:
                    # 检查是否已存在
                    existing = db.query(JobListing).filter_by(
                        source='eleduck',
                        source_id=job.source_id
                    ).first()
                    
                    if not existing:
                        db_job = JobListing(
                            title=job.title,
                            company=job.company,
                            url=job.url,
                            source=job.source,
                            source_id=job.source_id,
                            city=job.city,
                            salary_min=job.salary_min,
                            salary_max=job.salary_max,
                            description=job.description,
                            is_remote=job.is_remote,
                            pub_date=job.pub_date or datetime.now(),
                        )
                        db.add(db_job)
                        new_count += 1
                    else:
                        duplicate_count += 1
                
                except Exception as e:
                    logger.error(f"保存职位失败: {e}")
                    error_count += 1
            
            db.commit()
            
            logger.info(f"\n✅ 保存完成！")
            logger.info(f"   新增: {new_count} 个")
            logger.info(f"   跳过: {duplicate_count} 个（已存在）")
            if error_count > 0:
                logger.warning(f"   错误: {error_count} 个")
        
        finally:
            db.close()
        
        # 显示统计
        logger.info(f"\n📊 数据统计:")
        logger.info(f"   总职位数: {len(jobs)}")
        
        # 按日期统计
        from collections import Counter
        dates = [job.pub_date.date() if job.pub_date else None for job in jobs]
        date_counts = Counter(dates)
        
        logger.info(f"\n   最近发布:")
        for date, count in sorted(date_counts.items(), reverse=True)[:5]:
            if date:
                logger.info(f"     {date}: {count} 个")
        
        # 按城市统计
        cities = [job.city for job in jobs if job.city]
        city_counts = Counter(cities)
        
        if city_counts:
            logger.info(f"\n   热门城市:")
            for city, count in city_counts.most_common(5):
                logger.info(f"     {city}: {count} 个")
        
        # 远程职位
        remote_count = sum(1 for job in jobs if job.is_remote)
        logger.info(f"\n   远程职位: {remote_count} 个 ({remote_count/len(jobs)*100:.1f}%)")
        
        # 下一步提示
        logger.info(f"\n" + "=" * 60)
        logger.info(f"🎉 初始化完成！")
        logger.info(f"=" * 60)
        logger.info(f"\n📅 下一步：定时任务已自动配置")
        logger.info(f"   系统将在每天凌晨 1 点自动抓取增量数据")
        logger.info(f"   无需手动操作")
        logger.info(f"\n💡 查看定时任务状态:")
        logger.info(f"   访问: http://localhost:8000/api/jobs/scheduler/status")
        
        return True
    
    finally:
        await scraper.close()


def main():
    import argparse
    
    parser = argparse.ArgumentParser(description='电鸭数据初始化 - 获取3个月历史数据')
    parser.add_argument('--scrolls', type=int, default=100,
                       help='滚动次数（默认100，约3个月数据）')
    parser.add_argument('--test', action='store_true',
                       help='测试模式（不保存到数据库）')
    parser.add_argument('--save', action='store_true',
                       help='保存到数据库（正式运行）')
    
    args = parser.parse_args()
    
    # 如果没有指定 --test 或 --save，默认为测试模式
    dry_run = not args.save
    
    if dry_run and not args.test:
        print("\n💡 提示: 当前为测试模式")
        print("   使用 --save 参数保存到数据库")
        print("   使用 --test 参数明确指定测试模式\n")
    
    try:
        asyncio.run(init_eleduck_data(
            scrolls=args.scrolls,
            dry_run=dry_run
        ))
    except KeyboardInterrupt:
        logger.info("\n\n⚠️  用户中断")
    except Exception as e:
        logger.error(f"\n❌ 错误: {e}", exc_info=True)
        sys.exit(1)


if __name__ == "__main__":
    main()
