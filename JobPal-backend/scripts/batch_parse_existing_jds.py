"""
批量解析现有数据库中的 JD

用于将已经爬取但未解析的 JD 进行批量解析

运行方式：
python scripts/batch_parse_existing_jds.py --limit 100 --dry-run
python scripts/batch_parse_existing_jds.py --limit 100
python scripts/batch_parse_existing_jds.py --all
"""
import argparse
import sys
from pathlib import Path

# Add parent directory to path
sys.path.insert(0, str(Path(__file__).parent.parent))

from sqlalchemy.orm import Session
from loguru import logger
from app.database import SessionLocal
from app.models.job import Job
from app.services.jd_parser import get_jd_parser


def parse_existing_jds(
    limit: int = None,
    dry_run: bool = False,
    skip_parsed: bool = True
):
    """
    批量解析现有的 JD
    
    Args:
        limit: 限制处理的数量，None 表示处理所有
        dry_run: 是否为演练模式（不写入数据库）
        skip_parsed: 是否跳过已解析的记录
    """
    db: Session = SessionLocal()
    parser = get_jd_parser()
    
    try:
        # 构建查询
        query = db.query(Job).filter(Job.description.isnot(None))
        
        if skip_parsed:
            # 跳过已经解析过的（三个字段都不为空）
            query = query.filter(
                (Job.company_intro.is_(None)) |
                (Job.job_requirements.is_(None)) |
                (Job.job_responsibilities.is_(None))
            )
        
        # 获取总数
        total = query.count()
        logger.info(f"找到 {total} 条需要解析的记录")
        
        if limit:
            query = query.limit(limit)
            logger.info(f"限制处理数量为 {limit}")
        
        # 获取记录
        jobs = query.all()
        
        if not jobs:
            logger.info("没有需要处理的记录")
            return
        
        logger.info(f"开始处理 {len(jobs)} 条记录...")
        
        success_count = 0
        failed_count = 0
        skipped_count = 0
        
        for i, job in enumerate(jobs, 1):
            try:
                # 检查是否有 description
                if not job.description or not job.description.strip():
                    logger.debug(f"[{i}/{len(jobs)}] 跳过空 JD | id={job.id} | title={job.title}")
                    skipped_count += 1
                    continue
                
                logger.info(f"[{i}/{len(jobs)}] 解析 JD | id={job.id} | title={job.title}")
                
                # 解析 JD
                result = parser.parse_jd(
                    jd_text=job.description,
                    title=job.title
                )
                
                if result["parse_success"]:
                    if not dry_run:
                        # 更新数据库
                        job.company_intro = result["company_intro"]
                        job.job_requirements = result["job_requirements"]
                        job.job_responsibilities = result["job_responsibilities"]
                        db.commit()
                        logger.info(f"[{i}/{len(jobs)}] ✅ 解析成功并保存 | id={job.id}")
                    else:
                        logger.info(f"[{i}/{len(jobs)}] ✅ 解析成功（演练模式，未保存）| id={job.id}")
                    
                    success_count += 1
                else:
                    logger.warning(f"[{i}/{len(jobs)}] ❌ 解析失败 | id={job.id}")
                    failed_count += 1
                
                # 每 10 条记录输出一次进度
                if i % 10 == 0:
                    logger.info(
                        f"进度: {i}/{len(jobs)} | "
                        f"成功: {success_count} | "
                        f"失败: {failed_count} | "
                        f"跳过: {skipped_count}"
                    )
                
            except Exception as e:
                logger.error(f"[{i}/{len(jobs)}] 处理异常 | id={job.id} | error={str(e)}")
                failed_count += 1
                if not dry_run:
                    db.rollback()
        
        # 最终统计
        logger.info("=" * 60)
        logger.info("批量解析完成")
        logger.info(f"总计: {len(jobs)}")
        logger.info(f"成功: {success_count}")
        logger.info(f"失败: {failed_count}")
        logger.info(f"跳过: {skipped_count}")
        logger.info("=" * 60)
        
    finally:
        db.close()


def main():
    parser = argparse.ArgumentParser(description="批量解析现有数据库中的 JD")
    parser.add_argument(
        "--limit",
        type=int,
        default=None,
        help="限制处理的数量（默认：处理所有）"
    )
    parser.add_argument(
        "--all",
        action="store_true",
        help="处理所有记录（等同于不设置 --limit）"
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="演练模式，不写入数据库"
    )
    parser.add_argument(
        "--include-parsed",
        action="store_true",
        help="包含已解析的记录（重新解析）"
    )
    
    args = parser.parse_args()
    
    # 参数验证
    if args.all and args.limit:
        logger.error("不能同时使用 --all 和 --limit")
        sys.exit(1)
    
    limit = None if args.all else args.limit
    
    # 确认信息
    logger.info("=" * 60)
    logger.info("批量解析 JD 脚本")
    logger.info("=" * 60)
    logger.info(f"处理数量: {'全部' if limit is None else limit}")
    logger.info(f"演练模式: {'是' if args.dry_run else '否'}")
    logger.info(f"跳过已解析: {'否' if args.include_parsed else '是'}")
    logger.info("=" * 60)
    
    if args.dry_run:
        logger.warning("⚠️  演练模式：不会写入数据库")
    else:
        logger.warning("⚠️  生产模式：将写入数据库")
    
    # 执行
    parse_existing_jds(
        limit=limit,
        dry_run=args.dry_run,
        skip_parsed=not args.include_parsed
    )


if __name__ == "__main__":
    main()
