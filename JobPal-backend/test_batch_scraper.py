#!/usr/bin/env python3
"""
测试批量写入爬虫功能

验证：
1. 每爬取5条数据就写入数据库一次
2. 如果中断，已写入的数据不会丢失
3. 重新运行时会跳过已存在的数据

测试14: 修复错误拆分的岗位数据
- 扫描数据库中被错误拆分的记录
- 从 description 中重新提取正确的职位标题
- 合并或删除错误拆分的记录
"""
import asyncio
import sys
import os
import re
from typing import List, Dict, Optional, Tuple

# Add parent directory to path
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from loguru import logger
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.services.scraper.sources.v2ex import V2EXScraper
from app.database import SessionLocal
from app.models.job import Job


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
    # 检查命令行参数
    if len(sys.argv) > 1 and sys.argv[1] == "--fix":
        # 直接运行测试14
        asyncio.run(test_14_fix_split_jobs())
        sys.exit(0)
    
    print("""
╔════════════════════════════════════════════════════════════╗
║          JobPal 批量写入爬虫测试                           ║
╚════════════════════════════════════════════════════════════╝

测试内容：
1. 每爬取5条数据就写入数据库一次
2. 中断后重新运行，已保存的数据不会丢失
3. 自动跳过数据库中已存在的职位

其他功能：
- 运行 python test_batch_scraper.py --fix 进入修复模式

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


# ============================================================
# 测试14: 修复错误拆分的岗位数据
# ============================================================

def extract_job_title_from_description(description: str) -> Optional[str]:
    """
    从 JD 描述中提取正确的职位标题
    
    策略：
    1. 查找明确的岗位标题格式（【xxx工程师】、岗位：xxx 等）
    2. 查找第一行中包含岗位关键词的内容
    3. 返回 None 如果无法确定
    """
    if not description or len(description) < 50:
        return None
    
    # 岗位关键词
    position_keywords = [
        '工程师', '开发', '设计师', '经理', '总监', '专员', '主管', '架构师',
        '实习生', '产品', '运营', '测试', '算法', '数据', '前端', '后端',
        '顾问', '分析师', '研究员', '科学家', '助理', '秘书', '客服',
        'Engineer', 'Developer', 'Designer', 'Manager', 'Intern', 'Lead'
    ]
    
    # 模式1: 【岗位名】格式
    match = re.search(r'【([^】]+(?:' + '|'.join(position_keywords) + ')[^】]*)】', description, re.IGNORECASE)
    if match:
        return match.group(1).strip()
    
    # 模式2: [岗位名] 格式
    match = re.search(r'\[([^\]]+(?:' + '|'.join(position_keywords) + ')[^\]]*)\]', description, re.IGNORECASE)
    if match:
        return match.group(1).strip()
    
    # 模式3: 岗位/职位：xxx 格式
    match = re.search(r'(?:岗位|职位)[：:]\s*([^\n]+(?:' + '|'.join(position_keywords) + ')[^\n]*)', description, re.IGNORECASE)
    if match:
        return match.group(1).strip()
    
    # 模式4: 第一行包含岗位关键词
    first_line = description.split('\n')[0].strip()
    if any(kw in first_line for kw in position_keywords):
        # 清理第一行
        title = re.sub(r'\s*[\(（].*?[\)）]\s*', '', first_line)  # 移除括号内容
        title = re.sub(r'\s*\d+[-~到至]\d+[kKwW万]?\s*', '', title)  # 移除薪资
        title = title.strip()
        if len(title) >= 4 and len(title) <= 50:
            return title
    
    # 模式5: 查找 "招聘 xxx" 格式
    match = re.search(r'招聘\s*([^\n,，。]+(?:' + '|'.join(position_keywords) + ')[^\n,，。]*)', description, re.IGNORECASE)
    if match:
        return match.group(1).strip()
    
    return None


def is_bad_title(title: str) -> bool:
    """
    判断标题是否是错误拆分产生的（不是真正的职位标题）
    
    错误标题的特征：
    - 以动词开头（负责、熟悉、精通、掌握等）
    - 是技能描述或要求描述
    - 太长或太短
    """
    if not title:
        return True
    
    # 太短或太长
    if len(title) < 4 or len(title) > 100:
        return True
    
    # 以动词开头（职责描述）
    bad_prefixes = [
        '负责', '参与', '完成', '协助', '支持', '配合', '跟进', '维护',
        '开发', '设计', '编写', '实现', '优化', '管理', '推动', '主导',
        '熟悉', '精通', '掌握', '了解', '具备', '有', '拥有',
        '熟练', '良好', '优秀', '较强', '扎实',
        '本科', '硕士', '博士', '年以上', '年及以上',
        '对', '与', '在', '能', '会', '可', '需',
        '深入', '深耕', '调研', '探索', '研究',
        'Mentor', 'Knowledge', 'Experience', 'Strong', 'Proficient'
    ]
    
    for prefix in bad_prefixes:
        if title.startswith(prefix):
            return True
    
    # 包含明显的要求描述特征
    bad_patterns = [
        r'^\d+[、．.）\)年]',  # 以数字编号开头
        r'^[一二三四五六七八九十][、．.）\)]',  # 以中文数字编号开头
        r'经验者?优先',
        r'学历',
        r'以上$',
        r'优先$',
        r'者优先$',
    ]
    
    for pattern in bad_patterns:
        if re.search(pattern, title):
            return True
    
    return False


def fix_split_jobs(
    dry_run: bool = True,
    limit: Optional[int] = None,
    source: str = "v2ex"
) -> Dict:
    """
    修复错误拆分的岗位数据
    
    Args:
        dry_run: 是否为演练模式（不写入数据库）
        limit: 限制处理的记录数
        source: 数据来源
    
    Returns:
        统计信息字典
    """
    db: Session = SessionLocal()
    
    stats = {
        "total_scanned": 0,
        "bad_titles_found": 0,
        "fixed": 0,
        "deleted": 0,
        "failed": 0,
        "skipped": 0,
    }
    
    try:
        # 查询所有被拆分的记录（source_id 包含 _pos 后缀）
        query = db.query(Job).filter(
            Job.source == source,
            Job.source_id.like('%_pos%')
        )
        
        if limit:
            query = query.limit(limit)
        
        split_jobs = query.all()
        stats["total_scanned"] = len(split_jobs)
        
        logger.info(f"找到 {len(split_jobs)} 条被拆分的记录")
        
        # 按原始帖子分组
        grouped: Dict[str, List[Job]] = {}
        for job in split_jobs:
            # 提取原始 source_id（去掉 _posX 后缀）
            original_id = re.sub(r'_pos\d+$', '', job.source_id)
            if original_id not in grouped:
                grouped[original_id] = []
            grouped[original_id].append(job)
        
        logger.info(f"共 {len(grouped)} 个原始帖子被拆分")
        
        for original_id, jobs in grouped.items():
            logger.info(f"\n{'='*60}")
            logger.info(f"处理帖子: {original_id} (拆分成 {len(jobs)} 条)")
            
            # 检查每条记录的标题
            for job in jobs:
                stats["total_scanned"] += 1
                
                if is_bad_title(job.title):
                    stats["bad_titles_found"] += 1
                    logger.warning(f"  ❌ 错误标题: {job.title[:50]}...")
                    
                    # 尝试从 description 提取正确标题
                    new_title = extract_job_title_from_description(job.description)
                    
                    if new_title and not is_bad_title(new_title):
                        logger.info(f"  ✓ 提取到新标题: {new_title}")
                        
                        if not dry_run:
                            job.title = new_title
                            db.commit()
                            stats["fixed"] += 1
                        else:
                            logger.info(f"  [DRY RUN] 将更新标题为: {new_title}")
                            stats["fixed"] += 1
                    else:
                        logger.warning(f"  ⚠ 无法提取有效标题，建议删除此记录")
                        
                        if not dry_run:
                            # 可选：删除无法修复的记录
                            # db.delete(job)
                            # db.commit()
                            # stats["deleted"] += 1
                            pass
                        stats["failed"] += 1
                else:
                    logger.info(f"  ✓ 标题正常: {job.title[:50]}...")
                    stats["skipped"] += 1
        
        logger.info(f"\n{'='*60}")
        logger.info("修复统计:")
        logger.info(f"  扫描记录: {stats['total_scanned']}")
        logger.info(f"  错误标题: {stats['bad_titles_found']}")
        logger.info(f"  已修复: {stats['fixed']}")
        logger.info(f"  无法修复: {stats['failed']}")
        logger.info(f"  跳过: {stats['skipped']}")
        
        return stats
        
    except Exception as e:
        logger.error(f"修复失败: {e}", exc_info=True)
        db.rollback()
        raise
    finally:
        db.close()


def merge_split_jobs(
    dry_run: bool = True,
    source: str = "v2ex"
) -> Dict:
    """
    合并被错误拆分的岗位记录
    
    策略：
    - 找到同一个原始帖子的所有拆分记录
    - 保留第一条记录，更新其标题
    - 删除其他重复记录
    
    Args:
        dry_run: 是否为演练模式
        source: 数据来源
    
    Returns:
        统计信息
    """
    db: Session = SessionLocal()
    
    stats = {
        "groups_found": 0,
        "records_merged": 0,
        "records_deleted": 0,
    }
    
    try:
        # 查询所有被拆分的记录
        split_jobs = db.query(Job).filter(
            Job.source == source,
            Job.source_id.like('%_pos%')
        ).all()
        
        # 按原始帖子分组
        grouped: Dict[str, List[Job]] = {}
        for job in split_jobs:
            original_id = re.sub(r'_pos\d+$', '', job.source_id)
            if original_id not in grouped:
                grouped[original_id] = []
            grouped[original_id].append(job)
        
        stats["groups_found"] = len(grouped)
        logger.info(f"找到 {len(grouped)} 组被拆分的记录")
        
        for original_id, jobs in grouped.items():
            if len(jobs) <= 1:
                continue
            
            logger.info(f"\n处理帖子 {original_id}: {len(jobs)} 条记录")
            
            # 按 source_id 排序，保留 _pos1
            jobs.sort(key=lambda j: j.source_id)
            primary_job = jobs[0]
            
            # 尝试从 description 提取正确标题
            new_title = extract_job_title_from_description(primary_job.description)
            if new_title and not is_bad_title(new_title):
                logger.info(f"  新标题: {new_title}")
                if not dry_run:
                    primary_job.title = new_title
                    primary_job.source_id = original_id  # 恢复原始 source_id
            
            # 删除其他记录
            for job in jobs[1:]:
                logger.info(f"  删除: {job.title[:40]}... (id={job.id})")
                if not dry_run:
                    db.delete(job)
                stats["records_deleted"] += 1
            
            stats["records_merged"] += 1
            
            if not dry_run:
                db.commit()
        
        logger.info(f"\n{'='*60}")
        logger.info("合并统计:")
        logger.info(f"  处理组数: {stats['groups_found']}")
        logger.info(f"  合并记录: {stats['records_merged']}")
        logger.info(f"  删除记录: {stats['records_deleted']}")
        
        return stats
        
    except Exception as e:
        logger.error(f"合并失败: {e}", exc_info=True)
        db.rollback()
        raise
    finally:
        db.close()


def scan_all_bad_titles(
    source: str = "v2ex",
    limit: Optional[int] = None
) -> List[Dict]:
    """
    扫描所有数据库记录，找出标题有问题的记录
    
    Args:
        source: 数据来源
        limit: 限制扫描数量
    
    Returns:
        问题记录列表
    """
    db: Session = SessionLocal()
    
    bad_records = []
    
    try:
        query = db.query(Job).filter(Job.source == source)
        if limit:
            query = query.limit(limit)
        
        jobs = query.all()
        logger.info(f"扫描 {len(jobs)} 条记录...")
        
        for job in jobs:
            if is_bad_title(job.title):
                # 尝试提取正确标题
                suggested_title = extract_job_title_from_description(job.description)
                
                bad_records.append({
                    "id": job.id,
                    "source_id": job.source_id,
                    "current_title": job.title,
                    "suggested_title": suggested_title,
                    "company": job.company,
                    "url": job.url,
                })
        
        logger.info(f"找到 {len(bad_records)} 条问题记录")
        return bad_records
        
    finally:
        db.close()


async def test_14_fix_split_jobs():
    """测试14: 修复错误拆分的岗位数据"""
    print("""
╔════════════════════════════════════════════════════════════╗
║          测试14: 修复错误拆分的岗位数据                    ║
╚════════════════════════════════════════════════════════════╝

功能：
1. 扫描数据库中被错误拆分的记录（source_id 包含 _pos 后缀）
2. 检测标题是否是错误的（职责描述、要求描述等）
3. 从 description 中提取正确的职位标题
4. 合并或修复错误记录

选项：
1. 扫描所有问题标题（只读）
2. 修复错误标题（演练模式）
3. 修复错误标题（写入数据库）
4. 合并拆分记录（演练模式）
5. 合并拆分记录（写入数据库）
6. 退出
""")
    
    while True:
        choice = input("\n请选择操作 [1-6]: ").strip()
        
        if choice == "1":
            print("\n扫描所有问题标题...")
            bad_records = scan_all_bad_titles(limit=100)
            
            print(f"\n找到 {len(bad_records)} 条问题记录:\n")
            for i, record in enumerate(bad_records[:20], 1):
                print(f"{i}. ID={record['id']}")
                print(f"   当前标题: {record['current_title'][:60]}...")
                print(f"   建议标题: {record['suggested_title'] or '无法提取'}")
                print(f"   公司: {record['company']}")
                print()
            
            if len(bad_records) > 20:
                print(f"... 还有 {len(bad_records) - 20} 条记录")
        
        elif choice == "2":
            print("\n修复错误标题（演练模式）...")
            stats = fix_split_jobs(dry_run=True, limit=50)
            print(f"\n统计: {stats}")
        
        elif choice == "3":
            confirm = input("\n⚠️  将写入数据库，确认？[y/N]: ").strip().lower()
            if confirm == 'y':
                print("\n修复错误标题（写入数据库）...")
                stats = fix_split_jobs(dry_run=False)
                print(f"\n统计: {stats}")
        
        elif choice == "4":
            print("\n合并拆分记录（演练模式）...")
            stats = merge_split_jobs(dry_run=True)
            print(f"\n统计: {stats}")
        
        elif choice == "5":
            confirm = input("\n⚠️  将删除重复记录，确认？[y/N]: ").strip().lower()
            if confirm == 'y':
                print("\n合并拆分记录（写入数据库）...")
                stats = merge_split_jobs(dry_run=False)
                print(f"\n统计: {stats}")
        
        elif choice == "6":
            print("退出")
            break
        
        else:
            print("无效选项，请重新选择")
