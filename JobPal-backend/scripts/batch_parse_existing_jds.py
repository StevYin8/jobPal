"""
批量解析现有数据库中的 JD

用于将已经爬取但未解析的 JD 进行批量解析

功能：
1. 解析岗位职责、任职要求、公司简介
2. 提取学历要求
3. 提取联系方式（邮箱、电话、微信）
4. 检测并拆分多岗位帖子

运行方式：
python scripts/batch_parse_existing_jds.py --limit 100 --dry-run
python scripts/batch_parse_existing_jds.py --limit 100
python scripts/batch_parse_existing_jds.py --all
python scripts/batch_parse_existing_jds.py --all --split-multi-positions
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
from app.services.multi_position_detector import get_multi_position_detector


def parse_existing_jds(
    limit: int = None,
    dry_run: bool = False,
    skip_parsed: bool = True,
    split_multi_positions: bool = False
):
    """
    批量解析现有的 JD
    
    Args:
        limit: 限制处理的数量，None 表示处理所有
        dry_run: 是否为演练模式（不写入数据库）
        skip_parsed: 是否跳过已解析的记录
        split_multi_positions: 是否检测并拆分多岗位帖子
    """
    db: Session = SessionLocal()
    parser = get_jd_parser()
    multi_position_detector = get_multi_position_detector() if split_multi_positions else None
    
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
        multi_position_count = 0
        new_jobs_created = 0
        
        for i, job in enumerate(jobs, 1):
            try:
                # 检查是否有 description
                if not job.description or not job.description.strip():
                    logger.debug(f"[{i}/{len(jobs)}] 跳过空 JD | id={job.id} | title={job.title}")
                    skipped_count += 1
                    continue
                
                logger.info(f"[{i}/{len(jobs)}] 解析 JD | id={job.id} | title={job.title}")
                
                # 检测多岗位
                if split_multi_positions and multi_position_detector:
                    if multi_position_detector.detect_multiple_positions(job.description):
                        multi_position_count += 1
                        logger.info(f"[{i}/{len(jobs)}] 🔀 检测到多岗位帖子 | id={job.id}")
                        
                        # 拆分岗位
                        from app.services.scraper.base import JobItem
                        original_job_item = JobItem(
                            title=job.title,
                            company=job.company,
                            url=job.url,
                            source=job.source,
                            source_id=job.source_id,
                            description=job.description,
                            city=job.city,
                        )
                        
                        positions = multi_position_detector.split_positions(
                            original_job_item, 
                            job.description
                        )
                        
                        if len(positions) > 1:
                            logger.info(f"[{i}/{len(jobs)}] 拆分成 {len(positions)} 个岗位")
                            
                            # 为每个拆分的岗位创建新记录（跳过第一个，更新原记录）
                            for pos_idx, (pos_title, pos_desc) in enumerate(positions):
                                if pos_idx == 0:
                                    # 更新原记录
                                    job.title = pos_title
                                    job.description = pos_desc
                                else:
                                    # 创建新记录
                                    if not dry_run:
                                        new_job = Job(
                                            title=pos_title,
                                            company=job.company,
                                            url=job.url,
                                            source=job.source,
                                            source_id=f"{job.source_id}_pos{pos_idx+1}" if job.source_id else None,
                                            description=pos_desc,
                                            city=job.city,
                                            salary_min=job.salary_min,
                                            salary_max=job.salary_max,
                                            is_remote=job.is_remote,
                                            pub_date=job.pub_date,
                                        )
                                        db.add(new_job)
                                        new_jobs_created += 1
                                        logger.info(f"[{i}/{len(jobs)}] ➕ 创建新岗位记录: {pos_title}")
                
                # 解析 JD
                result = parser.parse_jd(
                    jd_text=job.description,
                    title=job.title
                )
                
                if result["parse_success"]:
                    if not dry_run:
                        # 更新数据库 - 包含所有字段
                        job.company_intro = result["company_intro"]
                        job.job_requirements = result["job_requirements"]
                        job.job_responsibilities = result["job_responsibilities"]
                        
                        # 更新学历要求
                        if result.get("education_required"):
                            job.education_required = result["education_required"]
                        
                        # 更新联系方式
                        if result.get("contact_email"):
                            job.contact_email = result["contact_email"]
                        if result.get("contact_phone"):
                            job.contact_phone = result["contact_phone"]
                        if result.get("contact_wechat"):
                            job.contact_wechat = result["contact_wechat"]
                        
                        # 更新公司地址
                        if result.get("company_address"):
                            job.company_address = result["company_address"]
                        
                        # 更新福利待遇
                        if result.get("benefits"):
                            job.benefits = result["benefits"]
                        
                        # 批量commit优化：每10个job才commit一次（减少数据库压力）
                        if i % 10 == 0:
                            db.commit()
                        
                        # 日志显示更新的字段
                        updated_fields = ["JD结构"]
                        if result.get("education_required"):
                            updated_fields.append(f"学历={result['education_required']}")
                        if result.get("contact_email"):
                            updated_fields.append(f"邮箱={result['contact_email'][:20]}...")
                        if result.get("contact_phone"):
                            updated_fields.append(f"电话={result['contact_phone']}")
                        if result.get("contact_wechat"):
                            updated_fields.append(f"微信={result['contact_wechat']}")
                        if result.get("company_address"):
                            updated_fields.append(f"地址={result['company_address'][:30]}...")
                        if result.get("benefits"):
                            updated_fields.append(f"福利={result['benefits'][:30]}...")
                        
                        logger.info(f"[{i}/{len(jobs)}] ✅ 解析成功 | id={job.id} | {', '.join(updated_fields)}")
                    else:
                        logger.info(f"[{i}/{len(jobs)}] ✅ 解析成功（演练模式）| id={job.id} | "
                                   f"学历={result.get('education_required')} | "
                                   f"地址={result.get('company_address', '')[:30] if result.get('company_address') else 'N/A'} | "
                                   f"福利={result.get('benefits', '')[:30] if result.get('benefits') else 'N/A'} | "
                                   f"联系方式={bool(result.get('contact_email') or result.get('contact_phone'))}")
                    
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
        
        # 最后commit剩余的记录
        if not dry_run:
            try:
                db.commit()
                logger.info("✅ 最终批次已提交")
            except Exception as e:
                logger.error(f"❌ 最终提交失败: {e}")
                db.rollback()
        
        # 最终统计
        logger.info("=" * 60)
        logger.info("批量解析完成")
        logger.info(f"总计: {len(jobs)}")
        logger.info(f"成功: {success_count}")
        logger.info(f"失败: {failed_count}")
        logger.info(f"跳过: {skipped_count}")
        if split_multi_positions:
            logger.info(f"多岗位帖子: {multi_position_count}")
            logger.info(f"新创建岗位: {new_jobs_created}")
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
    parser.add_argument(
        "--split-multi-positions",
        action="store_true",
        help="检测并拆分多岗位帖子（会创建新记录）"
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
    logger.info(f"拆分多岗位: {'是' if args.split_multi_positions else '否'}")
    logger.info("=" * 60)
    
    if args.dry_run:
        logger.warning("⚠️  演练模式：不会写入数据库")
    else:
        logger.warning("⚠️  生产模式：将写入数据库")
    
    if args.split_multi_positions:
        logger.warning("⚠️  多岗位拆分：会创建新的数据库记录")
    
    # 执行
    parse_existing_jds(
        limit=limit,
        dry_run=args.dry_run,
        skip_parsed=not args.include_parsed,
        split_multi_positions=args.split_multi_positions
    )


if __name__ == "__main__":
    main()
