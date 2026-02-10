#!/usr/bin/env python3
"""
公司官网爬虫交互式测试

类似电鸭爬虫的测试模式：
- 支持 SSH 隧道连接数据库
- 可以先测试爬取效果，再选择是否落库
- 提供详细的数据质量分析

运行方式:
    python tests/scraper/test_company_scraper_interactive.py
"""
import asyncio
import sys
import os
from pathlib import Path
from datetime import datetime
from collections import Counter

# 添加项目路径
sys.path.insert(0, str(Path(__file__).parent.parent.parent))

# ⚠️ 重要：默认保持交互脚本的 SSH/DB 行为；但在 pytest batch 模式下禁用 DB（避免跑测时连生产库/写库）
# 通过环境变量 COMPANY_SCRAPER_BATCH=1 启用 batch 模式
IS_BATCH_MODE = os.environ.get('COMPANY_SCRAPER_BATCH') == '1'

if not IS_BATCH_MODE:
    os.environ.setdefault('USE_SSH_TUNNEL', 'true')
    os.environ.setdefault('SSH_HOST', '120.55.96.42')
    os.environ.setdefault('SSH_PORT', '22')
    os.environ.setdefault('SSH_USER', 'root')
    os.environ.setdefault('SSH_PKEY', '/Users/stev/.ssh/github_actions_deploy')
    os.environ.setdefault('SSH_PASSPHRASE', 'Stev970425@')
    os.environ.setdefault('DB_URL', 'mysql+pymysql://stevyin8:Stev970425%40@rm-bp1dk0emp38whi3z39o.mysql.rds.aliyuncs.com:3306/jobpal-backend')

# 清除配置缓存
from app.config import get_settings
get_settings.cache_clear()

from app.services.scraper.sources.company_configs import (
    get_config_by_id,
    get_configs_by_category,
    get_all_company_ids,
    COMPANY_CONFIGS,
    ALL_COMPANY_URLS,
    STATS,
)
from app.services.scraper.sources.company_career_scraper import CompanyCareerScraper


def _safe_pct(num: int, den: int) -> str:
    if den <= 0:
        return "0%"
    return f"{(num * 100) // den}%"


def _compute_quality_stats(jobs):
    total = len(jobs)
    if total == 0:
        return {
            "total": 0,
            "has_title": 0,
            "has_url": 0,
            "has_city": 0,
            "has_desc": 0,
        }

    return {
        "total": total,
        "has_title": sum(1 for j in jobs if getattr(j, "title", None)),
        "has_url": sum(1 for j in jobs if getattr(j, "url", None)),
        "has_city": sum(1 for j in jobs if getattr(j, "city", None)),
        "has_desc": sum(1 for j in jobs if getattr(j, "description", None) and len(j.description) > 50),
    }


def show_menu():
    """显示菜单"""
    print("\n" + "=" * 60)
    print("公司官网爬虫测试菜单")
    print("=" * 60)
    print("\n1. 查看所有可爬取的公司")
    print("2. 测试单个公司爬虫（不落库）")
    print("3. 测试单个公司爬虫（深度解析，不落库）")
    print("4. 测试单个公司爬虫并保存到数据库")
    print("5. 批量爬取某类别公司（不落库）")
    print("6. 批量爬取某类别公司并保存到数据库")
    print("7. 数据质量分析")
    print("8. 全量批量跑测（不落库，仅列表页）")
    print("9. 解析质量验证（列表+抽样详情）")
    print("0. 退出")
    print("=" * 60)


def show_all_companies():
    """显示所有可爬取的公司"""
    print("\n" + "=" * 60)
    print("所有可爬取的公司官网")
    print("=" * 60)
    
    print(f"\n总计: {STATS['total_companies']} 家公司\n")
    
    for category, count in STATS["categories"].items():
        print(f"{category}: {count} 家")
    
    print("\n" + "-" * 60)
    
    for category, urls in ALL_COMPANY_URLS.items():
        print(f"\n【{category}】")
        for company_id, url_info in urls.items():
            print(f"  - {url_info}")
    
    print("\n提示: 远程平台和招聘聚合平台暂不支持，后续单独实现")


async def test_single_company(company_id: str, fetch_detail: bool = False):
    """测试单个公司爬虫（不落库）"""
    config = get_config_by_id(company_id)
    
    if not config:
        print(f"\n❌ 未找到公司配置: {company_id}")
        print(f"提示: 使用选项 1 查看所有可用的公司 ID")
        return []
    
    print("\n" + "=" * 60)
    print(f"测试爬取: {config.company_name}")
    print("=" * 60)
    print(f"官网: {config.career_url}")
    print(f"类型: {config.page_type.value}")
    
    if fetch_detail:
        print("模式: 深度解析（会进入详情页）")
    else:
        print("模式: 快速抓取（仅列表页）")
    
    print("-" * 60)
    
    # 根据 config 自动选择专用爬虫或通用爬虫
    scraper = config.create_scraper(headless=True)
    
    try:
        # 询问抓取页数
        try:
            pages_str = input(f"\n抓取页数 [1-5, 默认1]: ").strip()
            max_pages = int(pages_str) if pages_str else 1
            max_pages = min(max(1, max_pages), 5)
        except:
            max_pages = 1
        
        print(f"\n开始抓取 {max_pages} 页...")
        
        # 使用 fetch_all_jobs 方法来支持 fetch_details 参数
        all_jobs = await scraper.fetch_all_jobs(
            keyword=None,
            city=None,
            max_pages=max_pages,
            fetch_details=fetch_detail
        )
        print(f"\n✅ 总共找到 {len(all_jobs)} 个职位")

        # === 聚合模式子链接统计 ===
        if scraper.aggregator_results:
            agg_results = scraper.aggregator_results
            agg_success = [r for r in agg_results if r["status"] == "success"]
            agg_zero = [r for r in agg_results if r["status"] == "zero"]
            agg_failed = [r for r in agg_results if r["status"] == "failed"]
            agg_skipped = [r for r in agg_results if r["status"] == "skipped"]

            print("\n" + "=" * 60)
            print("聚合子链接爬取统计")
            print("=" * 60)
            print(f"  总计: {len(agg_results)} 个子链接")
            print(f"  ✅ 成功: {len(agg_success)} 个 (共 {sum(r['job_count'] for r in agg_success)} 个职位)")
            print(f"  ⚠️  0条: {len(agg_zero)} 个")
            print(f"  ❌ 失败: {len(agg_failed)} 个")
            print(f"  ⏭️  跳过: {len(agg_skipped)} 个")

            if agg_success:
                print("\n  --- ✅ 成功的子链接 ---")
                for r in agg_success:
                    print(f"  {r['name']}: {r['job_count']} 个职位")
                    print(f"    {r['link']}")

            if agg_zero:
                print("\n  --- ⚠️ 0条结果的子链接 ---")
                for r in agg_zero:
                    print(f"  {r['name']}")
                    print(f"    {r['link']}")

            if agg_failed:
                print("\n  --- ❌ 失败的子链接 ---")
                for r in agg_failed:
                    print(f"  {r['name']}: {r['error']}")
                    print(f"    {r['link']}")

            if agg_skipped:
                print("\n  --- ⏭️ 跳过的子链接 ---")
                for r in agg_skipped:
                    print(f"  {r['name']}: {r['error']}")
                    print(f"    {r['link']}")

        if all_jobs:
            # 显示所有职位的详细信息
            print("\n" + "=" * 60)
            print(f"全部职位详情（共 {len(all_jobs)} 个）")
            print("=" * 60)
            
            for i, job in enumerate(all_jobs, 1):
                print(f"\n{'─' * 40}")
                print(f"【{i}/{len(all_jobs)}】{job.title}")
                print(f"公司: {job.company}")
                print(f"城市: {job.city or '未知'}")
                if job.salary_min and job.salary_max:
                    print(f"薪资: {job.salary_min//1000}k - {job.salary_max//1000}k")
                elif job.salary_raw:
                    print(f"薪资: {job.salary_raw}")
                print(f"链接: {job.url or '无'}")
                
                # 显示完整描述（如果有）
                if job.description:
                    desc = job.description.strip()
                    if fetch_detail:
                        # 深度解析模式：显示更多内容
                        print(f"描述: {desc[:500]}{'...' if len(desc) > 500 else ''}")
                    else:
                        # 快速模式：显示简短预览
                        desc_preview = desc[:200].replace('\n', ' ')
                        print(f"描述: {desc_preview}{'...' if len(desc) > 200 else ''}")
                
                # 显示其他字段
                if job.experience_required:
                    print(f"经验: {job.experience_required}")
                if job.education_required:
                    print(f"学历: {job.education_required}")
                if job.job_type:
                    print(f"类型: {job.job_type}")
                if job.tags:
                    print(f"标签: {', '.join(job.tags)}")
                if job.skills:
                    print(f"技能: {', '.join(job.skills[:5])}{'...' if len(job.skills) > 5 else ''}")
                if job.source:
                    print(f"来源: {job.source}")
                if job.source_id:
                    print(f"来源ID: {job.source_id}")
                if job.job_requirements:
                    req = job.job_requirements.strip()
                    print(f"要求: {req[:300]}{'...' if len(req) > 300 else ''}")
                if job.job_responsibilities:
                    resp = job.job_responsibilities.strip()
                    print(f"职责: {resp[:300]}{'...' if len(resp) > 300 else ''}")
            
            # 数据质量统计
            print("\n" + "=" * 60)
            print("数据质量统计")
            print("=" * 60)
            
            total = len(all_jobs)
            has_company = sum(1 for j in all_jobs if j.company and j.company != "未知公司")
            has_city = sum(1 for j in all_jobs if j.city)
            has_salary = sum(1 for j in all_jobs if j.salary_min and j.salary_max)
            has_desc = sum(1 for j in all_jobs if j.description and len(j.description) > 50)
            has_url = sum(1 for j in all_jobs if j.url)
            has_requirements = sum(1 for j in all_jobs if j.job_requirements)
            has_responsibilities = sum(1 for j in all_jobs if j.job_responsibilities)
            
            print(f"\n基本信息覆盖率:")
            print(f"  公司名: {has_company}/{total} ({_safe_pct(has_company, total)})")
            print(f"  城市: {has_city}/{total} ({_safe_pct(has_city, total)})")
            print(f"  薪资: {has_salary}/{total} ({_safe_pct(has_salary, total)})")
            print(f"  链接: {has_url}/{total} ({_safe_pct(has_url, total)})")
            print(f"  完整描述: {has_desc}/{total} ({_safe_pct(has_desc, total)})")
            print(f"  岗位要求: {has_requirements}/{total} ({_safe_pct(has_requirements, total)})")
            print(f"  岗位职责: {has_responsibilities}/{total} ({_safe_pct(has_responsibilities, total)})")
        
        return all_jobs
        
    finally:
        await scraper.close()


async def test_and_save_single_company(company_id: str):
    """测试单个公司爬虫并保存到数据库"""
    config = get_config_by_id(company_id)
    
    if not config:
        print(f"\n❌ 未找到公司配置: {company_id}")
        return []
    
    print("\n" + "=" * 60)
    print(f"爬取并保存: {config.company_name}")
    print("=" * 60)
    
    scraper = CompanyCareerScraper(config=config, headless=True)
    
    try:
        # 询问抓取页数
        try:
            pages_str = input(f"\n抓取页数 [1-10, 默认3]: ").strip()
            max_pages = int(pages_str) if pages_str else 3
            max_pages = min(max(1, max_pages), 10)
        except:
            max_pages = 3
        
        print(f"\n开始抓取 {max_pages} 页...")
        print("💡 已启用重复检测优化：重复的职位不会进入详情页解析")
        
        # 使用 fetch_all_jobs 方法来支持详情抓取
        all_jobs = await scraper.fetch_all_jobs(
            keyword=None,
            city=None,
            max_pages=max_pages,
            fetch_details=True
        )
        
        print(f"\n✅ 找到 {len(all_jobs)} 个新职位（已排除重复）")
        
        if not all_jobs:
            print("⚠️  没有新数据，跳过保存")
            return []
        
        # 显示所有职位的详细信息（与测试3一致）
        print("\n" + "=" * 60)
        print(f"全部职位详情（共 {len(all_jobs)} 个）")
        print("=" * 60)
        
        for i, job in enumerate(all_jobs, 1):
            print(f"\n{'─' * 40}")
            print(f"【{i}/{len(all_jobs)}】{job.title}")
            print(f"公司: {job.company}")
            print(f"城市: {job.city or '未知'}")
            if job.salary_min and job.salary_max:
                print(f"薪资: {job.salary_min//1000}k - {job.salary_max//1000}k")
            elif job.salary_raw:
                print(f"薪资: {job.salary_raw}")
            print(f"链接: {job.url or '无'}")
            
            # 显示完整描述（深度解析模式）
            if job.description:
                desc = job.description.strip()
                print(f"描述: {desc[:500]}{'...' if len(desc) > 500 else ''}")
            
            # 显示其他字段
            if job.experience_required:
                print(f"经验: {job.experience_required}")
            if job.education_required:
                print(f"学历: {job.education_required}")
            if job.job_type:
                print(f"类型: {job.job_type}")
            if job.tags:
                print(f"标签: {', '.join(job.tags)}")
            if job.skills:
                print(f"技能: {', '.join(job.skills[:5])}{'...' if len(job.skills) > 5 else ''}")
            if job.source:
                print(f"来源: {job.source}")
            if job.source_id:
                print(f"来源ID: {job.source_id}")
            if job.job_requirements:
                req = job.job_requirements.strip()
                print(f"要求: {req[:300]}{'...' if len(req) > 300 else ''}")
            if job.job_responsibilities:
                resp = job.job_responsibilities.strip()
                print(f"职责: {resp[:300]}{'...' if len(resp) > 300 else ''}")
        
        # 数据质量统计
        print("\n" + "=" * 60)
        print("数据质量统计")
        print("=" * 60)
        
        total = len(all_jobs)
        has_company = sum(1 for j in all_jobs if j.company and j.company != "未知公司")
        has_city = sum(1 for j in all_jobs if j.city)
        has_salary = sum(1 for j in all_jobs if j.salary_min and j.salary_max)
        has_desc = sum(1 for j in all_jobs if j.description and len(j.description) > 50)
        has_url = sum(1 for j in all_jobs if j.url)
        has_requirements = sum(1 for j in all_jobs if j.job_requirements)
        has_responsibilities = sum(1 for j in all_jobs if j.job_responsibilities)
        
        print(f"\n基本信息覆盖率:")
        print(f"  公司名: {has_company}/{total} ({_safe_pct(has_company, total)})")
        print(f"  城市: {has_city}/{total} ({_safe_pct(has_city, total)})")
        print(f"  薪资: {has_salary}/{total} ({_safe_pct(has_salary, total)})")
        print(f"  链接: {has_url}/{total} ({_safe_pct(has_url, total)})")
        print(f"  完整描述: {has_desc}/{total} ({_safe_pct(has_desc, total)})")
        print(f"  岗位要求: {has_requirements}/{total} ({_safe_pct(has_requirements, total)})")
        print(f"  岗位职责: {has_responsibilities}/{total} ({_safe_pct(has_responsibilities, total)})")
        
        # 询问是否保存
        save = input(f"\n是否保存这 {len(all_jobs)} 个职位到数据库? [y/N]: ").strip().lower()
        
        if save != 'y':
            print("已取消保存")
            return all_jobs
        
        print("\n💾 保存到数据库...")
        
        # 使用 scraper 的 save_jobs_to_db 方法
        saved_count = await scraper.save_jobs_to_db(all_jobs)
        
        print(f"\n{'='*60}")
        print(f"✅ 保存完成！")
        print(f"{'='*60}")
        print(f"  保存: {saved_count} 个")
        print(f"  跳过: {len(all_jobs) - saved_count} 个（已存在或失败）")
        
        return all_jobs
        
    finally:
        await scraper.close()


async def test_category(category: str, save_to_db: bool = False):
    """测试某类别的所有公司"""
    configs = get_configs_by_category(category)
    
    if not configs:
        print(f"\n❌ 未找到类别: {category}")
        print(f"可用类别: tech_giant, second_tier_tech, game, ai_chip, hardware, ev_auto, central_soe, state_bank, foreign")
        return
    
    print("\n" + "=" * 60)
    print(f"批量爬取: {category}")
    print("=" * 60)
    print(f"\n共 {len(configs)} 家公司:")
    for config in configs.values():
        print(f"  - {config.company_name}")
    
    confirm = input(f"\n是否开始爬取? [y/N]: ").strip().lower()
    if confirm != 'y':
        print("已取消")
        return
    
    # 询问每个公司抓取页数
    try:
        pages_str = input(f"\n每个公司抓取页数 [1-5, 默认2]: ").strip()
        max_pages = int(pages_str) if pages_str else 2
        max_pages = min(max(1, max_pages), 5)
    except:
        max_pages = 2
    
    all_results = {}
    
    for company_id, config in configs.items():
        print(f"\n{'='*60}")
        print(f"正在爬取: {config.company_name}")
        print(f"{'='*60}")
        
        scraper = CompanyCareerScraper(config=config, headless=True)
        
        try:
            # 使用 fetch_all_jobs 方法
            jobs = await scraper.fetch_all_jobs(
                keyword=None,
                city=None,
                max_pages=max_pages,
                fetch_details=save_to_db
            )
            
            print(f"  ✅ {config.company_name}: {len(jobs)} 个职位")
            
            if save_to_db and jobs:
                saved_count = await scraper.save_jobs_to_db(jobs)
                print(f"  💾 保存: {saved_count} 个")
            
            all_results[company_id] = jobs
            
        except Exception as e:
            print(f"  ❌ 错误: {e}")
            all_results[company_id] = []
        
        finally:
            await scraper.close()
        
        # 休息一下
        await asyncio.sleep(2)
    
    # 汇总统计
    print(f"\n{'='*60}")
    print("批量爬取完成")
    print(f"{'='*60}")
    
    total_jobs = sum(len(jobs) for jobs in all_results.values())
    success_count = sum(1 for jobs in all_results.values() if jobs)
    
    print(f"\n总计:")
    print(f"  成功: {success_count}/{len(configs)} 家公司")
    print(f"  职位: {total_jobs} 个")
    
    for company_id, jobs in all_results.items():
        config = get_config_by_id(company_id)
        print(f"  - {config.company_name}: {len(jobs)} 个")


def analyze_data_quality():
    """分析数据库中的数据质量"""
    print("\n" + "=" * 60)
    print("数据质量分析")
    print("=" * 60)
    
    from app.database import SessionLocal
    from app.models.job import Job
    
    db = SessionLocal()
    try:
        # 统计各来源的职位数
        print("\n按来源统计:")
        sources = db.query(Job.source, db.func.count(Job.id)).group_by(Job.source).all()
        for source, count in sources:
            print(f"  {source}: {count} 个")
        
        # 选择要分析的来源
        source_input = input(f"\n输入要分析的来源 [默认: 全部]: ").strip()
        
        if source_input:
            jobs = db.query(Job).filter_by(source=source_input).all()
        else:
            jobs = db.query(Job).all()
        
        if not jobs:
            print("\n❌ 没有找到职位数据")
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
        
        print(f"\n可选字段覆盖率:")
        print(f"  城市: {has_city}/{len(jobs)} ({has_city*100//len(jobs)}%)")
        print(f"  薪资: {has_salary}/{len(jobs)} ({has_salary*100//len(jobs)}%)")
        print(f"  完整描述: {has_desc}/{len(jobs)} ({has_desc*100//len(jobs)}%)")
        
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
        
    finally:
        db.close()


async def run_quality_check(company_id: str):
    config = get_config_by_id(company_id)
    if not config:
        print(f"\n❌ 未找到公司配置: {company_id}")
        return

    print("\n" + "=" * 60)
    print(f"解析质量验证: {config.company_name} ({company_id})")
    print("=" * 60)
    
    # 🔍 显示配置信息
    print(f"\n📋 配置信息:")
    print(f"  career_url: {config.career_url}")
    print(f"  page_type: {config.page_type}")
    print(f"  job_item_selector: {config.job_item_selector}")
    if config.aggregator_config:
        print(f"  🔗 聚合模式: {config.aggregator_config.get('source_url', 'N/A')}")
        print(f"     max_subsites: {config.aggregator_config.get('max_subsites', 12)}")
    print(f"  wait_for: {config.wait_for}")
    print(f"  wait_time: {config.wait_time}ms")
    print(f"  scroll_to_bottom: {config.scroll_to_bottom}")
    if config.custom_js:
        print(f"  custom_js: 已配置 ({len(config.custom_js)} 字符)")

    try:
        pages_str = input("\n列表抓取页数 [1-3, 默认1]: ").strip()
        max_pages = int(pages_str) if pages_str else 1
        max_pages = min(max(1, max_pages), 3)
    except Exception:
        max_pages = 1

    try:
        sample_str = input("抽样详情数 [0-5, 默认3]: ").strip()
        sample_n = int(sample_str) if sample_str else 3
        sample_n = min(max(0, sample_n), 5)
    except Exception:
        sample_n = 3

    scraper = CompanyCareerScraper(config=config, headless=True)
    try:
        print(f"\n🚀 开始抓取列表页（最多 {max_pages} 页）...")
        jobs = await scraper.fetch_all_jobs(max_pages=max_pages, fetch_details=False)
        stats = _compute_quality_stats(jobs)

        print("\n" + "-" * 60)
        print("列表质量统计")
        print("-" * 60)
        print(f"jobs: {stats['total']}")
        print(f"title: {stats['has_title']}/{stats['total']} ({_safe_pct(stats['has_title'], stats['total'])})")
        print(f"url: {stats['has_url']}/{stats['total']} ({_safe_pct(stats['has_url'], stats['total'])})")
        print(f"city: {stats['has_city']}/{stats['total']} ({_safe_pct(stats['has_city'], stats['total'])})")
        print(f"desc: {stats['has_desc']}/{stats['total']} ({_safe_pct(stats['has_desc'], stats['total'])})")

        # 🔍 显示前5个职位的详细信息（用于调试）
        if jobs:
            print("\n" + "-" * 60)
            print("前5个职位详情（调试用）")
            print("-" * 60)
            for i, j in enumerate(jobs[:5], 1):
                print(f"\n[{i}] {j.title}")
                print(f"  company: {j.company}")
                print(f"  city: {j.city or '未知'}")
                print(f"  url: {j.url or '空'}")
                print(f"  source: {j.source}")
                print(f"  source_id: {j.source_id}")
                if j.salary_raw:
                    print(f"  salary_raw: {j.salary_raw}")
                if j.description:
                    desc_preview = j.description[:100].replace('\n', ' ')
                    print(f"  desc_preview: {desc_preview}...")
                if j.tags:
                    print(f"  tags: {j.tags}")

        if not jobs:
            print("\n⚠️ 列表为空，无法做详情验证")
            print("\n🔍 可能的原因:")
            print("  1. 选择器不匹配页面结构")
            print("  2. 页面需要更长的等待时间")
            print("  3. 页面需要特殊操作（点击Tab、关闭弹窗等）")
            print("  4. 网站有反爬机制")
            return

        if sample_n <= 0:
            print("\n已跳过详情验证")
            return

        sample_jobs = [j for j in jobs if j.url][:sample_n]
        if not sample_jobs:
            print("\n⚠️ 没有可用的URL，无法验证详情")
            return

        print("\n" + "-" * 60)
        print(f"抽样详情验证（{len(sample_jobs)}个）")
        print("-" * 60)

        ok_detail = 0
        for i, j in enumerate(sample_jobs, 1):
            print(f"\n[{i}] {j.title}")
            print(f"  city: {j.city or '未知'}")
            print(f"  url: {j.url}")

            if not j.url:
                print("  -> ❌ 无 url，无法进详情")
                continue

            print(f"  🔍 正在访问详情页...")
            detail = await scraper.fetch_job_detail(j.url)
            if not detail:
                print("  -> ❌ 详情抓取失败")
                continue

            ok_detail += 1
            desc_preview = (detail.description or '')
            desc_preview = desc_preview.replace('\n', ' ').strip()
            print(f"  ✅ 详情抓取成功")
            print(f"  desc_length: {len(detail.description or '')}")
            print(f"  desc_preview: {desc_preview[:200]}" + ("..." if len(desc_preview) > 200 else ""))
            if detail.job_requirements:
                print(f"  requirements_length: {len(detail.job_requirements)}")
            if detail.job_responsibilities:
                print(f"  responsibilities_length: {len(detail.job_responsibilities)}")

        print("\n" + "-" * 60)
        print(f"详情可用率: {ok_detail}/{len(sample_jobs)} ({_safe_pct(ok_detail, len(sample_jobs))})")
        print("-" * 60)
        
        # 🎯 给出建议
        if stats['has_url'] == 0:
            print("\n⚠️ 所有职位都没有URL！")
            print("🔧 建议:")
            print("  1. 检查 list_fields 中的 url 选择器配置")
            print("  2. 检查是否需要从 data-* 属性提取URL")
            print("  3. 如果是聚合模式，检查子站点配置是否正确继承")
        elif stats['has_url'] < stats['total'] * 0.5:
            print(f"\n⚠️ URL覆盖率较低 ({_safe_pct(stats['has_url'], stats['total'])})")
            print("🔧 建议优化 URL 提取逻辑")
        
        if ok_detail == 0 and sample_n > 0:
            print("\n⚠️ 所有详情页都抓取失败！")
            print("🔧 建议:")
            print("  1. 检查 detail_fields 配置")
            print("  2. 检查详情页是否需要特殊处理")
            print("  3. 手动访问一个URL确认页面结构")

    finally:
        await scraper.close()


async def run_full_batch_smoke_test():
    """全量批量跑测：不落库，仅抓列表页（每家公司抓 1 页）"""
    company_ids = list(COMPANY_CONFIGS.keys())
    total = len(company_ids)

    print("\n" + "=" * 60)
    print("全量批量跑测（不落库，仅列表页）")
    print("=" * 60)
    print(f"\n将测试 {total} 家公司，每家公司抓取 1 页，不进入详情页。")
    print("提示：该过程会访问大量外部网站，耗时较长，可能触发部分网站风控。")

    confirm = input("\n确认开始? [y/N]: ").strip().lower()
    if confirm != 'y':
        print("已取消")
        return

    # 可选：设置每家公司间隔
    try:
        delay_str = input("\n每家公司间隔秒数 [默认1.5]: ").strip()
        delay = float(delay_str) if delay_str else 1.5
        delay = max(0.0, min(delay, 10.0))
    except Exception:
        delay = 1.5

    results = {
        "success": [],
        "zero": [],
        "failed": [],
    }

    for idx, company_id in enumerate(company_ids, 1):
        config = get_config_by_id(company_id)
        if not config:
            results["failed"].append((company_id, "missing config"))
            print(f"\n[{idx}/{total}] {company_id} -> ❌ missing config")
            continue

        print(f"\n[{idx}/{total}] {config.company_name} ({company_id})")
        scraper = CompanyCareerScraper(config=config, headless=True)

        try:
            jobs = await scraper.fetch_all_jobs(max_pages=1, fetch_details=False)
            stats = _compute_quality_stats(jobs)

            if stats["total"] <= 0:
                results["zero"].append((company_id, config.company_name))
                print("  -> ⚠️ 0 jobs")
            else:
                results["success"].append((company_id, config.company_name, stats))
                print(
                    f"  -> ✅ jobs={stats['total']} title={stats['has_title']}/{stats['total']} "
                    f"url={stats['has_url']}/{stats['total']} city={stats['has_city']}/{stats['total']} "
                    f"desc={stats['has_desc']}/{stats['total']}"
                )

        except Exception as e:
            results["failed"].append((company_id, config.company_name, str(e)))
            print(f"  -> ❌ failed: {e}")

        finally:
            await scraper.close()

        await asyncio.sleep(delay)

    print("\n" + "=" * 60)
    print("BATCH SUMMARY")
    print("=" * 60)
    print(f"success: {len(results['success'])}")
    print(f"zero: {len(results['zero'])}")
    print(f"failed: {len(results['failed'])}")

    if results["failed"]:
        print("\n--- ❌ FAILED COMPANIES (top 30) ---")
        for item in results["failed"][:30]:
            print(f"- {item}")
        if len(results["failed"]) > 30:
            print(f"... 还有 {len(results['failed']) - 30} 个失败")

    if results["zero"]:
        print("\n--- ⚠️ 0-JOB COMPANIES (top 50) ---")
        for item in results["zero"][:50]:
            print(f"- {item}")
        if len(results["zero"]) > 50:
            print(f"... 还有 {len(results['zero']) - 50} 个 0-job")


async def main():
    """主函数"""
    while True:
        show_menu()
        
        choice = input("\n请选择操作 [0-9]: ").strip()
        
        if choice == '0':
            print("\n再见！")
            break
        
        elif choice == '1':
            show_all_companies()
        
        elif choice == '2':
            company_id = input("\n输入公司 ID: ").strip()
            if company_id:
                await test_single_company(company_id, fetch_detail=False)
        
        elif choice == '3':
            company_id = input("\n输入公司 ID: ").strip()
            if company_id:
                await test_single_company(company_id, fetch_detail=True)
        
        elif choice == '4':
            company_id = input("\n输入公司 ID: ").strip()
            if company_id:
                await test_and_save_single_company(company_id)
        
        elif choice == '5':
            category = input("\n输入类别 (tech_giant/game/ai_chip等): ").strip()
            if category:
                await test_category(category, save_to_db=False)
        
        elif choice == '6':
            category = input("\n输入类别 (tech_giant/game/ai_chip等): ").strip()
            if category:
                await test_category(category, save_to_db=True)
        
        elif choice == '7':
            analyze_data_quality()

        elif choice == '8':
            await run_full_batch_smoke_test()

        elif choice == '9':
            company_id = input("\n输入公司 ID: ").strip()
            if company_id:
                await run_quality_check(company_id)
        
        else:
            print("\n❌ 无效选择，请重试")
        
        input("\n按回车继续...")


def _pytest_batch_selected_company_ids():
    # 支持用环境变量限制范围，避免一次性跑太久
    # COMPANY_SCRAPER_LIMIT=50 只跑前50个
    # COMPANY_SCRAPER_ONLY=alibaba,tencent 只跑指定公司
    only = os.environ.get("COMPANY_SCRAPER_ONLY")
    if only:
        ids = [x.strip() for x in only.split(",") if x.strip()]
        return ids

    limit_raw = os.environ.get("COMPANY_SCRAPER_LIMIT")
    if limit_raw:
        try:
            limit = max(1, int(limit_raw))
        except Exception:
            limit = None
    else:
        limit = None

    all_ids = list(COMPANY_CONFIGS.keys())
    return all_ids[:limit] if limit else all_ids


async def _pytest_run_batch_smoke():
    company_ids = _pytest_batch_selected_company_ids()

    results = {
        "success": [],
        "zero": [],
        "failed": [],
    }

    for idx, company_id in enumerate(company_ids, 1):
        config = get_config_by_id(company_id)
        if not config:
            results["failed"].append((company_id, "missing config"))
            continue

        print(f"\n[{idx}/{len(company_ids)}] {config.company_name} ({company_id})")
        scraper = config.create_scraper(headless=True)

        try:
            jobs = await scraper.fetch_all_jobs(max_pages=1, fetch_details=False)
            stats = _compute_quality_stats(jobs)

            if stats["total"] <= 0:
                results["zero"].append((company_id, config.company_name))
                print("  -> 0 jobs")
            else:
                results["success"].append((company_id, config.company_name, stats))
                print(
                    f"  -> jobs={stats['total']} title={stats['has_title']}/{stats['total']} "
                    f"url={stats['has_url']}/{stats['total']} city={stats['has_city']}/{stats['total']} "
                    f"desc={stats['has_desc']}/{stats['total']}"
                )

        except Exception as e:
            results["failed"].append((company_id, config.company_name, str(e)))
            print(f"  -> failed: {e}")

        finally:
            await scraper.close()

        # 节流，避免触发风控
        await asyncio.sleep(1.5)

    print("\n" + "=" * 60)
    print("BATCH SUMMARY")
    print("=" * 60)
    print(f"success: {len(results['success'])}")
    print(f"zero: {len(results['zero'])}")
    print(f"failed: {len(results['failed'])}")

    # 让 pytest 在有失败/0 条时失败，便于回归
    assert len(results["failed"]) == 0, f"failed companies: {results['failed'][:10]}" \
        + (" ..." if len(results["failed"]) > 10 else "")
    assert len(results["zero"]) == 0, f"0-job companies: {results['zero'][:20]}" \
        + (" ..." if len(results["zero"]) > 20 else "")


def test_company_scraper_batch_smoke():
    if not IS_BATCH_MODE:
        # 默认不在 pytest 下运行，避免误触
        return

    asyncio.run(_pytest_run_batch_smoke())


if __name__ == "__main__":
    asyncio.run(main())
