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
        
        try:
            all_jobs = []
            total_skipped = 0
            
            for page in range(1, max_pages + 1):
                print(f"\n  正在抓取第 {page}/{max_pages} 页...")
                jobs = await scraper.fetch_job_list(page=page, page_size=20)
                print(f"    第 {page} 页找到 {len(jobs)} 个职位")
                
                # 检查数据库，过滤已存在的职位
                job_urls = [job.url for job in jobs]
                existing_urls = await scraper.check_existing_jobs(job_urls)
                new_jobs = [job for job in jobs if job.url not in existing_urls]
                
                skipped = len(existing_urls)
                total_skipped += skipped
                
                if skipped > 0:
                    print(f"    ⏭️  跳过 {skipped} 个已存在的职位")
                
                if not new_jobs:
                    print(f"    ℹ️  本页没有新职位，继续下一页")
                    if page < max_pages:
                        await asyncio.sleep(2)
                    continue
                
                # 抓取详情（只抓取新职位）
                print(f"    正在获取 {len(new_jobs)} 个新职位的详情...")
                for i, job in enumerate(new_jobs, 1):
                    print(f"      [{i}/{len(new_jobs)}] {job.title[:30]}...")
                    detail = await scraper.fetch_job_detail(job.url)
                    if detail:
                        all_jobs.append(detail)
                    await asyncio.sleep(1)
                
                if page < max_pages:
                    await asyncio.sleep(2)
            
            print(f"\n✅ 抓取完成")
            print(f"  - 总共跳过: {total_skipped} 个已存在的职位")
            print(f"  - 新抓取: {len(all_jobs)} 个职位")
            
            if not all_jobs:
                print("⚠️  没有新数据，跳过保存")
                return []
            
            print("\n💾 保存到数据库 (使用 GuoPinScraper.save_jobs_to_db)...")
            
            # 使用爬虫自带的批量保存逻辑（支持SSH隧道 + 重试）
            saved_count = await scraper.save_jobs_to_db(all_jobs)
            duplicate_count = max(len(all_jobs) - saved_count, 0)
            
            print(f"\n{'='*60}")
            print(f"✅ 保存完成！")
            print(f"{'='*60}")
            print(f"  提前跳过: {total_skipped} 个")
            print(f"  保存成功: {saved_count} 个")
            print(f"  保存失败: {duplicate_count} 个")
            
            # 验证数据库（只做一次简单查询，避免长连接问题）
            db = SessionLocal()
            try:
                total = db.query(Job).filter_by(source='guopin').count()
                print(f"\n  数据库总数: {total} 个国聘职位")
            finally:
                db.close()
            
            return all_jobs
        
        finally:
            await scraper.close()
    
    return asyncio.run(run())
    
def test_batch_scrape():
    """测试 4: 批量抓取国聘网数据（大规模）- 旧方法"""
    print("=" * 60)
    print("测试 4: 批量抓取国聘网数据（旧方法）")
    print("=" * 60)
    print("⚠️  注意：这是旧的批量抓取方法，会先全部抓取再检查重复")
    print("推荐使用测试8的优化方法")
    print()
    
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
        print(f"💾 数据将自动保存到数据库（每 {batch_size} 个职位调用一次 save_jobs_to_db）")
        print("-" * 60)
        
        stats = {
            "total_fetched": 0,
            "saved": 0,
            "duplicates": 0,
            "failed": 0,
        }
        
        pending_jobs: List[JobItem] = []
        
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
                    
                    # 抓取详情并累积到待保存列表
                    for i, job in enumerate(jobs, 1):
                        try:
                            print(f"    [{i}/{len(jobs)}] {job.title[:30]}...")
                            detail = await scraper.fetch_job_detail(job.url)
                            
                            if detail:
                                pending_jobs.append(detail)
                            else:
                                stats["failed"] += 1
                            
                            # 到达 batch_size 时调用保存函数
                            if len(pending_jobs) >= batch_size:
                                batch_saved = await scraper.save_jobs_to_db(pending_jobs)
                                stats["saved"] += batch_saved
                                stats["duplicates"] += max(len(pending_jobs) - batch_saved, 0)
                                print(f"      💾 已落库 {len(pending_jobs)} 个（本批新增 {batch_saved}，总计 {stats['saved']}）")
                                pending_jobs = []
                            
                            await asyncio.sleep(1)
                            
                        except Exception as e:
                            print(f"      ✗ 错误: {e}")
                            stats["failed"] += 1
                    
                    print(f"  ✅ 第 {page} 页完成: 当前总新增 {stats['saved']} 个")
                    
                except Exception as e:
                    print(f"  ❌ 第 {page} 页错误: {e}")
                
                # 休息一下
                await asyncio.sleep(2)
            
            # 最后保存剩余的 pending_jobs
            if pending_jobs:
                batch_saved = await scraper.save_jobs_to_db(pending_jobs)
                stats["saved"] += batch_saved
                stats["duplicates"] += max(len(pending_jobs) - batch_saved, 0)
                print(f"\n💾 最终落库 {len(pending_jobs)} 个（本批新增 {batch_saved}，总计 {stats['saved']}）")
            
            print(f"\n{'='*60}")
            print(f"✅ 批量抓取完成！")
            print(f"{'='*60}")
            print(f"\n📊 统计信息:")
            print(f"  - 总职位数: {stats['total_fetched']}")
            print(f"  - 保存到数据库: {stats['saved']}")
            print(f"  - 估算跳过重复: {stats['duplicates']}")
            print(f"  - 失败: {stats['failed']}")
            print(f"  - 批量大小: 每 {batch_size} 个职位调用一次保存")
            
        finally:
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


def test_optimized_batch():
    """测试 8: 优化的批量抓取（提前过滤 + 批量处理）✨"""
    print("=" * 60)
    print("测试 8: 优化的批量抓取 ✨")
    print("=" * 60)
    print("新特性:")
    print("  ✅ 提前过滤：获取列表后立即检查数据库")
    print("  ✅ 批量处理：每批20个职位")
    print("  ✅ 减少浪费：避免重复抓取详情页")
    print()
    
    async def run():
        scraper = GuoPinScraper()
        
        try:
            pages_str = input("抓取页数 [1-10, 默认3]: ").strip()
            max_pages = int(pages_str) if pages_str else 3
            max_pages = min(max(1, max_pages), 10)
        except:
            max_pages = 3
        
        try:
            batch_str = input("批量大小 [10-50, 默认20]: ").strip()
            batch_size = int(batch_str) if batch_str else 20
            batch_size = min(max(10, batch_size), 50)
        except:
            batch_size = 20
        
        keyword = input("搜索关键词 [默认: Python]: ").strip() or "Python"
        
        print(f"\n开始优化批量抓取:")
        print(f"  关键词: {keyword}")
        print(f"  页数: {max_pages}")
        print(f"  批量大小: {batch_size}")
        print()
        
        try:
            stats = await scraper.fetch_and_save_jobs_batch(
                keyword=keyword,
                max_pages=max_pages,
                batch_size=batch_size
            )
            
            # 打印详细统计
            print("\n" + "=" * 60)
            print("抓取完成 - 详细统计")
            print("=" * 60)
            
            total_found = stats["total_found"]
            already_exists = stats["already_exists"]
            to_fetch = stats["to_fetch"]
            fetched = stats["fetched"]
            saved = stats["saved"]
            failed = stats["failed"]
            
            print(f"\n📊 职位统计:")
            print(f"  找到职位: {total_found}")
            print(f"  已存在: {already_exists} ({already_exists*100//max(total_found,1)}%)")
            print(f"  需要抓取: {to_fetch}")
            
            print(f"\n🔍 抓取统计:")
            print(f"  成功抓取: {fetched}")
            print(f"  失败: {failed}")
            if to_fetch > 0:
                print(f"  成功率: {fetched*100//to_fetch}%")
            
            print(f"\n💾 保存统计:")
            print(f"  成功保存: {saved}")
            if fetched > 0:
                print(f"  保存率: {saved*100//fetched}%")
            
            print(f"\n⚡ 性能优化:")
            print(f"  避免重复抓取: {already_exists} 个职位")
            print(f"  节省时间: 约 {already_exists * 2} 秒")
            print(f"  批量处理: {(to_fetch + batch_size - 1) // batch_size} 批次")
            
            print("\n" + "=" * 60)
            
        finally:
            await scraper.close()
    
    return asyncio.run(run())


def test_scrape_3months():
    """测试 9: 抓取近三个月数据 🗓️"""
    print("=" * 60)
    print("测试 9: 抓取近三个月数据 🗓️")
    print("=" * 60)
    print("功能说明:")
    print("  📅 只抓取近3个月内发布的职位")
    print("  ✅ 自动过滤旧数据")
    print("  ✅ 智能停止：连续多页无新数据时自动停止")
    print("  ✅ 适合初始化数据库")
    print()
    
    async def run():
        scraper = GuoPinScraper()
        
        try:
            # 获取用户输入
            keyword = input("搜索关键词 [默认: 空（全部职位）]: ").strip() or None
            
            try:
                max_pages_str = input("最大抓取页数 [1-100, 默认50]: ").strip()
                max_pages = int(max_pages_str) if max_pages_str else 50
                max_pages = min(max(1, max_pages), 100)
            except:
                max_pages = 50
            
            try:
                batch_str = input("批量大小 [10-50, 默认20]: ").strip()
                batch_size = int(batch_str) if batch_str else 20
                batch_size = min(max(10, batch_size), 50)
            except:
                batch_size = 20
            
            # 计算3个月前的日期
            three_months_ago = datetime.now() - timedelta(days=90)
            
            print(f"\n开始抓取近3个月数据:")
            print(f"  关键词: {keyword or '全部'}")
            print(f"  最大页数: {max_pages}")
            print(f"  批量大小: {batch_size}")
            print(f"  日期范围: {three_months_ago.strftime('%Y-%m-%d')} 至今")
            print()
            
            confirm = input("确认开始抓取? [y/N]: ").strip().lower()
            if confirm != 'y':
                print("已取消")
                return
            
            stats = {
                "total_found": 0,
                "already_exists": 0,
                "to_fetch": 0,
                "fetched": 0,
                "saved": 0,
                "failed": 0,
                "filtered_by_date": 0,  # 被日期过滤的数量
                "pages_processed": 0,
            }
            
            consecutive_empty_pages = 0  # 连续空页计数
            max_consecutive_empty = 5    # 连续5页无新数据则停止
            
            try:
                for page in range(1, max_pages + 1):
                    print(f"\n{'='*60}")
                    print(f"第 {page}/{max_pages} 页")
                    print(f"{'='*60}")
                    
                    # 1. 获取职位列表
                    jobs = await scraper.fetch_job_list(keyword=keyword, page=page, page_size=20)
                    
                    if not jobs:
                        print("没有更多职位，停止抓取")
                        break
                    
                    stats["total_found"] += len(jobs)
                    stats["pages_processed"] = page
                    print(f"找到 {len(jobs)} 个职位")
                    
                    # 2. 检查数据库，过滤已存在的职位
                    job_urls = [job.url for job in jobs]
                    existing_urls = await scraper.check_existing_jobs(job_urls)
                    
                    # 过滤出需要抓取详情的职位
                    new_jobs = [job for job in jobs if job.url not in existing_urls]
                    stats["already_exists"] += len(existing_urls)
                    
                    print(f"过滤后: {len(new_jobs)} 个新职位")
                    
                    if not new_jobs:
                        consecutive_empty_pages += 1
                        print(f"⚠️  本页没有新职位 (连续 {consecutive_empty_pages}/{max_consecutive_empty} 页)")
                        
                        if consecutive_empty_pages >= max_consecutive_empty:
                            print(f"\n🛑 连续 {max_consecutive_empty} 页无新数据，自动停止抓取")
                            break
                        
                        await asyncio.sleep(2)
                        continue
                    else:
                        consecutive_empty_pages = 0  # 重置计数
                    
                    # 3. 抓取详情并按日期过滤
                    print(f"\n开始抓取详情（将过滤3个月前的职位）...")
                    
                    valid_jobs = []  # 符合日期要求的职位
                    
                    for i in range(0, len(new_jobs), batch_size):
                        batch = new_jobs[i:i + batch_size]
                        batch_num = i // batch_size + 1
                        total_batches = (len(new_jobs) + batch_size - 1) // batch_size
                        
                        print(f"\n批次 {batch_num}/{total_batches}: 处理 {len(batch)} 个职位")
                        
                        for j, job in enumerate(batch, 1):
                            try:
                                print(f"  [{j}/{len(batch)}] {job.title[:40]}...")
                                detail = await scraper.fetch_job_detail(job.url)
                                
                                if detail:
                                    stats["fetched"] += 1
                                    
                                    # 检查发布日期
                                    if detail.pub_date:
                                        if detail.pub_date >= three_months_ago:
                                            valid_jobs.append(detail)
                                            print(f"    ✓ 有效 (发布于 {detail.pub_date.strftime('%Y-%m-%d')})")
                                        else:
                                            stats["filtered_by_date"] += 1
                                            print(f"    ⏭️  过滤 (发布于 {detail.pub_date.strftime('%Y-%m-%d')}，超过3个月)")
                                    else:
                                        # 没有日期信息，保守起见保留
                                        valid_jobs.append(detail)
                                        print(f"    ⚠️  无日期信息，保留")
                                else:
                                    stats["failed"] += 1
                                    print(f"    ✗ 获取详情失败")
                                
                                await asyncio.sleep(1)
                                
                            except Exception as e:
                                stats["failed"] += 1
                                logger.error(f"    ✗ 错误: {e}")
                        
                        # 保存符合条件的职位
                        if valid_jobs:
                            print(f"\n  💾 保存 {len(valid_jobs)} 个符合条件的职位到数据库...")
                            saved_count = await scraper.save_jobs_to_db(valid_jobs)
                            stats["saved"] += saved_count
                            print(f"  ✅ 成功保存 {saved_count} 个职位")
                            valid_jobs = []  # 清空已保存的
                    
                    stats["to_fetch"] += len(new_jobs)
                    
                    # 页面间延迟
                    if page < max_pages:
                        await asyncio.sleep(2)
                
                # 打印最终统计
                print(f"\n{'='*60}")
                print(f"抓取完成 - 详细统计")
                print(f"{'='*60}")
                print(f"\n📊 职位统计:")
                print(f"  处理页数: {stats['pages_processed']}")
                print(f"  找到职位: {stats['total_found']}")
                print(f"  已存在: {stats['already_exists']}")
                print(f"  需要抓取: {stats['to_fetch']}")
                
                print(f"\n🔍 抓取统计:")
                print(f"  成功抓取: {stats['fetched']}")
                print(f"  失败: {stats['failed']}")
                if stats['to_fetch'] > 0:
                    print(f"  成功率: {stats['fetched']*100//stats['to_fetch']}%")
                
                print(f"\n📅 日期过滤:")
                print(f"  被过滤（超过3个月）: {stats['filtered_by_date']}")
                print(f"  符合条件: {stats['fetched'] - stats['filtered_by_date']}")
                
                print(f"\n💾 保存统计:")
                print(f"  成功保存: {stats['saved']}")
                if stats['fetched'] > 0:
                    print(f"  保存率: {stats['saved']*100//stats['fetched']}%")
                
                print(f"\n⚡ 性能优化:")
                print(f"  避免重复抓取: {stats['already_exists']} 个职位")
                print(f"  节省时间: 约 {stats['already_exists'] * 2} 秒")
                
                print("\n" + "=" * 60)
                
            finally:
                await scraper.close()
                
        except KeyboardInterrupt:
            print("\n\n⚠️  用户中断，正在保存已抓取的数据...")
            await scraper.close()
        except Exception as e:
            print(f"\n❌ 错误: {e}")
            import traceback
            traceback.print_exc()
    
    return asyncio.run(run())


def main():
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
  4. 📦 批量抓取国聘数据（旧方法）⚠️
  5. 📊 查询数据库中的国聘职位
  6. 🔍 数据质量分析
  
  ───────────────────────────────
  7. 🔗 测试单个 URL 详情解析 ✨
  8. ⚡ 优化的批量抓取（推荐）✨✨
  9. 🗓️  抓取近三个月数据（初始化专用）✨✨✨
  
  0. 退出
""")
    
    while True:
        try:
            choice = input("请选择 [0-9]: ").strip()
            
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
                print("\n⚠️  注意: 这是旧的批量抓取方法")
                print("   推荐使用选项8的优化方法\n")
                confirm = input("确认使用旧方法? [y/N]: ").strip().lower()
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
            elif choice == "8":
                test_optimized_batch()
            elif choice == "9":
                test_scrape_3months()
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
        elif arg == "8" or arg == "optimized":
            test_optimized_batch()
        elif arg == "9" or arg == "3months":
            test_scrape_3months()
        else:
            print(f"未知参数: {arg}")
            print("可用: 1/scrape, 2/small, 3/save, 4/batch, 5/query, 6/quality, 7/url, 8/optimized, 9/3months")
    else:
        main()

