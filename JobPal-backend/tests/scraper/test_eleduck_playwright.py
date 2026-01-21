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

# ⚠️ 重要：在导入任何 app 模块之前，先设置环境变量确保 SSH 隧道配置生效
# 这必须在任何 get_settings() 调用之前执行
os.environ.setdefault('USE_SSH_TUNNEL', 'true')
os.environ.setdefault('SSH_HOST', '120.55.96.42')
os.environ.setdefault('SSH_PORT', '22')
os.environ.setdefault('SSH_USER', 'root')
os.environ.setdefault('SSH_PKEY', '/Users/stev/.ssh/github_actions_deploy')
os.environ.setdefault('SSH_PASSPHRASE', 'Stev970425@')
os.environ.setdefault('DB_URL', 'mysql+pymysql://stevyin8:Stev970425%40@rm-bp1dk0emp38whi3z39o.mysql.rds.aliyuncs.com:3306/jobpal-backend')

# 清除配置缓存（如果之前有其他代码加载过）
from app.config import get_settings
get_settings.cache_clear()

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
            
            # 显示所有职位的详细信息（对照 v2ex 格式）
            for i, job in enumerate(all_jobs, 1):
                print(f"\n{'='*60}")
                print(f"【{i}】{job.raw_title or job.title}")
                print(f"{'='*60}")
                
                # 基本信息
                print(f"  [基本信息]")
                print(f"    原标题: {job.raw_title or job.title}")
                print(f"    岗位名称: {job.title}")
                print(f"    公司名称: {job.company}")
                print(f"    来源: {job.source}")
                print(f"    来源ID: {job.source_id}")
                print(f"    链接: {job.url}")
                
                # 地点
                print(f"  [地点]")
                print(f"    城市: {job.city or '未知'}")
                if hasattr(job, 'cities') and job.cities:
                    print(f"    多城市: {job.cities}")
                print(f"    区域: {job.district or '未知'}")
                
                # 薪资
                print(f"  [薪资]")
                if job.salary_min and job.salary_max:
                    # 检查是否有 salary_period 属性
                    period = getattr(job, 'salary_period', None)
                    if period == 'annual':
                        print(f"    薪资范围: {job.salary_min:,} - {job.salary_max:,} 元/年 (年薪)")
                    elif period == 'hourly':
                        print(f"    薪资范围: {job.salary_min} - {job.salary_max} /时 (时薪)")
                    else:
                        print(f"    薪资范围: {job.salary_min:,} - {job.salary_max:,} 元/月")
                else:
                    print(f"    薪资范围: 未知")
                print(f"    薪资原文: {job.salary_raw or '面议'}")
                print(f"    薪资货币: {job.salary_currency if hasattr(job, 'salary_currency') else 'CNY'}")
                print(f"    年薪月数: {job.salary_months}")
                
                # 要求
                print(f"  [要求]")
                print(f"    经验要求: {job.experience_required or '不限'}")
                print(f"    学历要求: {job.education_required or '不限'}")
                print(f"    工作类型: {job.job_type}")
                remote_display = job.remote_type if job.remote_type else ('是' if job.is_remote else '否')
                print(f"    远程工作: {remote_display}")
                
                # 公司信息
                print(f"  [公司信息]")
                print(f"    公司规模: {job.company_size or '未知'}")
                print(f"    公司行业: {job.company_industry or '未知'}")
                print(f"    融资阶段: {job.company_stage or '未知'}")
                if hasattr(job, 'company_website') and job.company_website:
                    print(f"    公司网站: {job.company_website}")
                
                # 标签/技能
                print(f"  [标签/技能]")
                print(f"    标签: {job.tags if job.tags else []}")
                print(f"    技能: {job.skills if job.skills else []}")
                
                # 发布信息
                print(f"  [发布信息]")
                print(f"    发布者: {job.publisher_name or '未知'}")
                print(f"    发布者职位: {job.publisher_title or '未知'}")
                print(f"    发布时间: {job.pub_date}")
                
                # 联系方式
                print(f"  [联系方式]")
                print(f"    邮箱: {job.contact_email or '无'}")
                print(f"    电话: {job.contact_phone or '无'}")
                if hasattr(job, 'contact_wechat'):
                    print(f"    微信: {job.contact_wechat or '无'}")
                if hasattr(job, 'contact_info') and job.contact_info:
                    print(f"    其他: {job.contact_info}")
                if hasattr(job, 'application_link') and job.application_link:
                    print(f"    申请链接: {job.application_link}")
                
                # JD 解析
                print(f"  [JD解析]")
                if hasattr(job, 'company_intro') and job.company_intro:
                    intro_preview = job.company_intro[:80].replace('\n', ' ')
                    print(f"    公司简介: {intro_preview}...")
                else:
                    print(f"    公司简介: 无")
                if hasattr(job, 'job_requirements') and job.job_requirements:
                    req_preview = job.job_requirements[:80].replace('\n', ' ')
                    print(f"    任职要求: {req_preview}...")
                else:
                    print(f"    任职要求: 无")
                if hasattr(job, 'job_responsibilities') and job.job_responsibilities:
                    resp_preview = job.job_responsibilities[:80].replace('\n', ' ')
                    print(f"    岗位职责: {resp_preview}...")
                else:
                    print(f"    岗位职责: 无")
                if hasattr(job, 'benefits') and job.benefits:
                    print(f"    福利待遇: {job.benefits[:80]}...")
                
                # 描述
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
            
            # 基本信息
            has_company = sum(1 for j in all_jobs if j.company and j.company != "未知公司" and "推断" not in j.company)
            has_city = sum(1 for j in all_jobs if j.city)
            has_salary = sum(1 for j in all_jobs if j.salary_min and j.salary_max)
            has_salary_raw = sum(1 for j in all_jobs if j.salary_raw)
            
            print(f"\n  [基本信息覆盖率]")
            print(f"    公司名: {has_company}/{total} ({has_company*100//total}%)")
            print(f"    城市: {has_city}/{total} ({has_city*100//total}%)")
            print(f"    薪资解析: {has_salary}/{total} ({has_salary*100//total}%)")
            print(f"    薪资原文: {has_salary_raw}/{total} ({has_salary_raw*100//total}%)")
            
            # 要求
            has_exp = sum(1 for j in all_jobs if j.experience_required)
            has_edu = sum(1 for j in all_jobs if j.education_required)
            has_remote = sum(1 for j in all_jobs if j.is_remote or j.remote_type)
            
            print(f"\n  [要求覆盖率]")
            print(f"    经验要求: {has_exp}/{total} ({has_exp*100//total}%)")
            print(f"    学历要求: {has_edu}/{total} ({has_edu*100//total}%)")
            print(f"    远程工作: {has_remote}/{total} ({has_remote*100//total}%)")
            
            # 标签/技能
            has_tags = sum(1 for j in all_jobs if j.tags)
            has_skills = sum(1 for j in all_jobs if j.skills)
            
            print(f"\n  [标签/技能覆盖率]")
            print(f"    标签: {has_tags}/{total} ({has_tags*100//total}%)")
            print(f"    技能: {has_skills}/{total} ({has_skills*100//total}%)")
            
            # 联系方式
            has_email = sum(1 for j in all_jobs if j.contact_email)
            has_phone = sum(1 for j in all_jobs if j.contact_phone)
            has_wechat = sum(1 for j in all_jobs if hasattr(j, 'contact_wechat') and j.contact_wechat)
            has_any_contact = sum(1 for j in all_jobs if j.contact_email or j.contact_phone or (hasattr(j, 'contact_wechat') and j.contact_wechat))
            
            print(f"\n  [联系方式覆盖率]")
            print(f"    邮箱: {has_email}/{total} ({has_email*100//total}%)")
            print(f"    电话: {has_phone}/{total} ({has_phone*100//total}%)")
            print(f"    微信: {has_wechat}/{total} ({has_wechat*100//total}%)")
            print(f"    任意联系方式: {has_any_contact}/{total} ({has_any_contact*100//total}%)")
            
            # JD 解析
            has_company_intro = sum(1 for j in all_jobs if hasattr(j, 'company_intro') and j.company_intro)
            has_requirements = sum(1 for j in all_jobs if hasattr(j, 'job_requirements') and j.job_requirements)
            has_responsibilities = sum(1 for j in all_jobs if hasattr(j, 'job_responsibilities') and j.job_responsibilities)
            has_desc = sum(1 for j in all_jobs if j.description and len(j.description) > 200)
            
            print(f"\n  [JD解析覆盖率]")
            print(f"    公司简介: {has_company_intro}/{total} ({has_company_intro*100//total}%)")
            print(f"    任职要求: {has_requirements}/{total} ({has_requirements*100//total}%)")
            print(f"    岗位职责: {has_responsibilities}/{total} ({has_responsibilities*100//total}%)")
            print(f"    完整描述(>200字): {has_desc}/{total} ({has_desc*100//total}%)")
            
            # 公司信息
            has_website = sum(1 for j in all_jobs if hasattr(j, 'company_website') and j.company_website)
            has_size = sum(1 for j in all_jobs if j.company_size)
            has_industry = sum(1 for j in all_jobs if j.company_industry)
            
            print(f"\n  [公司信息覆盖率]")
            print(f"    公司网站: {has_website}/{total} ({has_website*100//total}%)")
            print(f"    公司规模: {has_size}/{total} ({has_size*100//total}%)")
            print(f"    公司行业: {has_industry}/{total} ({has_industry*100//total}%)")
            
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
            pages_str = input("抓取页数 [1-5, 默认2]: ").strip()
            max_pages = int(pages_str) if pages_str else 2
            max_pages = min(max(1, max_pages), 5)
        except:
            max_pages = 2
        
        print(f"\n开始抓取 {max_pages} 页...")
        print("💡 已启用重复检测优化：重复的职位不会进入详情页解析")
        
        try:
            # 抓取多页数据（使用直接 pymysql 连接检测重复，不需要传入 db session）
            jobs = []
            for page in range(1, max_pages + 1):
                print(f"  正在抓取第 {page}/{max_pages} 页...")
                page_jobs = await scraper.fetch_job_list(page=page)
                print(f"    第 {page} 页找到 {len(page_jobs)} 个新职位")
                jobs.extend(page_jobs)
                if not page_jobs:
                    print(f"  第 {page} 页没有更多新数据，停止抓取")
                    break
            
            print(f"\n✅ 找到 {len(jobs)} 个新职位（已排除重复）")
            
            if not jobs:
                print("⚠️  没有新数据，跳过保存测试")
                return []
            
            print("\n💾 保存到数据库（使用直接连接，避免超时问题）...")
            
            # 使用 scraper 的 save_jobs_to_db 方法（直接 pymysql 连接，带重试机制）
            saved_count = await scraper.save_jobs_to_db(jobs)
            
            print(f"\n{'='*60}")
            print(f"✅ 保存完成！")
            print(f"{'='*60}")
            print(f"  保存: {saved_count} 个")
            print(f"  跳过: {len(jobs) - saved_count} 个（已存在或失败）")
            
            # 验证数据库
            conn = scraper._get_db_connection()
            if conn:
                try:
                    with conn.cursor() as cursor:
                        cursor.execute("SELECT COUNT(*) FROM jobs WHERE source = 'eleduck'")
                        total = cursor.fetchone()[0]
                        print(f"\n  数据库总数: {total} 个电鸭职位")
                finally:
                    conn.close()
            
            return jobs
        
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
        print(f"📄 预计抓取: 最多 100 页")
        print(f"💾 自动保存到数据库（使用直接连接，避免超时问题）")
        print(f"💡 已启用重复检测优化：重复职位不会进入详情页解析")
        print("-" * 60)
        
        cutoff_date = datetime.now() - timedelta(days=90)
        
        try:
            print("开始爬取...\n")
            start_time = datetime.now()
            
            # 分页抓取
            all_jobs = []
            max_pages = 100  # 最多抓取100页
            consecutive_empty = 0
            
            for page in range(1, max_pages + 1):
                print(f"\n📄 第 {page} 页")
                
                try:
                    # 使用直接 pymysql 连接检测重复，不需要传入 db session
                    jobs = await scraper.fetch_job_list(page=page)
                    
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
                    
                    # 统计信息
                    for job in new_jobs:
                        stats["total_fetched"] += 1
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
                    
                    # 使用直接连接保存到数据库
                    saved_count = await scraper.save_jobs_to_db(new_jobs)
                    stats["saved"] += saved_count
                    stats["duplicates"] += len(new_jobs) - saved_count
                    
                    print(f"  ✅ 第 {page} 页完成: 新增 {saved_count}/{len(new_jobs)} 个职位")
                    
                    all_jobs.extend(new_jobs)
                    consecutive_empty = 0  # 重置空页计数
                    
                    # 如果这页数据很少，可能已经接近底部了
                    if len(jobs) < 5:
                        print("  ⏹️  数据量减少，可能已到底")
                        break
                
                except Exception as e:
                    print(f"  ❌ 第 {page} 页错误: {e}")
                    consecutive_empty += 1
                    if consecutive_empty >= 3:
                        print("  ⏹️  连续 3 页出错，停止抓取")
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
            await scraper.close()
    
    return asyncio.run(run())


def test_query_jobs():
    """测试 5: 从数据库查询电鸭职位"""
    print("=" * 60)
    print("测试 5: 查询数据库中的电鸭职位")
    print("=" * 60)
    
    from app.database import SessionLocal
    from app.models.job import Job
    
    db = SessionLocal()
    try:
        # 统计
        total = db.query(Job).filter_by(source='eleduck').count()
        recent = db.query(Job).filter(
            Job.source == 'eleduck',
            Job.pub_date >= datetime.now() - timedelta(days=30)
        ).count()
        
        print(f"\n数据库统计:")
        print(f"  总职位数: {total}")
        print(f"  最近30天: {recent}")
        
        # 查询最新10个职位
        print("\n" + "-" * 40)
        print("最新10个职位:")
        
        jobs = db.query(Job).filter_by(source='eleduck').order_by(
            Job.pub_date.desc()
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
    from app.models.job import Job
    
    db = SessionLocal()
    try:
        jobs = db.query(Job).filter_by(source='eleduck').all()
        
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
    from app.models.job import Job
    from app.services.jd_parser import get_jd_parser
    
    db = SessionLocal()
    try:
        # 查找一个有 description 但没有解析过的职位
        job = db.query(Job).filter(
            Job.source == 'eleduck',
            Job.description.isnot(None),
            Job.company_intro.is_(None)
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
    from app.models.job import Job
    from app.services.jd_parser import get_jd_parser
    
    db = SessionLocal()
    try:
        # 查找未解析的职位
        jobs = db.query(Job).filter(
            Job.source == 'eleduck',
            Job.description.isnot(None),
            Job.company_intro.is_(None)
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


def test_single_url():
    """测试 9: 测试单个 URL 的深度解析"""
    print("=" * 60)
    print("测试 9: 单个 URL 深度解析")
    print("=" * 60)
    print("输入电鸭帖子 URL 测试深度解析效果\n")
    
    async def run():
        scraper = EleduckPlaywrightScraper(headless=True)
        
        # 默认测试 URL
        default_url = "https://eleduck.com/posts/Gzf4QV"
        
        url_input = input(f"请输入电鸭帖子 URL [默认: {default_url}]: ").strip()
        url = url_input if url_input else default_url
        
        print(f"\n🔍 深度解析: {url}")
        print("-" * 60)
        
        try:
            job = await scraper.fetch_job_detail(url)
            
            if job:
                print(f"\n{'='*60}")
                print(f"✅ 解析成功!")
                print(f"{'='*60}")
                
                # 基本信息
                print(f"\n  [基本信息]")
                print(f"    原标题: {job.raw_title or job.title}")
                print(f"    岗位名称: {job.title}")
                print(f"    公司名称: {job.company}")
                print(f"    来源: {job.source}")
                print(f"    来源ID: {job.source_id}")
                print(f"    链接: {job.url}")
                
                # 地点
                print(f"\n  [地点]")
                print(f"    城市: {job.city or '未知'}")
                
                # 薪资
                print(f"\n  [薪资]")
                if job.salary_min and job.salary_max:
                    print(f"    薪资范围: {job.salary_min:,} - {job.salary_max:,}")
                else:
                    print(f"    薪资范围: 未知")
                print(f"    薪资原文: {job.salary_raw or '面议'}")
                print(f"    薪资货币: {job.salary_currency if hasattr(job, 'salary_currency') else 'CNY'}")
                
                # 要求
                print(f"\n  [要求]")
                print(f"    经验要求: {job.experience_required or '不限'}")
                print(f"    学历要求: {job.education_required or '不限'}")
                remote_display = job.remote_type if job.remote_type else ('是' if job.is_remote else '否')
                print(f"    远程工作: {remote_display}")
                
                # 公司信息
                print(f"\n  [公司信息]")
                print(f"    公司行业: {job.company_industry or '未知'}")
                if hasattr(job, 'company_website') and job.company_website:
                    print(f"    公司网站: {job.company_website}")
                
                # 标签/技能
                print(f"\n  [标签/技能]")
                print(f"    标签: {job.tags if job.tags else []}")
                print(f"    技能: {job.skills if job.skills else []}")
                
                # 发布信息
                print(f"\n  [发布信息]")
                print(f"    发布者: {job.publisher_name or '未知'}")
                print(f"    发布时间: {job.pub_date}")
                
                # 联系方式
                print(f"\n  [联系方式]")
                print(f"    邮箱: {job.contact_email or '无'}")
                print(f"    电话: {job.contact_phone or '无'}")
                if hasattr(job, 'contact_wechat'):
                    print(f"    微信: {job.contact_wechat or '无'}")
                if hasattr(job, 'contact_telegram') and job.contact_telegram:
                    print(f"    Telegram: {job.contact_telegram}")
                if hasattr(job, 'application_link') and job.application_link:
                    print(f"    申请链接: {job.application_link}")
                
                # 完整描述
                print(f"\n  [完整描述]")
                if job.description:
                    desc_len = len(job.description)
                    print(f"    描述长度: {desc_len} 字")
                    print(f"\n    --- 完整内容 ---")
                    # 按段落显示
                    paragraphs = job.description.split('\n')
                    for para in paragraphs[:30]:  # 最多显示30行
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
    print("电鸭 Playwright 爬虫测试工具")
    print("=" * 60)
    print("""
选择要运行的测试:

  1. 测试电鸭列表解析（默认深度解析）
  2. 小规模深度解析测试（1-3页，提取完整JD）✨
  3. 测试保存到数据库（小规模）
  
  ───────────────────────────────
  4. 🗓️  抓取最近 3 个月电鸭数据 ⚠️
  5. 📊 查询数据库中的电鸭职位
  6. 🔍 数据质量分析
  
  ───────────────────────────────
  7. 🤖 测试 JD 解析功能
  8. 📦 批量解析数据库中的 JD
  9. 🔗 测试单个 URL 深度解析 ✨ 新增
  
  0. 退出
""")
    
    while True:
        try:
            choice = input("请选择 [0-9]: ").strip()
            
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
            elif choice == "9":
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
        elif arg == "9" or arg == "url":
            test_single_url()
        else:
            print(f"未知参数: {arg}")
            print("可用: 1/scrape, 2/small, 3/save, 4/3months, 5/query, 6/quality, 7/jd, 8/batch, 9/url")
    else:
        main()
