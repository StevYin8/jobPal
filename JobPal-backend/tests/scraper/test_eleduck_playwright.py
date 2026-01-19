#!/usr/bin/env python3
"""
测试电鸭 Playwright 爬虫

运行方式:
    python tests/scraper/test_eleduck_playwright.py
    
或使用菜单选择测试项目
"""
import asyncio
import sys
import os
from pathlib import Path
from datetime import datetime, timedelta
from collections import Counter
import re

# 添加项目路径
sys.path.insert(0, str(Path(__file__).parent.parent.parent))

from app.services.scraper.sources.eleduck_playwright import EleduckPlaywrightScraper


def test_eleduck_scraper():
    """测试 1: 电鸭爬虫抓取（不入库）"""
    print("=" * 60)
    print("测试 1: 电鸭爬虫抓取")
    print("=" * 60)
    
    async def run():
        scraper = EleduckPlaywrightScraper(headless=True)
        
        try:
            scrolls_str = input("滚动次数 [1-10, 默认3]: ").strip()
            scrolls = int(scrolls_str) if scrolls_str else 3
            scrolls = min(max(1, scrolls), 10)
        except:
            scrolls = 3
        
        print(f"\n正在抓取电鸭职位（滚动 {scrolls} 次）...")
        print("-" * 40)
        
        try:
            jobs = await scraper.fetch_job_list(page=scrolls)
            print(f"✓ 找到 {len(jobs)} 个职位\n")
            
            if jobs:
                print(f"共 {len(jobs)} 个职位：")
                for i, job in enumerate(jobs[:10], 1):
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
                    print(f"  [工作类型]")
                    remote_display = job.remote_type if job.remote_type else ('是' if job.is_remote else '否')
                    print(f"    远程工作: {remote_display}")
                    print(f"  [标签/技能]")
                    print(f"    技能: {job.skills[:5] if job.skills else []}")
                    print(f"  [发布信息]")
                    print(f"    发布时间: {job.pub_date}")
                    if job.description:
                        print(f"  [描述预览]")
                        desc_preview = (job.description[:150] or '').replace('\n', ' ')
                        print(f"    {desc_preview}...")
                
                if len(jobs) > 10:
                    print(f"\n... 还有 {len(jobs) - 10} 个职位")
        
        finally:
            await scraper.close()
        
        return jobs
    
    return asyncio.run(run())


def test_small_scale_scrape():
    """测试 2: 小规模抓取测试（深度解析，详细输出）"""
    print("=" * 60)
    print("测试 2: 小规模抓取测试（深度解析）")
    print("=" * 60)
    print("用于检查解析是否正确（会进入详情页提取完整信息）\n")
    
    async def run():
        scraper = EleduckPlaywrightScraper(headless=True)
        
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
                jobs = await scraper.fetch_job_list(
                    page=page_num,
                    fetch_detail=True  # 开启深度解析
                )
                all_jobs.extend(jobs)
                print(f"  ✓ 第 {page_num} 页获取 {len(jobs)} 个职位")
            
            print(f"\n✅ 总共找到 {len(all_jobs)} 个职位")
            print("\n" + "=" * 60)
            print("详细数据检查")
            print("=" * 60)
            
            # 显示所有职位的详细信息
            for i, job in enumerate(all_jobs, 1):
                print(f"\n【职位 {i}】")
                print(f"  标题: {job.title}")
                print(f"  公司: {job.company}")
                print(f"  城市: {job.city or '未知'}")
                print(f"  薪资: {job.salary_raw or '未提供'}")
                if job.salary_min and job.salary_max:
                    print(f"  薪资范围: {job.salary_min:,} - {job.salary_max:,} 元/月")
                print(f"  远程: {'是' if job.is_remote else '否'}")
                print(f"  技能: {', '.join(job.skills[:5]) if job.skills else '无'}")
                print(f"  发布时间: {job.pub_date}")
                
                # 联系方式
                if job.contact_info:
                    print(f"  联系方式: {job.contact_info}")
                if job.company_website:
                    print(f"  公司网站: {job.company_website}")
                if job.application_link:
                    print(f"  申请链接: {job.application_link}")
                
                print(f"  链接: {job.url}")
                if job.description:
                    desc_len = len(job.description)
                    desc_preview = job.description[:150].replace('\n', ' ')
                    print(f"  描述({desc_len}字): {desc_preview}...")
            
            # 数据质量统计
            print(f"\n" + "=" * 60)
            print("数据质量统计")
            print("=" * 60)
            
            has_company = sum(1 for j in all_jobs if j.company and j.company != "未知公司")
            has_city = sum(1 for j in all_jobs if j.city)
            has_salary = sum(1 for j in all_jobs if j.salary_min and j.salary_max)
            has_skills = sum(1 for j in all_jobs if j.skills)
            has_desc = sum(1 for j in all_jobs if j.description and len(j.description) > 200)
            has_contact = sum(1 for j in all_jobs if j.contact_info)
            has_website = sum(1 for j in all_jobs if j.company_website)
            
            total = max(len(all_jobs), 1)
            print(f"  公司名: {has_company}/{len(all_jobs)} ({has_company*100//total}%)")
            print(f"  城市: {has_city}/{len(all_jobs)} ({has_city*100//total}%)")
            print(f"  薪资: {has_salary}/{len(all_jobs)} ({has_salary*100//total}%)")
            print(f"  技能: {has_skills}/{len(all_jobs)} ({has_skills*100//total}%)")
            print(f"  完整描述(>200字): {has_desc}/{len(all_jobs)} ({has_desc*100//total}%)")
            print(f"  联系方式: {has_contact}/{len(all_jobs)} ({has_contact*100//total}%)")
            print(f"  公司网站: {has_website}/{len(all_jobs)} ({has_website*100//total}%)")
            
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
        scraper = EleduckPlaywrightScraper(headless=True)
        
        try:
            scrolls_str = input("滚动次数 [1-5, 默认2]: ").strip()
            scrolls = int(scrolls_str) if scrolls_str else 2
            scrolls = min(max(1, scrolls), 5)
        except:
            scrolls = 2
        
        print(f"\n开始抓取 {scrolls} 次滚动...")
        
        try:
            jobs = await scraper.fetch_job_list(page=scrolls)
            
            print(f"\n✅ 找到 {len(jobs)} 个职位")
            
            if not jobs:
                print("⚠️  没有数据，跳过保存测试")
                return []
            
            print("\n💾 保存到数据库...")
            
            from app.database import SessionLocal
            from app.models.job_listing import JobListing
            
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
                                salary_raw=job.salary_raw,
                                description=job.description,
                                is_remote=job.is_remote,
                                remote_type=job.remote_type,
                                pub_date=job.pub_date or datetime.now(),
                            )
                            db.add(db_job)
                            new_count += 1
                            print(f"  ✓ 新增: {job.title[:40]}...")
                        else:
                            duplicate_count += 1
                            print(f"  ⏭️  跳过: {job.title[:40]}... (已存在)")
                    
                    except Exception as e:
                        print(f"  ⚠️  保存失败: {e}")
                        error_count += 1
                
                db.commit()
                
                print(f"\n{'='*60}")
                print(f"✅ 保存完成！")
                print(f"{'='*60}")
                print(f"  新增: {new_count} 个")
                print(f"  跳过: {duplicate_count} 个（已存在）")
                if error_count > 0:
                    print(f"  错误: {error_count} 个")
                
                # 验证数据库
                total = db.query(JobListing).filter_by(source='eleduck').count()
                print(f"\n  数据库总数: {total} 个电鸭职位")
                
                return jobs
            
            finally:
                db.close()
        
        finally:
            await scraper.close()
    
    return asyncio.run(run())



def test_scrape_3_months():
    """测试 4: 抓取最近 3 个月的电鸭数据并存入数据库"""
    print("=" * 60)
    print("🗓️  抓取最近 3 个月电鸭数据")
    print("=" * 60)
    
    async def run():
        scraper = EleduckPlaywrightScraper(headless=True)
        
        # 统计信息
        stats = {
            "total_fetched": 0,
            "with_desc": 0,
            "with_salary": 0,
            "remote_jobs": 0,
            "cities": set(),
            "companies": set(),
            "saved": 0,
            "duplicates": 0,
        }
        
        print(f"\n📅 时间范围: 最近 90 天（3 个月）")
        print(f"📄 预计滚动: 50+ 次")
        print(f"💾 自动保存到数据库")
        print("-" * 60)
        
        from app.database import SessionLocal
        from app.models.job_listing import JobListing
        
        db = SessionLocal()
        cutoff_date = datetime.now() - timedelta(days=90)
        
        try:
            print("开始爬取...\n")
            start_time = datetime.now()
            
            # 分批抓取，每次滚动10次
            all_jobs = []
            max_scrolls = 100  # 最多滚动100次
            batch_size = 10
            
            for batch_start in range(0, max_scrolls, batch_size):
                print(f"\n📦 批次 {batch_start//batch_size + 1}: 滚动 {batch_start+1}-{min(batch_start+batch_size, max_scrolls)}")
                
                try:
                    jobs = await scraper.fetch_job_list(page=batch_size)
                    
                    if not jobs:
                        print("  ⚠️  没有更多数据")
                        break
                    
                    # 过滤旧数据
                    new_jobs = []
                    for job in jobs:
                        if job.pub_date and job.pub_date < cutoff_date:
                            print(f"  ⏹️  到达时间限制: {job.pub_date}")
                            break
                        new_jobs.append(job)
                    
                    if not new_jobs:
                        print("  ⏹️  所有数据都超过3个月")
                        break
                    
                    # 保存到数据库
                    for job in new_jobs:
                        stats["total_fetched"] += 1
                        
                        # 统计
                        if job.description and len(job.description) > 50:
                            stats["with_desc"] += 1
                        if job.salary_min or job.salary_max:
                            stats["with_salary"] += 1
                        if job.is_remote or job.remote_type:
                            stats["remote_jobs"] += 1
                        if job.city:
                            stats["cities"].add(job.city)
                        if job.company and job.company != "未知公司":
                            stats["companies"].add(job.company)
                        
                        # 保存
                        try:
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
                                    salary_raw=job.salary_raw,
                                    description=job.description,
                                    is_remote=job.is_remote,
                                    remote_type=job.remote_type,
                                    pub_date=job.pub_date or datetime.now(),
                                )
                                db.add(db_job)
                                stats["saved"] += 1
                                
                                status = "📝" if job.description and len(job.description) > 50 else "⚠️"
                                remote_tag = "🏠" if (job.is_remote or job.remote_type) else ""
                                salary_info = f"💰{job.salary_raw}" if job.salary_raw else ""
                                
                                print(f"  {status} [{stats['total_fetched']}] {job.title[:40]}...")
                                print(f"       公司: {job.company or '未知'} | 城市: {job.city or '未知'} {remote_tag} {salary_info}")
                            else:
                                stats["duplicates"] += 1
                        
                        except Exception as e:
                            print(f"  ❌ 保存失败: {e}")
                    
                    # 每批次提交一次
                    db.commit()
                    print(f"  ✅ 批次完成: 保存 {len(new_jobs)} 个职位")
                    
                    all_jobs.extend(new_jobs)
                    
                    # 如果这批数据少于预期，可能已经到底了
                    if len(jobs) < batch_size * 15:  # 每次滚动预期15个职位
                        print("  ⏹️  数据量减少，可能已到底")
                        break
                
                except Exception as e:
                    print(f"  ❌ 批次错误: {e}")
                    break
                
                # 休息一下
                await asyncio.sleep(3)
            
            end_time = datetime.now()
            duration = (end_time - start_time).total_seconds()
            
            print(f"\n{'='*60}")
            print(f"✅ 爬取完成！")
            print(f"{'='*60}")
            print(f"\n📊 统计信息:")
            print(f"  - 总职位数: {stats['total_fetched']}")
            print(f"  - 保存到数据库: {stats['saved']}")
            print(f"  - 跳过重复: {stats['duplicates']}")
            print(f"  - 含完整描述: {stats['with_desc']} ({stats['with_desc']*100//max(stats['total_fetched'],1)}%)")
            print(f"  - 含薪资信息: {stats['with_salary']} ({stats['with_salary']*100//max(stats['total_fetched'],1)}%)")
            print(f"  - 远程职位: {stats['remote_jobs']}")
            print(f"  - 涉及公司: {len(stats['companies'])} 家")
            print(f"  - 覆盖城市: {len(stats['cities'])} 个")
            print(f"  - 耗时: {duration:.1f} 秒 ({duration/60:.1f} 分钟)")
            
            if stats['cities']:
                print(f"\n🏙️  城市分布: {', '.join(list(stats['cities'])[:15])}...")
            
            return all_jobs
        
        finally:
            db.close()
            await scraper.close()
    
    return asyncio.run(run())


def test_query_jobs():
    """测试 5: 从数据库查询电鸭职位"""
    print("=" * 60)
    print("测试 5: 查询数据库中的电鸭职位")
    print("=" * 60)
    
    from app.database import SessionLocal
    from app.models.job_listing import JobListing
    
    db = SessionLocal()
    try:
        # 统计
        total = db.query(JobListing).filter_by(source='eleduck').count()
        recent = db.query(JobListing).filter(
            JobListing.source == 'eleduck',
            JobListing.pub_date >= datetime.now() - timedelta(days=30)
        ).count()
        
        print(f"\n数据库统计:")
        print(f"  总职位数: {total}")
        print(f"  最近30天: {recent}")
        
        # 查询最新10个职位
        print("\n" + "-" * 40)
        print("最新10个职位:")
        
        jobs = db.query(JobListing).filter_by(source='eleduck').order_by(
            JobListing.pub_date.desc()
        ).limit(10).all()
        
        for i, job in enumerate(jobs, 1):
            print(f"\n【{i}】{job.title}")
            print(f"    公司: {job.company}")
            print(f"    城市: {job.city or '未知'}")
            if job.salary_min and job.salary_max:
                print(f"    薪资: {job.salary_min//1000}k - {job.salary_max//1000}k")
            print(f"    发布: {job.pub_date}")
            print(f"    链接: {job.url}")
        
        return jobs
    finally:
        db.close()


def test_data_quality():
    """测试 6: 数据质量分析"""
    print("=" * 60)
    print("测试 6: 数据质量分析")
    print("=" * 60)
    
    from app.database import SessionLocal
    from app.models.job_listing import JobListing
    
    db = SessionLocal()
    try:
        jobs = db.query(JobListing).filter_by(source='eleduck').all()
        
        if not jobs:
            print("\n❌ 数据库中没有电鸭职位")
            return
        
        print(f"\n分析 {len(jobs)} 个职位...")
        print("\n" + "=" * 60)
        print("数据完整性")
        print("=" * 60)
        
        # 必填字段
        missing_title = sum(1 for j in jobs if not j.title)
        missing_company = sum(1 for j in jobs if not j.company or j.company == "未知公司")
        missing_url = sum(1 for j in jobs if not j.url)
        
        print(f"\n必填字段:")
        print(f"  标题缺失: {missing_title}/{len(jobs)}")
        print(f"  公司缺失: {missing_company}/{len(jobs)}")
        print(f"  链接缺失: {missing_url}/{len(jobs)}")
        
        # 可选字段
        has_city = sum(1 for j in jobs if j.city)
        has_salary = sum(1 for j in jobs if j.salary_min and j.salary_max)
        has_desc = sum(1 for j in jobs if j.description and len(j.description) > 50)
        has_remote = sum(1 for j in jobs if j.is_remote or j.remote_type)
        
        print(f"\n可选字段覆盖率:")
        print(f"  城市: {has_city}/{len(jobs)} ({has_city*100//len(jobs)}%)")
        print(f"  薪资: {has_salary}/{len(jobs)} ({has_salary*100//len(jobs)}%)")
        print(f"  完整描述: {has_desc}/{len(jobs)} ({has_desc*100//len(jobs)}%)")
        print(f"  远程职位: {has_remote}/{len(jobs)} ({has_remote*100//len(jobs)}%)")
        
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



def test_parse_jd():
    """测试 7: JD 解析功能"""
    print("=" * 60)
    print("测试 7: JD 解析功能")
    print("=" * 60)
    
    from app.database import SessionLocal
    from app.models.job_listing import JobListing
    from app.services.jd_parser import get_jd_parser
    
    db = SessionLocal()
    try:
        # 查找一个有 description 但没有解析过的职位
        job = db.query(JobListing).filter(
            JobListing.source == 'eleduck',
            JobListing.description.isnot(None),
            JobListing.company_intro.is_(None)
        ).first()
        
        if not job:
            print("\n❌ 数据库中没有找到未解析的电鸭职位")
            print("提示: 先运行选项 3 或 4 爬取一些职位")
            return None
        
        print(f"\n找到职位: {job.title}")
        print(f"公司: {job.company}")
        print(f"JD 长度: {len(job.description)} 字符")
        
        print("\n原始 JD 预览:")
        print("-" * 60)
        print(job.description[:300] + "..." if len(job.description) > 300 else job.description)
        print("-" * 60)
        
        # 解析 JD
        print("\n开始解析...")
        parser = get_jd_parser()
        result = parser.parse_jd(job.description, title=job.title)
        
        print("\n解析结果:")
        print("=" * 60)
        
        if result["parse_success"]:
            print("\n✅ 解析成功")
            
            # 询问是否保存
            save = input("\n是否保存解析结果到数据库? [y/N]: ").strip().lower()
            if save == 'y':
                job.company_intro = result["company_intro"]
                job.job_requirements = result["job_requirements"]
                job.job_responsibilities = result["job_responsibilities"]
                db.commit()
                print("✅ 已保存到数据库")
            else:
                print("未保存")
        else:
            print("\n❌ 解析失败")
        
        if result["company_intro"]:
            print("\n【公司简介】")
            print("-" * 60)
            print(result["company_intro"])
        
        if result["job_requirements"]:
            print("\n【任职要求】")
            print("-" * 60)
            print(result["job_requirements"])
        
        if result["job_responsibilities"]:
            print("\n【岗位职责】")
            print("-" * 60)
            print(result["job_responsibilities"])
        
        print("\n" + "=" * 60)
        return result
        
    finally:
        db.close()


def test_batch_parse_jds():
    """测试 8: 批量解析数据库中的 JD"""
    print("=" * 60)
    print("测试 8: 批量解析电鸭 JD")
    print("=" * 60)
    
    from app.database import SessionLocal
    from app.models.job_listing import JobListing
    from app.services.jd_parser import get_jd_parser
    
    db = SessionLocal()
    try:
        # 查找未解析的职位
        jobs = db.query(JobListing).filter(
            JobListing.source == 'eleduck',
            JobListing.description.isnot(None),
            JobListing.company_intro.is_(None)
        ).limit(50).all()
        
        if not jobs:
            print("\n❌ 数据库中没有找到未解析的电鸭职位")
            return []
        
        print(f"\n找到 {len(jobs)} 个未解析的职位")
        
        confirm = input(f"是否开始批量解析? [y/N]: ").strip().lower()
        if confirm != 'y':
            print("已取消")
            return []
        
        parser = get_jd_parser()
        success_count = 0
        failed_count = 0
        
        for i, job in enumerate(jobs, 1):
            print(f"\n[{i}/{len(jobs)}] 解析: {job.title[:40]}...")
            
            result = parser.parse_jd(job.description, title=job.title)
            
            if result["parse_success"]:
                print(f"  ✅ 解析成功")
                success_count += 1
                
                # 保存结果
                job.company_intro = result["company_intro"]
                job.job_requirements = result["job_requirements"]
                job.job_responsibilities = result["job_responsibilities"]
                
                # 显示简短预览
                if result["company_intro"]:
                    preview = result["company_intro"][:50].replace('\n', ' ')
                    print(f"  📝 公司简介: {preview}...")
            else:
                print(f"  ❌ 解析失败")
                failed_count += 1
        
        # 提交所有更改
        db.commit()
        
        print(f"\n{'='*60}")
        print(f"批量解析完成")
        print(f"  成功: {success_count}")
        print(f"  失败: {failed_count}")
        print(f"{'='*60}")
        
        return jobs
        
    finally:
        db.close()


def main():
    """主菜单"""
    print("\n" + "=" * 60)
    print("电鸭 Playwright 爬虫测试工具")
    print("=" * 60)
    print("""
选择要运行的测试:

  1. 测试电鸭列表解析（浅层，快速）
  2. 小规模深度解析测试（1-3页，提取完整JD）✨
  3. 测试保存到数据库（小规模）
  
  ───────────────────────────────
  4. 🗓️  抓取最近 3 个月电鸭数据 ⚠️
  5. 📊 查询数据库中的电鸭职位
  6. 🔍 数据质量分析
  
  ───────────────────────────────
  7. 🤖 测试 JD 解析功能
  8. 📦 批量解析数据库中的 JD
  
  0. 退出
""")
    
    while True:
        try:
            choice = input("请选择 [0-8]: ").strip()
            
            if choice == "0":
                print("退出")
                break
            elif choice == "1":
                test_eleduck_scraper()
            elif choice == "2":
                test_small_scale_scrape()
            elif choice == "3":
                confirm = input("这会写入数据库，确认? [y/N]: ").strip().lower()
                if confirm == 'y':
                    test_save_to_db()
                else:
                    print("已取消")
            elif choice == "4":
                print("\n⚠️  注意: 这将爬取最近 3 个月的所有电鸭数据")
                print("   预计耗时: 30-60 分钟（取决于网络和数据量）")
                print("   数据将自动保存到数据库\n")
                confirm = input("确认开始? [y/N]: ").strip().lower()
                if confirm == 'y':
                    test_scrape_3_months()
                else:
                    print("已取消")
            elif choice == "5":
                test_query_jobs()
            elif choice == "6":
                test_data_quality()
            elif choice == "7":
                test_parse_jd()
            elif choice == "8":
                test_batch_parse_jds()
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
            test_eleduck_scraper()
        elif arg == "2" or arg == "small":
            test_small_scale_scrape()
        elif arg == "3" or arg == "save":
            test_save_to_db()
        elif arg == "4" or arg == "3months":
            test_scrape_3_months()
        elif arg == "5" or arg == "query":
            test_query_jobs()
        elif arg == "6" or arg == "quality":
            test_data_quality()
        elif arg == "7" or arg == "jd":
            test_parse_jd()
        elif arg == "8" or arg == "batch":
            test_batch_parse_jds()
        else:
            print(f"未知参数: {arg}")
            print("可用: 1/scrape, 2/small, 3/save, 4/3months, 5/query, 6/quality, 7/jd, 8/batch")
    else:
        main()
