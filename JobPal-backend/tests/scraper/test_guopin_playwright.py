#!/usr/bin/env python3
"""
国聘网 Playwright 爬虫测试工具

运行方式:
    python tests/scraper/test_guopin_playwright.py
    
或使用菜单选择测试项目
"""
import asyncio
import sys
import os
from pathlib import Path
from datetime import datetime, timedelta
from typing import List
from collections import Counter

# 添加项目路径
sys.path.insert(0, str(Path(__file__).parent.parent.parent))

from app.services.scraper.sources.guopin import GuoPinScraper
from app.services.scraper.base import JobItem
from app.database import get_db, SessionLocal
from app.models.job import Job
from loguru import logger


def test_guopin_scraper():
    """测试 1: 国聘爬虫抓取（不入库）"""
    print("=" * 60)
    print("测试 1: 国聘爬虫抓取")
    print("=" * 60)
    
    async def run():
        scraper = GuoPinScraper()
        
        try:
            pages_str = input("抓取页数 [1-5, 默认1]: ").strip()
            pages = int(pages_str) if pages_str else 1
            pages = min(max(1, pages), 5)
        except:
            pages = 1
        
        print(f"\n正在抓取国聘网职位（{pages} 页）...")
        print("-" * 40)
        
        try:
            all_jobs = []
            for page_num in range(1, pages + 1):
                print(f"\n正在抓取第 {page_num}/{pages} 页...")
                jobs = await scraper.fetch_job_list(page=page_num, page_size=20)
                print(f"  ✓ 第 {page_num} 页获取到 {len(jobs)} 个职位")
                all_jobs.extend(jobs)
                
                if page_num < pages:
                    await asyncio.sleep(2)
            
            print(f"\n✓ 共找到 {len(all_jobs)} 个职位\n")
            
            if all_jobs:
                print(f"共 {len(all_jobs)} 个职位（仅列表数据）：")
                for i, job in enumerate(all_jobs[:10], 1):
                    print(f"\n{'='*60}")
                    print(f"【{i}】{job.title}")
                    print(f"{'='*60}")
                    print(f"  [基本信息]")
                    print(f"    岗位名称: {job.title}")
                    print(f"    公司名称: {job.company}")
                    print(f"    来源: {job.source}")
                    print(f"    来源ID: {job.source_id}")
                    print(f"    链接: {job.url}")
                    print(f"  [地点]")
                    print(f"    城市: {job.city or '未知'}")
                    print(f"  [薪资]")
                    if job.salary_min and job.salary_max:
                        print(f"    薪资范围: {job.salary_min}-{job.salary_max}")
                    print(f"    薪资原文: {job.salary_raw or '面议'}")
                    print(f"  [要求]")
                    print(f"    学历要求: {job.education_required or '不限'}")
                    print(f"    经验要求: {job.experience_required or '不限'}")
                
                if len(all_jobs) > 10:
                    print(f"\n... 还有 {len(all_jobs) - 10} 个职位")
            
            return all_jobs
        
        finally:
            await scraper.close()
    
    return asyncio.run(run())
        
def test_small_scale_scrape():
    """测试 2: 小规模深度抓取（含详情页）"""
    print("=" * 60)
    print("测试 2: 小规模深度抓取测试")
    print("=" * 60)
    print("用于检查详情页解析是否正确（会进入详情页提取完整信息）\n")
    
    async def run():
        scraper = GuoPinScraper()
        
        try:
            pages_str = input("抓取页数 [1-3, 默认1]: ").strip()
            pages = int(pages_str) if pages_str else 1
            pages = min(max(1, pages), 3)
        except:
            pages = 1
        
        print(f"\n开始抓取 {pages} 页（深度解析，会较慢）...")
        print("-" * 60)
        
        try:
            all_jobs = []
            for page_num in range(1, pages + 1):
                print(f"\n正在抓取第 {page_num} 页...")
                jobs = await scraper.fetch_job_list(page=page_num, page_size=20)
                print(f"  ✓ 第 {page_num} 页获取 {len(jobs)} 个职位")
                
                # 抓取详情
                print(f"  正在获取详情...")
                detailed_jobs = []
                for i, job in enumerate(jobs, 1):
                    print(f"    [{i}/{len(jobs)}] {job.title}")
                    detail = await scraper.fetch_job_detail(job.url)
                    if detail:
                        detailed_jobs.append(detail)
                    await asyncio.sleep(1)
                
                all_jobs.extend(detailed_jobs)
                print(f"  ✓ 获取到 {len(detailed_jobs)} 个详情")
            
            print(f"\n✅ 总共找到 {len(all_jobs)} 个职位")
            print("\n" + "=" * 60)
            print("详细数据检查")
            print("=" * 60)
            
            # 显示所有职位的详细信息
            for i, job in enumerate(all_jobs, 1):
                print(f"\n{'='*60}")
                print(f"【{i}】{job.title}")
                print(f"{'='*60}")
                
                print(f"  [基本信息]")
                print(f"    岗位名称: {job.title}")
                print(f"    公司名称: {job.company}")
                print(f"    来源: {job.source}")
                print(f"    来源ID: {job.source_id}")
                print(f"    链接: {job.url}")
                
                print(f"  [地点]")
                print(f"    城市: {job.city or '未知'}")
                
                print(f"  [薪资]")
                if job.salary_min and job.salary_max:
                    print(f"    薪资范围: {job.salary_min:,} - {job.salary_max:,} 元/月")
                else:
                    print(f"    薪资范围: 未知")
                print(f"    薪资原文: {job.salary_raw or '面议'}")
                
                print(f"  [要求]")
                print(f"    经验要求: {job.experience_required or '不限'}")
                print(f"    学历要求: {job.education_required or '不限'}")
                
                print(f"  [标签/技能]")
                print(f"    技能: {job.skills if job.skills else []}")
                
                print(f"  [描述]")
                if job.description:
                    desc_len = len(job.description)
                    desc_preview = job.description[:200].replace('\n', ' ')
                    print(f"    长度: {desc_len} 字")
                    print(f"    预览: {desc_preview}...")
                else:
                    print(f"    无描述")
            
            # 数据质量统计
            print(f"\n" + "=" * 60)
            print("数据质量统计")
            print("=" * 60)
            
            total = max(len(all_jobs), 1)
            
            has_company = sum(1 for j in all_jobs if j.company and j.company != "未知公司")
            has_city = sum(1 for j in all_jobs if j.city)
            has_salary = sum(1 for j in all_jobs if j.salary_min and j.salary_max)
            has_source_id = sum(1 for j in all_jobs if j.source_id)
            has_desc = sum(1 for j in all_jobs if j.description and len(j.description) > 100)
            has_skills = sum(1 for j in all_jobs if j.skills)
            
            print(f"\n  [基本信息覆盖率]")
            print(f"    公司名: {has_company}/{total} ({has_company*100//total}%)")
            print(f"    城市: {has_city}/{total} ({has_city*100//total}%)")
            print(f"    薪资解析: {has_salary}/{total} ({has_salary*100//total}%)")
            print(f"    来源ID: {has_source_id}/{total} ({has_source_id*100//total}%)")
            print(f"    完整描述(>100字): {has_desc}/{total} ({has_desc*100//total}%)")
            print(f"    技能标签: {has_skills}/{total} ({has_skills*100//total}%)")
            
            return all_jobs
            
        finally:
            await scraper.close()
    
    return asyncio.run(run())
    
def test_save_to_db():
    """测试 3: 保存到数据库（小规模测试）"""
    print("=" * 60)
    print("测试 3: 保存到数据库")
    print("=" * 60)
    
    async def run():
        scraper = GuoPinScraper()
        
        try:
            pages_str = input("抓取页数 [1-5, 默认2]: ").strip()
            max_pages = int(pages_str) if pages_str else 2
            max_pages = min(max(1, max_pages), 5)
        except:
            max_pages = 2
        
        print(f"\n开始抓取 {max_pages} 页并保存到数据库...")
        
        db = SessionLocal()
        saved_count = 0
        duplicate_count = 0
        
        try:
            all_jobs = []
            for page in range(1, max_pages + 1):
                print(f"\n  正在抓取第 {page}/{max_pages} 页...")
                jobs = await scraper.fetch_job_list(page=page, page_size=20)
                print(f"    第 {page} 页找到 {len(jobs)} 个职位")
                
                # 抓取详情
                print(f"    正在获取详情...")
                for i, job in enumerate(jobs, 1):
                    print(f"      [{i}/{len(jobs)}] {job.title[:30]}...")
                    detail = await scraper.fetch_job_detail(job.url)
                    if detail:
                        all_jobs.append(detail)
                    await asyncio.sleep(1)
                
                if page < max_pages:
                    await asyncio.sleep(2)
            
            print(f"\n✅ 找到 {len(all_jobs)} 个职位")
            
            if not all_jobs:
                print("⚠️  没有数据，跳过保存")
                return []
            
            print("\n💾 保存到数据库...")
            
            for job_item in all_jobs:
                try:
                    # 检查是否已存在
                    existing = db.query(Job).filter(
                        Job.source == job_item.source,
                        Job.source_id == job_item.source_id
                    ).first()
                    
                    if existing:
                        print(f"  ⊘ 跳过: {job_item.title}（已存在）")
                        duplicate_count += 1
                        continue
                    
                    # 创建新记录
                    job = Job(
                        title=job_item.title,
                        company=job_item.company,
                        url=job_item.url,
                        source=job_item.source,
                        source_id=job_item.source_id,
                        city=job_item.city,
                        salary_raw=job_item.salary_raw,
                        salary_min=job_item.salary_min,
                        salary_max=job_item.salary_max,
                        education_required=job_item.education_required,
                        experience_required=job_item.experience_required,
                        skills=job_item.skills,
                        description=job_item.description,
                        posted_at=datetime.now(),
                        scraped_at=datetime.now(),
                    )
                    
                    db.add(job)
                    saved_count += 1
                    print(f"  ✓ 保存: {job_item.title}")
                    
                except Exception as e:
                    print(f"  ✗ 保存失败: {job_item.title} - {e}")
            
            db.commit()
            
            print(f"\n{'='*60}")
            print(f"✅ 保存完成！")
            print(f"{'='*60}")
            print(f"  保存: {saved_count} 个")
            print(f"  跳过: {duplicate_count} 个（已存在）")
            
            # 验证数据库
            total = db.query(Job).filter_by(source='guopin').count()
            print(f"\n  数据库总数: {total} 个国聘职位")
            
            return all_jobs
        
        finally:
            db.close()
            await scraper.close()
    
    return asyncio.run(run())
    
def test_batch_scrape():
    """测试 4: 批量抓取国聘网数据（大规模）"""
    print("=" * 60)
    print("测试 4: 批量抓取国聘网数据")
    print("=" * 60)
    
    async def run():
        scraper = GuoPinScraper()
        
        try:
            pages_str = input("抓取页数 [最多100, 默认10]: ").strip()
            max_pages = int(pages_str) if pages_str else 10
            max_pages = min(max(1, max_pages), 100)
        except:
            max_pages = 10
        
        try:
            batch_str = input("批量落库大小 [默认10]: ").strip()
            batch_size = int(batch_str) if batch_str else 10
            batch_size = min(max(1, batch_size), 50)
        except:
            batch_size = 10
        
        print(f"\n开始批量抓取 {max_pages} 页...")
        print(f"💾 数据将自动保存到数据库（每 {batch_size} 个 commit 一次）")
        print("-" * 60)
        
        db = SessionLocal()
        stats = {
            "total_fetched": 0,
            "saved": 0,
            "duplicates": 0,
            "failed": 0,
            "pending_commit": 0,  # 待提交数量
        }
        
        try:
            for page in range(1, max_pages + 1):
                print(f"\n📄 第 {page}/{max_pages} 页")
                
                try:
                    jobs = await scraper.fetch_job_list(page=page, page_size=20)
                    
                    if not jobs:
                        print("  ⚠️  没有更多数据")
                        break
                    
                    print(f"  ✓ 获取到 {len(jobs)} 个职位")
                    stats["total_fetched"] += len(jobs)
                    
                    # 抓取详情并保存
                    for i, job in enumerate(jobs, 1):
                        try:
                            print(f"    [{i}/{len(jobs)}] {job.title[:30]}...")
                            detail = await scraper.fetch_job_detail(job.url)
                            
                            if detail:
                                # 检查是否已存在
                                existing = db.query(Job).filter(
                                    Job.source == detail.source,
                                    Job.source_id == detail.source_id
                                ).first()
                                
                                if existing:
                                    stats["duplicates"] += 1
                                else:
                                    job_obj = Job(
                                        title=detail.title,
                                        company=detail.company,
                                        url=detail.url,
                                        source=detail.source,
                                        source_id=detail.source_id,
                                        city=detail.city,
                                        salary_raw=detail.salary_raw,
                                        salary_min=detail.salary_min,
                                        salary_max=detail.salary_max,
                                        education_required=detail.education_required,
                                        experience_required=detail.experience_required,
                                        skills=detail.skills,
                                        description=detail.description,
                                        posted_at=datetime.now(),
                                        scraped_at=datetime.now(),
                                    )
                                    db.add(job_obj)
                                    stats["saved"] += 1
                                    stats["pending_commit"] += 1
                                    
                                    # 批量落库：达到 batch_size 就 commit
                                    if stats["pending_commit"] >= batch_size:
                                        db.commit()
                                        print(f"      💾 已落库 {stats['pending_commit']} 个（总计 {stats['saved']}）")
                                        stats["pending_commit"] = 0
                            else:
                                stats["failed"] += 1
                            
                            await asyncio.sleep(1)
                            
                        except Exception as e:
                            print(f"      ✗ 错误: {e}")
                            stats["failed"] += 1
                    
                    # 每页结束后，如果还有待提交的数据，也 commit
                    if stats["pending_commit"] > 0:
                        db.commit()
                        print(f"  💾 页结束落库 {stats['pending_commit']} 个")
                        stats["pending_commit"] = 0
                    
                    print(f"  ✅ 第 {page} 页完成: 总新增 {stats['saved']} 个")
                    
                except Exception as e:
                    print(f"  ❌ 第 {page} 页错误: {e}")
                
                # 休息一下
                await asyncio.sleep(2)
            
            # 最后确保所有数据都已提交
            if stats["pending_commit"] > 0:
                db.commit()
                print(f"\n💾 最终落库 {stats['pending_commit']} 个")
            
            print(f"\n{'='*60}")
            print(f"✅ 批量抓取完成！")
            print(f"{'='*60}")
            print(f"\n📊 统计信息:")
            print(f"  - 总职位数: {stats['total_fetched']}")
            print(f"  - 保存到数据库: {stats['saved']}")
            print(f"  - 跳过重复: {stats['duplicates']}")
            print(f"  - 失败: {stats['failed']}")
            print(f"  - 批量大小: 每 {batch_size} 个 commit")
            
        finally:
            db.close()
            await scraper.close()
    
    return asyncio.run(run())
    
def test_query_jobs():
    """测试 5: 从数据库查询国聘职位"""
    print("=" * 60)
    print("测试 5: 查询数据库中的国聘职位")
    print("=" * 60)
    
    db = SessionLocal()
    try:
        # 统计
        total = db.query(Job).filter_by(source='guopin').count()
        recent = db.query(Job).filter(
            Job.source == 'guopin',
            Job.scraped_at >= datetime.now() - timedelta(days=7)
        ).count()
        
        print(f"\n数据库统计:")
        print(f"  总职位数: {total}")
        print(f"  最近7天: {recent}")
        
        # 查询最新10个职位
        print("\n" + "-" * 40)
        print("最新10个职位:")
        
        jobs = db.query(Job).filter_by(source='guopin').order_by(
            Job.scraped_at.desc()
        ).limit(10).all()
        
        for i, job in enumerate(jobs, 1):
            print(f"\n【{i}】{job.title}")
            print(f"    公司: {job.company}")
            print(f"    城市: {job.city or '未知'}")
            if job.salary_min and job.salary_max:
                print(f"    薪资: {job.salary_min//1000}k - {job.salary_max//1000}k")
            elif job.salary_raw:
                print(f"    薪资: {job.salary_raw}")
            print(f"    抓取: {job.scraped_at}")
            print(f"    链接: {job.url}")
        
        return jobs
    finally:
        db.close()


def test_data_quality():
    """测试 6: 数据质量分析"""
    print("=" * 60)
    print("测试 6: 数据质量分析")
    print("=" * 60)
    
    db = SessionLocal()
    try:
        jobs = db.query(Job).filter_by(source='guopin').all()
        
        if not jobs:
            print("\n❌ 数据库中没有国聘职位")
            return
        
        print(f"\n分析 {len(jobs)} 个职位...")
        print("\n" + "=" * 60)
        print("数据完整性")
        print("=" * 60)
        
        # 必填字段
        missing_title = sum(1 for j in jobs if not j.title)
        missing_company = sum(1 for j in jobs if not j.company or j.company == "未知公司")
        missing_url = sum(1 for j in jobs if not j.url)
        missing_source_id = sum(1 for j in jobs if not j.source_id)
        
        print(f"\n必填字段:")
        print(f"  标题缺失: {missing_title}/{len(jobs)}")
        print(f"  公司缺失: {missing_company}/{len(jobs)}")
        print(f"  链接缺失: {missing_url}/{len(jobs)}")
        print(f"  来源ID缺失: {missing_source_id}/{len(jobs)}")
        
        # 可选字段
        has_city = sum(1 for j in jobs if j.city)
        has_salary = sum(1 for j in jobs if j.salary_min and j.salary_max)
        has_desc = sum(1 for j in jobs if j.description and len(j.description) > 100)
        has_education = sum(1 for j in jobs if j.education_required)
        has_experience = sum(1 for j in jobs if j.experience_required)
        
        print(f"\n可选字段覆盖率:")
        print(f"  城市: {has_city}/{len(jobs)} ({has_city*100//len(jobs)}%)")
        print(f"  薪资: {has_salary}/{len(jobs)} ({has_salary*100//len(jobs)}%)")
        print(f"  完整描述: {has_desc}/{len(jobs)} ({has_desc*100//len(jobs)}%)")
        print(f"  学历要求: {has_education}/{len(jobs)} ({has_education*100//len(jobs)}%)")
        print(f"  经验要求: {has_experience}/{len(jobs)} ({has_experience*100//len(jobs)}%)")
        
        # 统计分析
        print(f"\n" + "=" * 60)
        print("统计分析")
        print("=" * 60)
        
        # 城市分布
        cities = [j.city for j in jobs if j.city]
        if cities:
            city_counts = Counter(cities)
            print(f"\n热门城市:")
            for city, count in city_counts.most_common(10):
                print(f"  {city}: {count} 个")
        
        # 公司分布
        companies = [j.company for j in jobs if j.company and j.company != "未知公司"]
        if companies:
            company_counts = Counter(companies)
            print(f"\n活跃公司:")
            for company, count in company_counts.most_common(10):
                print(f"  {company}: {count} 个")
        
        # 薪资统计
        salaries = [(j.salary_min, j.salary_max) for j in jobs if j.salary_min and j.salary_max]
        if salaries:
            avg_min = sum(s[0] for s in salaries) / len(salaries)
            avg_max = sum(s[1] for s in salaries) / len(salaries)
            print(f"\n薪资统计:")
            print(f"  平均薪资: {avg_min/1000:.0f}k - {avg_max/1000:.0f}k")
            print(f"  样本数: {len(salaries)}")
        
    finally:
        db.close()


def test_single_url():
    """测试 7: 测试单个 URL 的详情解析"""
    print("=" * 60)
    print("测试 7: 单个 URL 详情解析")
    print("=" * 60)
    print("输入国聘职位 URL 测试详情解析效果\n")
    
    async def run():
        scraper = GuoPinScraper()
        
        # 默认测试 URL
        default_url = "https://www.iguopin.com/job/detail?id=184272752172074114"
        
        url_input = input(f"请输入国聘职位 URL [默认: {default_url}]: ").strip()
        url = url_input if url_input else default_url
        
        print(f"\n🔍 详情解析: {url}")
        print("-" * 60)
        
        try:
            job = await scraper.fetch_job_detail(url)
            
            if job:
                print(f"\n{'='*60}")
                print(f"✅ 解析成功!")
                print(f"{'='*60}")
                
                print(f"\n  [基本信息]")
                print(f"    岗位名称: {job.title}")
                print(f"    公司名称: {job.company}")
                print(f"    来源: {job.source}")
                print(f"    来源ID: {job.source_id}")
                print(f"    链接: {job.url}")
                
                print(f"\n  [地点]")
                print(f"    城市: {job.city or '未知'}")
                
                print(f"\n  [薪资]")
                if job.salary_min and job.salary_max:
                    print(f"    薪资范围: {job.salary_min:,} - {job.salary_max:,}")
                else:
                    print(f"    薪资范围: 未知")
                print(f"    薪资原文: {job.salary_raw or '面议'}")
                
                print(f"\n  [要求]")
                print(f"    经验要求: {job.experience_required or '不限'}")
                print(f"    学历要求: {job.education_required or '不限'}")
                
                print(f"\n  [标签/技能]")
                print(f"    技能: {job.skills if job.skills else []}")
                
                print(f"\n  [完整描述]")
                if job.description:
                    desc_len = len(job.description)
                    print(f"    描述长度: {desc_len} 字")
                    print(f"\n    --- 完整内容 ---")
                    paragraphs = job.description.split('\n')
                    for para in paragraphs[:30]:
                        if para.strip():
                            print(f"    {para.strip()}")
                    if len(paragraphs) > 30:
                        print(f"\n    ... 还有 {len(paragraphs) - 30} 行 ...")
                else:
                    print(f"    无描述")
                
                return job
            else:
                print(f"\n❌ 解析失败")
                return None
            
        finally:
            await scraper.close()
    
    return asyncio.run(run())


def main():
    """主菜单"""
    print("\n" + "=" * 60)
    print("国聘网 Playwright 爬虫测试工具")
    print("=" * 60)
    print("""
选择要运行的测试:

  1. 测试国聘列表解析（不入库）
  2. 小规模深度抓取测试（含详情页）✨
  3. 测试保存到数据库（小规模）
  
  ───────────────────────────────
  4. 📦 批量抓取国聘数据 ⚠️
  5. 📊 查询数据库中的国聘职位
  6. 🔍 数据质量分析
  
  ───────────────────────────────
  7. 🔗 测试单个 URL 详情解析 ✨
  
  0. 退出
""")
    
    while True:
        try:
            choice = input("请选择 [0-7]: ").strip()
            
            if choice == "0":
                print("退出")
                break
            elif choice == "1":
                test_guopin_scraper()
            elif choice == "2":
                test_small_scale_scrape()
            elif choice == "3":
                confirm = input("这会写入数据库，确认? [y/N]: ").strip().lower()
                if confirm == 'y':
                    test_save_to_db()
                else:
                    print("已取消")
            elif choice == "4":
                print("\n⚠️  注意: 这将批量抓取国聘网数据")
                print("   数据将自动保存到数据库\n")
                confirm = input("确认开始? [y/N]: ").strip().lower()
                if confirm == 'y':
                    test_batch_scrape()
                else:
                    print("已取消")
            elif choice == "5":
                test_query_jobs()
            elif choice == "6":
                test_data_quality()
            elif choice == "7":
                test_single_url()
            else:
                print("无效选择")
            
            print("\n")
        except KeyboardInterrupt:
            print("\n退出")
            break
        except Exception as e:
            print(f"\n❌ 错误: {e}")
            import traceback
            traceback.print_exc()


if __name__ == "__main__":
    # 如果有命令行参数，直接运行对应测试
    if len(sys.argv) > 1:
        arg = sys.argv[1]
        if arg == "1" or arg == "scrape":
            test_guopin_scraper()
        elif arg == "2" or arg == "small":
            test_small_scale_scrape()
        elif arg == "3" or arg == "save":
            test_save_to_db()
        elif arg == "4" or arg == "batch":
            test_batch_scrape()
        elif arg == "5" or arg == "query":
            test_query_jobs()
        elif arg == "6" or arg == "quality":
            test_data_quality()
        elif arg == "7" or arg == "url":
            test_single_url()
        else:
            print(f"未知参数: {arg}")
            print("可用: 1/scrape, 2/small, 3/save, 4/batch, 5/query, 6/quality, 7/url")
    else:
        main()
