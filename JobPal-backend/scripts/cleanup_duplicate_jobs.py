"""
清理数据库中的重复职位

问题：同一职位因 URL 中 track_id 不同被多次插入。
策略：
1. 按 title + company 分组找到重复记录
2. 每组保留浏览次数最多的（若相同则保留最早创建的）
3. 删除其余重复记录
4. 重新计算所有记录的 url_hash（使用新的去追踪参数逻辑）

用法:
    python scripts/cleanup_duplicate_jobs.py [--dry-run]
"""
import sys
import os

# 添加项目根目录到 path
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from collections import defaultdict
from sqlalchemy import text
from loguru import logger

from app.database import SessionLocal
from app.models.job import Job
from app.services.job_service import JobService


def cleanup_duplicates(dry_run: bool = False):
    """清理重复职位"""
    db = SessionLocal()
    
    try:
        # 1. 查找所有重复的 title + company 组合
        logger.info("正在扫描重复职位...")
        
        all_jobs = db.query(Job).filter(Job.is_active == True).all()
        logger.info(f"总计 {len(all_jobs)} 条活跃职位")
        
        # 按 title + company 分组
        groups = defaultdict(list)
        for job in all_jobs:
            key = f"{(job.title or '').strip()}|{(job.company or '').strip()}"
            groups[key].append(job)
        
        # 找出有重复的组
        duplicate_groups = {k: v for k, v in groups.items() if len(v) > 1}
        
        if not duplicate_groups:
            logger.info("没有发现重复职位！")
        else:
            logger.info(f"发现 {len(duplicate_groups)} 组重复职位")
            
            total_to_delete = 0
            ids_to_delete = []
            
            for key, jobs in duplicate_groups.items():
                # 按 view_count 降序、created_at 升序 排序，取第一个保留
                jobs.sort(key=lambda j: (-(j.view_count or 0), j.created_at or j.id))
                keep = jobs[0]
                remove = jobs[1:]
                
                logger.info(
                    f"  重复组: {key} ({len(jobs)} 条) -> "
                    f"保留 id={keep.id} (views={keep.view_count}), "
                    f"删除 ids={[j.id for j in remove]}"
                )
                
                for job in remove:
                    # 将被删除记录的浏览数合并到保留记录
                    keep.view_count = (keep.view_count or 0) + (job.view_count or 0)
                    keep.apply_count = (keep.apply_count or 0) + (job.apply_count or 0)
                    ids_to_delete.append(job.id)
                
                total_to_delete += len(remove)
            
            logger.info(f"将删除 {total_to_delete} 条重复记录")
            
            if not dry_run:
                # 先更新保留记录的计数
                db.flush()
                # 删除重复记录
                db.query(Job).filter(Job.id.in_(ids_to_delete)).delete(synchronize_session='fetch')
                db.commit()
                logger.info(f"已删除 {total_to_delete} 条重复记录")
            else:
                logger.info("[DRY RUN] 未实际删除，添加 --no-dry-run 参数执行删除")
        
        # 2. 重新计算所有记录的 url_hash（使用新的去追踪参数逻辑）
        logger.info("正在重新计算 url_hash...")
        
        remaining_jobs = db.query(Job).all()
        updated = 0
        hash_conflicts = []
        
        for job in remaining_jobs:
            new_hash = JobService.generate_url_hash(job.url)
            if new_hash != job.url_hash:
                # 检查新 hash 是否会冲突
                conflict = db.query(Job).filter(
                    Job.url_hash == new_hash,
                    Job.id != job.id
                ).first()
                
                if conflict:
                    hash_conflicts.append((job.id, conflict.id, job.url))
                    logger.warning(
                        f"  Hash 冲突: job {job.id} 与 job {conflict.id} "
                        f"(新 hash 相同，需要合并)"
                    )
                else:
                    job.url_hash = new_hash
                    updated += 1
        
        if hash_conflicts:
            logger.info(f"发现 {len(hash_conflicts)} 个 hash 冲突，需要合并:")
            for job_id, conflict_id, url in hash_conflicts:
                # 合并：保留 conflict_id（已有正确 hash），删除 job_id
                job_to_remove = db.query(Job).filter(Job.id == job_id).first()
                job_to_keep = db.query(Job).filter(Job.id == conflict_id).first()
                
                if job_to_remove and job_to_keep:
                    # 合并计数
                    job_to_keep.view_count = (job_to_keep.view_count or 0) + (job_to_remove.view_count or 0)
                    job_to_keep.apply_count = (job_to_keep.apply_count or 0) + (job_to_remove.apply_count or 0)
                    
                    logger.info(
                        f"  合并 job {job_id} -> job {conflict_id}: "
                        f"{job_to_remove.title} @ {job_to_remove.company}"
                    )
                    
                    if not dry_run:
                        db.delete(job_to_remove)
        
        if not dry_run:
            db.commit()
            logger.info(f"已更新 {updated} 条记录的 url_hash")
        else:
            logger.info(f"[DRY RUN] 将更新 {updated} 条记录的 url_hash")
        
        logger.info("清理完成！")
        
    except Exception as e:
        db.rollback()
        logger.error(f"清理失败: {e}")
        raise
    finally:
        db.close()


if __name__ == "__main__":
    dry_run = "--dry-run" in sys.argv or len(sys.argv) == 1
    if dry_run:
        logger.info("=== DRY RUN 模式（不会实际修改数据库）===")
        logger.info("使用 --no-dry-run 参数执行实际清理")
    
    cleanup_duplicates(dry_run=dry_run)
