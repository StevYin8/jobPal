"""
智能批量插入辅助函数

用于所有爬虫的批量数据库插入操作
优化版 - 2024-02-13
"""
import hashlib
import json
import asyncio
from typing import List, Callable, Any
from loguru import logger

from app.services.job_quality import is_complete_job_payload, job_payload_quality_reason


async def smart_batch_insert(
    jobs: List[Any],
    get_connection_func: Callable,
    batch_size: int = 50
) -> int:
    """
    智能批量插入职位到数据库
    
    策略：
    1. 正常情况：批量插入，每 batch_size 个 commit 一次（减少 98% 的数据库压力）
    2. 失败时：自动降级为逐个重试，确保不丢数据
    
    Args:
        jobs: JobItem 列表
        get_connection_func: 获取数据库连接的函数
        batch_size: 批量大小，默认 50
    
    Returns:
        成功保存的数量
    """
    if not jobs:
        return 0

    valid_jobs = []
    skipped_incomplete = 0
    for job in jobs:
        try:
            job_data = job.to_dict()
        except Exception as exc:
            logger.warning(f"⚠️ Failed to read job payload before insert: {exc}")
            skipped_incomplete += 1
            continue
        if not is_complete_job_payload(job_data):
            skipped_incomplete += 1
            logger.debug(
                "Skipping incomplete scraped job: {} @ {} ({})",
                job_data.get("title"),
                job_data.get("company"),
                job_payload_quality_reason(job_data),
            )
            continue
        valid_jobs.append(job)

    if skipped_incomplete:
        logger.info(f"🚫 Skipped {skipped_incomplete}/{len(jobs)} incomplete jobs before DB insert")
    jobs = valid_jobs
    if not jobs:
        return 0
    
    saved = 0
    total_batches = (len(jobs) + batch_size - 1) // batch_size
    
    logger.info(f"📦 Starting smart batch insert: {len(jobs)} jobs, {total_batches} batches (size={batch_size})")
    
    # 按批次处理
    for batch_idx in range(0, len(jobs), batch_size):
        batch = jobs[batch_idx:batch_idx + batch_size]
        batch_num = batch_idx // batch_size + 1
        
        conn = None
        try:
            conn = get_connection_func()
            if conn is None:
                logger.warning(f"❌ Failed to get DB connection for batch {batch_num}/{total_batches}")
                continue
            
            # 尝试批量插入
            batch_saved = 0
            with conn.cursor() as cursor:
                for job in batch:
                    try:
                        # 检查是否已存在
                        url_hash = hashlib.md5(job.url.encode('utf-8')).hexdigest()
                        cursor.execute(
                            "SELECT id FROM jobs WHERE url_hash = %s LIMIT 1",
                            (url_hash,)
                        )
                        if cursor.fetchone():
                            logger.debug(f"Job already exists: {getattr(job, 'source_id', job.url[:30])}")
                            continue
                        
                        # 准备数据
                        job_data = job.to_dict()
                        job_data['url_hash'] = url_hash
                        
                        # 转换 JSON 字段
                        if job_data.get('city'):
                            if isinstance(job_data['city'], str):
                                job_data['city'] = json.dumps([job_data['city']], ensure_ascii=False)
                            elif isinstance(job_data['city'], list):
                                job_data['city'] = json.dumps(job_data['city'], ensure_ascii=False)
                            else:
                                job_data['city'] = None
                        else:
                            job_data['city'] = None
                        
                        if job_data.get('tags'):
                            job_data['tags'] = json.dumps(job_data['tags'], ensure_ascii=False)
                        else:
                            job_data['tags'] = None
                        
                        if job_data.get('skills'):
                            job_data['skills'] = json.dumps(job_data['skills'], ensure_ascii=False)
                        else:
                            job_data['skills'] = None
                        
                        # 设置默认值
                        if not job_data.get('job_type'):
                            job_data['job_type'] = 'full-time'
                        
                        job_data['is_remote'] = 1 if job_data.get('is_remote') else 0
                        
                        # 构建 INSERT 语句
                        columns = [
                            'title', 'company', 'url', 'source', 'url_hash',
                            'city', 'salary_min', 'salary_max', 'salary_raw',
                            'description', 'benefits',
                            'company_intro', 'job_requirements', 'job_responsibilities', 'company_address',
                            'company_size', 'company_industry',
                            'experience_required', 'education_required', 'job_type', 'is_remote',
                            'tags', 'skills', 'source_id',
                            'publisher_name', 'pub_date',
                            'contact_email', 'contact_phone', 'contact_wechat'
                        ]
                        
                        insert_columns = []
                        insert_values = []
                        
                        for col in columns:
                            value = job_data.get(col)
                            if col in ['title', 'company', 'url', 'source', 'url_hash', 'job_type']:
                                insert_columns.append(col)
                                insert_values.append(value)
                            elif value is not None:
                                insert_columns.append(col)
                                insert_values.append(value)
                        
                        placeholders = ', '.join(['%s'] * len(insert_columns))
                        column_names = ', '.join(insert_columns)
                        
                        insert_sql = f"INSERT INTO jobs ({column_names}) VALUES ({placeholders})"
                        cursor.execute(insert_sql, tuple(insert_values))
                        batch_saved += 1
                        
                    except Exception as e:
                        logger.warning(f"⚠️ Error preparing job in batch: {e}")
                        continue
                
                # 批量 commit
                conn.commit()
                saved += batch_saved
                logger.info(f"✅ Batch {batch_num}/{total_batches}: saved {batch_saved}/{len(batch)} jobs (total: {saved})")
                
        except Exception as e:
            logger.warning(f"⚠️ Batch {batch_num}/{total_batches} failed: {e}, retrying individually...")
            if conn:
                try:
                    conn.rollback()
                except:
                    pass
            
            # 降级：逐个重试这一批
            for job in batch:
                retry_conn = None
                try:
                    retry_conn = get_connection_func()
                    if not retry_conn:
                        continue
                    
                    with retry_conn.cursor() as cursor:
                        # 检查重复
                        url_hash = hashlib.md5(job.url.encode('utf-8')).hexdigest()
                        cursor.execute("SELECT id FROM jobs WHERE url_hash = %s LIMIT 1", (url_hash,))
                        if cursor.fetchone():
                            continue
                        
                        # 准备并插入数据
                        job_data = job.to_dict()
                        job_data['url_hash'] = url_hash
                        
                        # JSON 字段转换
                        if job_data.get('city'):
                            if isinstance(job_data['city'], str):
                                job_data['city'] = json.dumps([job_data['city']], ensure_ascii=False)
                            elif isinstance(job_data['city'], list):
                                job_data['city'] = json.dumps(job_data['city'], ensure_ascii=False)
                            else:
                                job_data['city'] = None
                        else:
                            job_data['city'] = None
                        
                        if job_data.get('tags'):
                            job_data['tags'] = json.dumps(job_data['tags'], ensure_ascii=False)
                        else:
                            job_data['tags'] = None
                        
                        if job_data.get('skills'):
                            job_data['skills'] = json.dumps(job_data['skills'], ensure_ascii=False)
                        else:
                            job_data['skills'] = None
                        
                        if not job_data.get('job_type'):
                            job_data['job_type'] = 'full-time'
                        
                        job_data['is_remote'] = 1 if job_data.get('is_remote') else 0
                        
                        columns = [
                            'title', 'company', 'url', 'source', 'url_hash',
                            'city', 'salary_min', 'salary_max', 'salary_raw',
                            'description', 'benefits',
                            'company_intro', 'job_requirements', 'job_responsibilities', 'company_address',
                            'company_size', 'company_industry',
                            'experience_required', 'education_required', 'job_type', 'is_remote',
                            'tags', 'skills', 'source_id',
                            'publisher_name', 'pub_date',
                            'contact_email', 'contact_phone', 'contact_wechat'
                        ]
                        
                        insert_columns = []
                        insert_values = []
                        
                        for col in columns:
                            value = job_data.get(col)
                            if col in ['title', 'company', 'url', 'source', 'url_hash', 'job_type']:
                                insert_columns.append(col)
                                insert_values.append(value)
                            elif value is not None:
                                insert_columns.append(col)
                                insert_values.append(value)
                        
                        placeholders = ', '.join(['%s'] * len(insert_columns))
                        column_names = ', '.join(insert_columns)
                        
                        insert_sql = f"INSERT INTO jobs ({column_names}) VALUES ({placeholders})"
                        cursor.execute(insert_sql, tuple(insert_values))
                        retry_conn.commit()
                        saved += 1
                        
                except Exception as e2:
                    logger.error(f"❌ Failed to save job individually: {job.title[:30]}, error: {e2}")
                finally:
                    if retry_conn:
                        try:
                            retry_conn.close()
                        except:
                            pass
            
            logger.info(f"🔄 Batch {batch_num} retry completed")
            
        finally:
            if conn:
                try:
                    conn.close()
                except:
                    pass
    
    logger.info(f"✅ Smart batch insert completed: {saved}/{len(jobs)} jobs saved")
    return saved
