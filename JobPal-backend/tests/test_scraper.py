#!/usr/bin/env python3
"""
Test scraper functions manually.

运行: python3 -m tests.test_scraper
"""
import asyncio
import sys
import os
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from datetime import datetime


def test_v2ex_scraper():
    """测试 V2EX 爬虫抓取（不入库）"""
    print("=" * 60)
    print("测试 V2EX 爬虫")
    print("=" * 60)
    
    from app.services.scraper.sources.v2ex import V2EXScraper
    
    async def run():
        scraper = V2EXScraper()
        print("正在抓取 V2EX /go/jobs 第1页...")
        print("-" * 40)
        
        jobs = await scraper.fetch_job_list(page=2)
        print(f"✓ 找到 {len(jobs)} 个职位\n")
        
        if jobs:
            print(f"共 {len(jobs)} 个职位：")
            for i, job in enumerate(jobs[:]):
                print(f"\n{'='*60}")
                print(f"【{i+1}】{job.raw_title or job.title}")
                print(f"{'='*60}")
                print(f"  [基本信息]")
                print(f"    原标题: {job.raw_title or job.title}")
                print(f"    岗位名称: {job.title}")
                print(f"    公司名称: {job.company}")
                print(f"    来源: {job.source}")
                print(f"    来源ID: {job.source_id}")
                print(f"    链接: {job.url}")
                print(f"  [地点]")
                print(f"    城市: {job.city or '未知'}")
                print(f"    区域: {job.district or '未知'}")
                print(f"  [薪资]")
                print(f"    薪资范围: {job.salary_min}-{job.salary_max}" if job.salary_min else "    薪资范围: 未知")
                print(f"    薪资原文: {job.salary_raw or '面议'}")
                print(f"    年薪月数: {job.salary_months}")
                print(f"  [要求]")
                print(f"    经验要求: {job.experience_required or '不限'}")
                print(f"    学历要求: {job.education_required or '不限'}")
                print(f"    工作类型: {job.job_type}")
                remote_display = job.remote_type if job.remote_type else ('是' if job.is_remote else '否')
                print(f"    远程工作: {remote_display}")
                print(f"  [标签/技能]")
                print(f"    标签: {job.tags}")
                print(f"    技能: {job.skills}")
                print(f"  [发布信息]")
                print(f"    发布者: {job.publisher_name or '未知'}")
                print(f"    发布者职位: {job.publisher_title or '未知'}")
                print(f"    发布时间: {job.pub_date}")
        
        await scraper.close()
        return jobs
    
    return asyncio.run(run())


def test_v2ex_detail():
    """测试抓取职位详情"""
    print("=" * 60)
    print("测试抓取职位详情")
    print("=" * 60)
    
    from app.services.scraper.sources.v2ex import V2EXScraper
    
    async def run():
        scraper = V2EXScraper()
        
        # 先获取列表
        print("正在获取职位列表...")
        jobs = await scraper.fetch_job_list(page=1)
        
        if not jobs:
            print("没有找到职位")
            return None
        
        # 抓取第一个职位的详情
        first_job = jobs[0]
        print(f"\n正在获取详情: {first_job.title}")
        print(f"URL: {first_job.url}")
        print("-" * 40)
        
        detail = await scraper.fetch_job_detail(first_job.url)
        
        if detail:
            print(f"\n{'='*60}")
            print(f"职位详情")
            print(f"{'='*60}")
            print(f"  [基本信息]")
            print(f"    原标题: {detail.raw_title or detail.title}")
            print(f"    岗位名称: {detail.title}")
            print(f"    公司名称: {detail.company}")
            print(f"    来源: {detail.source}")
            print(f"    来源ID: {detail.source_id}")
            print(f"    链接: {detail.url}")
            print(f"  [地点]")
            print(f"    城市: {detail.city or '未知'}")
            print(f"    区域: {detail.district or '未知'}")
            print(f"  [薪资]")
            print(f"    薪资范围: {detail.salary_min}-{detail.salary_max}" if detail.salary_min else "    薪资范围: 未知")
            print(f"    薪资原文: {detail.salary_raw or '面议'}")
            print(f"    年薪月数: {detail.salary_months}")
            print(f"  [要求]")
            print(f"    经验要求: {detail.experience_required or '不限'}")
            print(f"    学历要求: {detail.education_required or '不限'}")
            print(f"    工作类型: {detail.job_type}")
            remote_display = detail.remote_type if detail.remote_type else ('是' if detail.is_remote else '否')
            print(f"    远程工作: {remote_display}")
            print(f"  [公司信息]")
            print(f"    公司规模: {detail.company_size or '未知'}")
            print(f"    公司行业: {detail.company_industry or '未知'}")
            print(f"    融资阶段: {detail.company_stage or '未知'}")
            print(f"  [标签/技能]")
            print(f"    标签: {detail.tags}")
            print(f"    技能: {detail.skills}")
            print(f"  [发布信息]")
            print(f"    发布者: {detail.publisher_name or '未知'}")
            print(f"    发布者职位: {detail.publisher_title or '未知'}")
            print(f"    发布时间: {detail.pub_date}")
            print(f"  [福利]")
            print(f"    福利待遇: {detail.benefits or '未知'}")
            print(f"  [职位要求]")
            print(f"    任职要求: {detail.requirements or '未知'}")
            print(f"\n  [完整描述]")
            print("-" * 60)
            if detail.description:
                print(detail.description)
            else:
                print("无描述")
        
        await scraper.close()
        return detail
    
    return asyncio.run(run())


def test_save_to_db():
    """测试保存到数据库（新方式，只解析和保存1条用于测试）"""
    print("=" * 60)
    print("测试保存到数据库（新方式 - 只解析1条）")
    print("=" * 60)
    
    from app.services.scraper.sources.v2ex import V2EXScraper
    
    async def run():
        scraper = V2EXScraper()
        
        first_job = [None]
        
        def on_job(job, count):
            if count == 1:
                first_job[0] = job
                status = "📝" if job.description and len(job.description) > 50 else "⚠️"
                print(f"  {status} [{count}] {job.title[:35]}... | {job.company or '?'}")
                # 返回True，停止继续爬取
                return True
        
        print("正在爬取1条职位并保存到数据库...")
        print("参数: 只解析第一条，获取后立即停止")
        print("-" * 40)
        
        # 爬取，但只处理第一条
        all_jobs = await scraper.fetch_all_jobs_with_details(
            max_pages=1,
            days_limit=30,
            save_to_db=False,  # 先不自动保存
            on_job_fetched=on_job
        )
        
        # 如果回调没有触发，取第一条
        if not first_job[0] and all_jobs:
            first_job[0] = all_jobs[0]
        
        # 保存第一条
        if first_job[0]:
            test_job = first_job[0]
            print(f"\n准备保存测试职位: {test_job.title}")
            saved_count = await scraper._save_jobs_to_db([test_job])
            
            print(f"\n{'='*60}")
            print(f"✅ 测试完成！")
            print(f"  - 解析职位: 1 个")
            print(f"  - 职位: {test_job.title}")
            print(f"  - 公司: {test_job.company or '未知'}")
            print(f"  - 城市: {test_job.city or '未知'}")
            print(f"  - 来源ID: {test_job.source_id}")
            print(f"  - 保存结果: {saved_count} 条已保存到数据库")
            print(f"{'='*60}")
        else:
            print("\n❌ 没有找到可测试的职位")
        
        await scraper.close()
        return [first_job[0]] if first_job[0] else []
    
    return asyncio.run(run())


def test_query_jobs():
    """测试从数据库查询职位"""
    print("=" * 60)
    print("测试查询数据库中的职位")
    print("=" * 60)
    
    from app.database import SessionLocal
    from app.services.job_service import JobService
    from app.schemas.job import JobSearchParams
    
    db = SessionLocal()
    try:
        # 获取统计
        stats = JobService.get_job_stats(db)
        print(f"\n数据库统计:")
        print(f"  总职位数: {stats['total_jobs']}")
        print(f"  有效职位: {stats['active_jobs']}")
        print(f"  远程职位: {stats['remote_jobs']}")
        print(f"  来源分布: {stats['jobs_by_source']}")
        print(f"  城市分布: {stats['jobs_by_city']}")
        
        if stats['avg_salary_min']:
            print(f"  平均薪资: {stats['avg_salary_min']:.0f} - {stats['avg_salary_max']:.0f}")
        
        # 查询职位列表
        print("\n" + "-" * 40)
        print("最新10个职位:")
        
        params = JobSearchParams(page=1, page_size=10, days=30)
        result = JobService.search_jobs(db, params)
        
        for i, job in enumerate(result['items']):
            print(f"\n【{i+1}】{job.title} @ {job.company}")
            print(f"    城市: {job.city or '未知'} | 来源: {job.source}")
            if job.salary_min and job.salary_max:
                print(f"    薪资: {job.salary_min//1000}k - {job.salary_max//1000}k")
        
        return result
    finally:
        db.close()


def test_salary_parser():
    """测试薪资解析器"""
    print("=" * 60)
    print("测试薪资解析器")
    print("=" * 60)
    
    from app.services.scraper.base import BaseScraper
    
    test_cases = [
        "15-25k",
        "15k-25k",
        "15-25k·14薪",
        "1.5w-2.5w",
        "20-40万/年",
        "面议",
        "8K-15K",
        None,
    ]
    
    print("\n测试用例:")
    print("-" * 40)
    for salary_str in test_cases:
        result = BaseScraper.parse_salary(salary_str)
        print(f"  '{salary_str}' -> min={result[0]}, max={result[1]}, months={result[2]}")


def test_skill_extractor():
    """测试技能提取器"""
    print("=" * 60)
    print("测试技能提取器")
    print("=" * 60)
    
    from app.services.scraper.base import BaseScraper
    
    test_text = """
    职位要求：
    1. 3年以上Python开发经验，熟悉Django或FastAPI框架
    2. 熟悉MySQL、Redis、Elasticsearch
    3. 了解Docker、Kubernetes容器技术
    4. 有分布式系统开发经验优先
    5. 熟悉React或Vue前端框架者优先
    """
    
    print("\n测试文本:")
    print("-" * 40)
    print(test_text)
    
    skills = BaseScraper.extract_skills(test_text)
    print("\n提取到的技能:")
    print(f"  {skills}")


def test_jd_parser():
    """测试 JD 解析功能"""
    print("=" * 60)
    print("测试 JD 解析功能")
    print("=" * 60)
    
    from app.services.jd_parser import get_jd_parser
    
    # 测试用的 JD 文本
    sample_jd = """
关于我们
我们是一家专注于 AI 技术的创业公司，团队来自阿里、字节、腾讯等一线互联网公司。
公司已完成 A 轮融资，规模 50-150 人，氛围轻松，技术驱动。

岗位职责
1. 负责后端服务的设计与开发，包括 API 设计、数据库设计等
2. 参与系统架构设计，保证系统的高可用性和可扩展性
3. 优化系统性能，解决高并发场景下的技术难题
4. 参与技术方案评审，推动技术创新
5. 指导初级工程师，提升团队整体技术水平

任职要求
1. 本科及以上学历，计算机相关专业
2. 3年以上 Java 开发经验，熟悉 Spring Boot、MyBatis 等框架
3. 熟悉 MySQL、Redis 等数据库，有高并发系统经验者优先
4. 良好的代码习惯和文档能力，有开源项目经验者优先
5. 有创业公司经验者优先，能适应快节奏工作环境

福利待遇
- 五险一金，补充商业保险
- 带薪年假 15 天起
- 弹性工作时间，部分岗位可远程
- 免费下午茶、零食饮料
- 定期团建活动
- 技术书籍报销
"""
    
    print("\n原始 JD:")
    print("-" * 60)
    print(sample_jd)
    print("-" * 60)
    
    print("\n开始解析...")
    parser = get_jd_parser()
    result = parser.parse_jd(sample_jd, title="后端开发工程师")
    
    print("\n解析结果:")
    print("=" * 60)
    
    if result["parse_success"]:
        print("\n✅ 解析成功")
    else:
        print("\n❌ 解析失败")
    
    if result["company_intro"]:
        print("\n【公司简介】")
        print("-" * 60)
        print(result["company_intro"])
    else:
        print("\n【公司简介】: 无")
    
    if result["job_requirements"]:
        print("\n【任职要求】")
        print("-" * 60)
        print(result["job_requirements"])
    else:
        print("\n【任职要求】: 无")
    
    if result["job_responsibilities"]:
        print("\n【岗位职责】")
        print("-" * 60)
        print(result["job_responsibilities"])
    else:
        print("\n【岗位职责】: 无")
    
    print("\n" + "=" * 60)
    return result


def test_jd_parser_with_real_job():
    """测试用真实职位的 JD 进行解析"""
    print("=" * 60)
    print("测试用真实职位 JD 进行解析")
    print("=" * 60)
    
    from app.database import SessionLocal
    from app.models.job import Job
    from app.services.jd_parser import get_jd_parser
    
    db = SessionLocal()
    try:
        # 查找一个有 description 但没有解析过的职位
        job = db.query(Job).filter(
            Job.description.isnot(None),
            Job.company_intro.is_(None)
        ).first()
        
        if not job:
            print("\n❌ 数据库中没有找到未解析的职位")
            print("提示: 先运行选项 8 爬取一些职位")
            return None
        
        print(f"\n找到职位: {job.title}")
        print(f"公司: {job.company}")
        print(f"来源: {job.source}")
        print(f"JD 长度: {len(job.description)} 字符")
        
        print("\n原始 JD:")
        print("-" * 60)
        print(job.description[:500] + "..." if len(job.description) > 500 else job.description)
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
    """测试批量解析数据库中的 JD"""
    print("=" * 60)
    print("测试批量解析数据库中的 JD")
    print("=" * 60)
    
    from app.database import SessionLocal
    from app.models.job import Job
    from app.services.jd_parser import get_jd_parser
    
    db = SessionLocal()
    try:
        # 查找未解析的职位
        jobs = db.query(Job).filter(
            Job.description.isnot(None),
            Job.company_intro.is_(None)
        ).all()
        
        if not jobs:
            print("\n❌ 数据库中没有找到未解析的职位")
            print("提示: 先运行选项 8 爬取一些职位")
            return []
        
        print(f"\n找到 {len(jobs)} 个未解析的职位")
        
        parser = get_jd_parser()
        success_count = 0
        failed_count = 0
        
        for i, job in enumerate(jobs, 1):
            print(f"[{i}/{len(jobs)}] 解析: {job.title} @ {job.company}")
            
            result = parser.parse_jd(job.description, title=job.title)
            
            if result["parse_success"]:
                print(f"  ✅ 解析成功")
                success_count += 1
                
                # 显示简短预览
                if result["company_intro"]:
                    preview = result["company_intro"][:50].replace('\n', ' ')
                    print(f"  📝 公司简介: {preview}...")
                if result["job_requirements"]:
                    preview = result["job_requirements"][:50].replace('\n', ' ')
                    print(f"  📝 任职要求: {preview}...")
                if result["job_responsibilities"]:
                    preview = result["job_responsibilities"][:50].replace('\n', ' ')
                    print(f"  📝 岗位职责: {preview}...")
            else:
                print(f"  ❌ 解析失败")
                failed_count += 1
            
            print()
        
        print("=" * 60)
        print(f"批量解析完成")
        print(f"  成功: {success_count}")
        print(f"  失败: {failed_count}")
        print("=" * 60)

        for job in jobs:
            result = parser.parse_jd(job.description, title=job.title)
            if result["parse_success"]:
                job.company_intro = result["company_intro"]
                job.job_requirements = result["job_requirements"]
                job.job_responsibilities = result["job_responsibilities"]
        db.commit()
        print("✅ 已保存到数据库")
        
        return jobs
        
    finally:
        db.close()


def test_full_scrape_preview():
    """完整爬取预览（不保存数据库）- 查看爬取效果"""
    print("=" * 60)
    print("完整爬取预览（列表→详情→去重，不保存）")
    print("=" * 60)
    
    from app.services.scraper.sources.v2ex import V2EXScraper
    
    # 询问爬取参数
    try:
        pages = input("爬取页数 [1-10, 默认2]: ").strip()
        max_pages = int(pages) if pages else 2
        max_pages = min(max(1, max_pages), 10)
    except:
        max_pages = 2
    
    async def run():
        scraper = V2EXScraper()
        
        def on_job(job, count):
            print(f"  ✓ [{count}] {job.title[:40]}... | {job.company or '未知公司'} | JD:{len(job.description or '')}字")
        
        print(f"\n开始爬取，最多 {max_pages} 页...\n")
        
        jobs = await scraper.fetch_all_jobs_with_details(
            max_pages=max_pages,
            days_limit=30,
            save_to_db=False,
            on_job_fetched=on_job
        )
        
        print(f"\n{'='*60}")
        print(f"爬取完成！共 {len(jobs)} 个有效职位")
        print(f"{'='*60}\n")
        
        # 显示统计
        companies = set(j.company for j in jobs if j.company and j.company != "未知公司")
        cities = set(j.city for j in jobs if j.city)
        with_jd = sum(1 for j in jobs if j.description and len(j.description) > 50)
        
        print(f"📊 统计:")
        print(f"  - 涉及公司: {len(companies)} 家")
        print(f"  - 覆盖城市: {len(cities)} 个 ({', '.join(list(cities)[:5])}...)")
        print(f"  - 含完整JD: {with_jd}/{len(jobs)} ({with_jd*100//len(jobs) if jobs else 0}%)")
        
        # 显示部分详情
        print(f"\n📋 部分职位详情:\n")
        for i, job in enumerate(jobs[:5], 1):
            print(f"【{i}】{job.title}")
            print(f"    公司: {job.company or '未知'} | 城市: {job.city or '未知'}")
            print(f"    薪资: {job.salary_raw or '面议'}")
            print(f"    标签: {job.tags[:5] if job.tags else []}")
            print(f"    JD预览: {(job.description or '')[:100].replace(chr(10), ' ')}...")
            print()
        
        await scraper.close()
        return jobs
    
    return asyncio.run(run())


def test_full_scrape_to_db():
    """完整爬取并保存到数据库"""
    print("=" * 60)
    print("完整爬取并保存数据库")
    print("=" * 60)
    
    from app.services.scraper.sources.v2ex import V2EXScraper
    
    # 询问爬取参数
    try:
        pages = input("爬取页数 [1-20, 默认5]: ").strip()
        max_pages = int(pages) if pages else 5
        max_pages = min(max(1, max_pages), 20)
    except:
        max_pages = 5
    
    async def run():
        scraper = V2EXScraper()
        
        job_count = [0]
        def on_job(job, count):
            job_count[0] = count
            status = "📝" if job.description and len(job.description) > 50 else "⚠️"
            print(f"  {status} [{count}] {job.title[:35]}... | {job.company or '?'}")
        
        print(f"\n开始爬取 {max_pages} 页并保存到数据库...\n")
        
        jobs = await scraper.fetch_all_jobs_with_details(
            max_pages=max_pages,
            days_limit=30,
            save_to_db=True,
            on_job_fetched=on_job
        )
        
        print(f"\n{'='*60}")
        print(f"✅ 完成！")
        print(f"  - 爬取职位: {len(jobs)} 个")
        print(f"  - 已保存到数据库（自动去重）")
        print(f"{'='*60}")
        
        await scraper.close()
        return jobs
    
    return asyncio.run(run())


def test_scrape_3_months():
    """抓取最近 3 个月的 V2EX 求职数据并存入数据库"""
    print("=" * 60)
    print("🗓️  抓取最近 3 个月 V2EX 求职数据")
    print("=" * 60)
    
    from app.services.scraper.sources.v2ex import V2EXScraper
    
    # V2EX /go/jobs 每页约 20 条帖子
    # 3 个月约 90 天，假设每天平均 5-10 条新帖，需要爬取约 25-50 页
    # 为了确保覆盖，设置较大的页数限制
    
    async def run():
        scraper = V2EXScraper()
        
        # 统计信息
        stats = {
            "total_fetched": 0,
            "with_jd": 0,
            "with_salary": 0,
            "remote_jobs": 0,
            "cities": set(),
            "companies": set(),
        }
        
        def on_job(job, count):
            stats["total_fetched"] = count
            
            # 统计
            if job.description and len(job.description) > 50:
                stats["with_jd"] += 1
            if job.salary_min or job.salary_max:
                stats["with_salary"] += 1
            if job.is_remote or job.remote_type:
                stats["remote_jobs"] += 1
            if job.city:
                stats["cities"].add(job.city)
            if job.company and job.company != "未知公司":
                stats["companies"].add(job.company)
            
            # 显示进度
            status = "📝" if job.description and len(job.description) > 50 else "⚠️"
            remote_tag = "🏠" if (job.is_remote or job.remote_type) else ""
            salary_info = f"💰{job.salary_raw}" if job.salary_raw else ""
            
            print(f"  {status} [{count}] {job.title[:40]}...")
            print(f"       公司: {job.company or '未知'} | 城市: {job.city or '未知'} {remote_tag} {salary_info}")
        
        print(f"\n📅 时间范围: 最近 90 天（3 个月）")
        print(f"📄 预计爬取: 50+ 页")
        print(f"💾 自动保存到数据库（每 10 条批量写入）")
        print("-" * 60)
        print("开始爬取...\n")
        
        start_time = datetime.now()
        
        jobs = await scraper.fetch_all_jobs_with_details(
            max_pages=100,      # 设置足够大的页数，让 days_limit 来控制停止
            days_limit=90,      # 3 个月 = 90 天
            save_to_db=True,    # 自动保存到数据库
            on_job_fetched=on_job,
            batch_size=10       # 每 10 条批量写入
        )
        
        end_time = datetime.now()
        duration = (end_time - start_time).total_seconds()
        
        print(f"\n{'='*60}")
        print(f"✅ 爬取完成！")
        print(f"{'='*60}")
        print(f"\n📊 统计信息:")
        print(f"  - 总职位数: {len(jobs)}")
        print(f"  - 含完整JD: {stats['with_jd']} ({stats['with_jd']*100//max(len(jobs),1)}%)")
        print(f"  - 含薪资信息: {stats['with_salary']} ({stats['with_salary']*100//max(len(jobs),1)}%)")
        print(f"  - 远程职位: {stats['remote_jobs']}")
        print(f"  - 涉及公司: {len(stats['companies'])} 家")
        print(f"  - 覆盖城市: {len(stats['cities'])} 个")
        print(f"  - 耗时: {duration:.1f} 秒 ({duration/60:.1f} 分钟)")
        
        if stats['cities']:
            print(f"\n🏙️  城市分布: {', '.join(list(stats['cities'])[:15])}...")
        
        # 显示部分职位
        print(f"\n📋 部分职位预览:")
        for i, job in enumerate(jobs[:5], 1):
            print(f"\n【{i}】{job.title}")
            print(f"    公司: {job.company or '未知'}")
            print(f"    城市: {job.city or '未知'}")
            print(f"    薪资: {job.salary_raw or '面议'}")
            print(f"    发布: {job.pub_date}")
        
        await scraper.close()
        return jobs
    
    return asyncio.run(run())


def test_resume_scrape():
    """断点续爬 - 从指定页码开始继续爬取"""
    print("=" * 60)
    print("🔄 断点续爬 - 从指定页码开始")
    print("=" * 60)
    
    from app.services.scraper.sources.v2ex import V2EXScraper
    from urllib.parse import urljoin
    from bs4 import BeautifulSoup
    import httpx
    import re
    from datetime import timedelta
    
    # 获取参数
    try:
        start = input("起始页码 [必填]: ").strip()
        start_page = int(start)
        if start_page < 1:
            print("页码必须大于 0")
            return
    except:
        print("请输入有效的页码")
        return
    
    try:
        end = input("结束页码 [默认: 起始+50]: ").strip()
        end_page = int(end) if end else start_page + 50
    except:
        end_page = start_page + 50
    
    try:
        days = input("天数限制 [默认: 365]: ").strip()
        days_limit = int(days) if days else 365
    except:
        days_limit = 365
    
    async def run():
        scraper = V2EXScraper()
        
        all_jobs = []
        pending_batch = []
        seen_urls = set()
        seen_title_fingerprints = set()
        cutoff_date = datetime.utcnow() - timedelta(days=days_limit)
        
        stats = {
            "total_items": 0,
            "non_job_skipped": 0,
            "title_dup_skipped": 0,
            "db_dup_skipped": 0,
            "detail_failed": 0,
            "saved": 0,
            "old_posts_skipped": 0,
        }
        
        existing_source_ids = scraper._get_existing_source_ids()
        print(f"\n数据库中已有 {len(existing_source_ids)} 个职位")
        print(f"爬取范围: 第 {start_page} 页 -> 第 {end_page} 页")
        print(f"天数限制: {days_limit} 天")
        print("-" * 60)
        
        start_time = datetime.now()
        
        for page in range(start_page, end_page + 1):
            print(f"\n📄 正在爬取第 {page} 页 (进度: {page - start_page + 1}/{end_page - start_page + 1})")
            
            try:
                async with httpx.AsyncClient(
                    headers=scraper.headers,
                    proxies=scraper.proxy_url,
                    timeout=30.0,
                    follow_redirects=True
                ) as client:
                    url = f"{scraper.SOURCE_URL}/go/jobs?p={page}"
                    response = await client.get(url)
                    response.raise_for_status()
                    
                    soup = BeautifulSoup(response.text, "lxml")
                    items = soup.select("div.cell[class*='t_']")
                    
                    print(f"   找到 {len(items)} 个帖子")
                    
                    if not items:
                        print(f"   ⚠️ 第 {page} 页没有内容，可能已到末尾")
                        break
                    
                    page_job_count = 0
                    
                    for item in items:
                        stats["total_items"] += 1
                        
                        try:
                            link = item.select_one("span.item_title a")
                            if not link:
                                link = item.select_one("a.topic-link")
                                if not link:
                                    continue
                            
                            job_url = urljoin(scraper.SOURCE_URL, link.get("href", ""))
                            raw_title = link.get_text(strip=True)
                            
                            source_id = None
                            id_match = re.search(r'/t/(\d+)', job_url)
                            if id_match:
                                source_id = id_match.group(1)
                            
                            if job_url in seen_urls:
                                stats["title_dup_skipped"] += 1
                                continue
                            seen_urls.add(job_url)
                            
                            title_fp = re.sub(r'[\s,，、/／]+', '', raw_title.lower())
                            if title_fp in seen_title_fingerprints:
                                stats["title_dup_skipped"] += 1
                                continue
                            seen_title_fingerprints.add(title_fp)
                            
                            if not scraper._is_job_post(raw_title):
                                stats["non_job_skipped"] += 1
                                continue
                            
                            if source_id and source_id in existing_source_ids:
                                stats["db_dup_skipped"] += 1
                                continue
                            
                            print(f"   📥 获取: {raw_title[:45]}...")
                            detail = await scraper.fetch_job_detail(job_url)
                            
                            if not detail:
                                stats["detail_failed"] += 1
                                continue
                            
                            if detail.pub_date:
                                pub_date_naive = detail.pub_date
                                if pub_date_naive.tzinfo is not None:
                                    pub_date_naive = pub_date_naive.replace(tzinfo=None)
                                if pub_date_naive < cutoff_date:
                                    stats["old_posts_skipped"] += 1
                                    continue
                            
                            all_jobs.append(detail)
                            pending_batch.append(detail)
                            page_job_count += 1
                            
                            if len(pending_batch) >= 5:
                                saved_count = await scraper._save_jobs_to_db(pending_batch)
                                stats["saved"] += saved_count
                                for job in pending_batch:
                                    if job.source_id:
                                        existing_source_ids.add(job.source_id)
                                pending_batch.clear()
                                print(f"   💾 已保存 {saved_count} 条")
                            
                            await asyncio.sleep(1.0)
                            
                        except Exception as e:
                            print(f"   ❌ 处理出错: {e}")
                            continue
                    
                    print(f"   ✅ 第 {page} 页完成: 获取 {page_job_count} 个职位")
                    
            except Exception as e:
                print(f"   ❌ 页面错误: {e}")
                continue
            
            await asyncio.sleep(2.0)
        
        if pending_batch:
            saved_count = await scraper._save_jobs_to_db(pending_batch)
            stats["saved"] += saved_count
            pending_batch.clear()
        
        end_time = datetime.now()
        duration = (end_time - start_time).total_seconds()
        
        print(f"\n{'='*60}")
        print(f"✅ 断点续爬完成！")
        print(f"{'='*60}")
        print(f"\n📊 统计:")
        print(f"  - 扫描帖子: {stats['total_items']}")
        print(f"  - 非招聘跳过: {stats['non_job_skipped']}")
        print(f"  - 重复跳过: {stats['title_dup_skipped']}")
        print(f"  - 数据库重复: {stats['db_dup_skipped']}")
        print(f"  - 旧帖子跳过: {stats['old_posts_skipped']}")
        print(f"  - 详情失败: {stats['detail_failed']}")
        print(f"  - 最终获取: {len(all_jobs)}")
        print(f"  - 保存到数据库: {stats['saved']}")
        print(f"  - 耗时: {duration:.1f} 秒 ({duration/60:.1f} 分钟)")
        
        await scraper.close()
        return all_jobs
    
    return asyncio.run(run())


def test_reparse_v2ex_jobs():
    """重新解析 V2EX 数据 - 多岗位拆分 + 联系方式 + 学历等"""
    print("=" * 60)
    print("🔧 重新解析 V2EX 数据")
    print("=" * 60)
    print("""
功能说明:
  1. 扫描数据库中所有 V2EX 来源的职位
  2. 检测多岗位帖子，拆分成多条记录
  3. 解析联系方式（邮箱、电话、微信）
  4. 解析学历要求
  5. 解析岗位职责、任职要求、公司简介（调用 AI）
  
⚠️  注意: 多岗位拆分会删除原记录，创建新记录
""")
    
    from app.database import SessionLocal
    from app.models.job import Job
    from app.services.multi_position_detector import get_multi_position_detector
    from app.services.contact_extractor import get_contact_extractor
    from app.services.education_parser import get_education_parser
    from app.services.jd_parser import get_jd_parser
    import hashlib
    import json
    
    # 获取参数
    try:
        limit_str = input("处理数量限制 [默认: 全部]: ").strip()
        limit = int(limit_str) if limit_str else None
    except:
        limit = None
    
    parse_jd_ai = input("是否调用 AI 解析 JD（岗位职责/任职要求）? [y/N]: ").strip().lower() == 'y'
    dry_run = input("演练模式（不修改数据库）? [y/N]: ").strip().lower() == 'y'
    
    db = SessionLocal()
    multi_detector = get_multi_position_detector()
    contact_extractor = get_contact_extractor()
    education_parser = get_education_parser()
    jd_parser = get_jd_parser() if parse_jd_ai else None
    
    try:
        # 查询 V2EX 来源的职位
        query = db.query(Job).filter(
            Job.source == 'v2ex',
            Job.description.isnot(None)
        )
        
        if limit:
            query = query.limit(limit)
        
        jobs = query.all()
        
        if not jobs:
            print("\n❌ 没有找到 V2EX 来源的职位")
            return
        
        print(f"\n找到 {len(jobs)} 个 V2EX 职位")
        print("-" * 60)
        
        stats = {
            "total": len(jobs),
            "multi_position_detected": 0,
            "new_jobs_created": 0,
            "original_deleted": 0,
            "contact_updated": 0,
            "education_updated": 0,
            "jd_parsed": 0,
            "skipped": 0,
            "errors": 0,
        }
        
        jobs_to_delete = []
        jobs_to_add = []
        
        for i, job in enumerate(jobs, 1):
            try:
                print(f"\n[{i}/{len(jobs)}] 处理: {job.title[:40]}...")
                
                if not job.description or len(job.description) < 50:
                    print(f"   ⏭️ 跳过: description 太短")
                    stats["skipped"] += 1
                    continue
                
                updated = False
                
                # 1. 检测多岗位
                if multi_detector.detect_multiple_positions(job.description):
                    stats["multi_position_detected"] += 1
                    print(f"   🔀 检测到多岗位帖子")
                    
                    # 创建临时 JobItem 用于拆分
                    from app.services.scraper.base import JobItem
                    temp_job = JobItem(
                        title=job.title,
                        company=job.company,
                        url=job.url,
                        source=job.source,
                        source_id=job.source_id,
                        description=job.description,
                        city=job.city,
                    )
                    
                    positions = multi_detector.split_positions(temp_job, job.description)
                    
                    if len(positions) > 1:
                        print(f"   📋 拆分成 {len(positions)} 个岗位:")
                        
                        for pos_idx, (pos_title, pos_desc) in enumerate(positions):
                            print(f"      - {pos_title[:30]}...")
                            
                            # 为每个岗位创建新记录
                            new_source_id = f"{job.source_id}_pos{pos_idx+1}" if job.source_id else None
                            
                            # 解析这个岗位的联系方式和学历
                            contacts = contact_extractor.extract_all_contacts(pos_desc)
                            education = education_parser.parse_education(pos_desc)
                            
                            # 如果启用 AI 解析
                            jd_result = None
                            if parse_jd_ai and jd_parser:
                                jd_result = jd_parser.parse_jd(pos_desc, title=pos_title)
                            
                            new_job_data = {
                                "title": pos_title,
                                "company": job.company,
                                "url": job.url,
                                "source": job.source,
                                "source_id": new_source_id,
                                "url_hash": hashlib.md5(f"{job.url}_{pos_idx}".encode()).hexdigest(),
                                "description": pos_desc,
                                "city": job.city,
                                "salary_min": job.salary_min,
                                "salary_max": job.salary_max,
                                "salary_raw": job.salary_raw,
                                "is_remote": job.is_remote,
                                "pub_date": job.pub_date,
                                "contact_email": contacts.get("contact_email"),
                                "contact_phone": contacts.get("contact_phone"),
                                "contact_wechat": contacts.get("contact_wechat"),
                                "education_required": education,
                            }
                            
                            if jd_result and jd_result.get("parse_success"):
                                new_job_data["company_intro"] = jd_result.get("company_intro")
                                new_job_data["job_requirements"] = jd_result.get("job_requirements")
                                new_job_data["job_responsibilities"] = jd_result.get("job_responsibilities")
                            
                            jobs_to_add.append(new_job_data)
                            stats["new_jobs_created"] += 1
                        
                        # 标记原记录待删除
                        jobs_to_delete.append(job.id)
                        stats["original_deleted"] += 1
                        continue  # 跳过后续处理，因为已经拆分了
                
                # 2. 解析联系方式（如果没有）
                if not job.contact_email and not job.contact_phone and not job.contact_wechat:
                    contacts = contact_extractor.extract_all_contacts(job.description)
                    if any(contacts.values()):
                        if not dry_run:
                            job.contact_email = contacts.get("contact_email")
                            job.contact_phone = contacts.get("contact_phone")
                            job.contact_wechat = contacts.get("contact_wechat")
                        stats["contact_updated"] += 1
                        updated = True
                        contact_info = []
                        if contacts.get("contact_email"):
                            contact_info.append(f"邮箱={contacts['contact_email'][:20]}")
                        if contacts.get("contact_phone"):
                            contact_info.append(f"电话={contacts['contact_phone']}")
                        if contacts.get("contact_wechat"):
                            contact_info.append(f"微信={contacts['contact_wechat']}")
                        print(f"   📧 提取联系方式: {', '.join(contact_info)}")
                
                # 3. 解析学历（如果没有）
                if not job.education_required:
                    education = education_parser.parse_education(job.description)
                    if education:
                        if not dry_run:
                            job.education_required = education
                        stats["education_updated"] += 1
                        updated = True
                        print(f"   🎓 提取学历: {education}")
                
                # 4. AI 解析 JD（如果启用且没有解析过）
                if parse_jd_ai and jd_parser:
                    if not job.company_intro and not job.job_requirements and not job.job_responsibilities:
                        jd_result = jd_parser.parse_jd(job.description, title=job.title)
                        if jd_result.get("parse_success"):
                            if not dry_run:
                                job.company_intro = jd_result.get("company_intro")
                                job.job_requirements = jd_result.get("job_requirements")
                                job.job_responsibilities = jd_result.get("job_responsibilities")
                            stats["jd_parsed"] += 1
                            updated = True
                            print(f"   🤖 AI 解析 JD 成功")
                
                if updated:
                    print(f"   ✅ 已更新")
                else:
                    print(f"   ⏭️ 无需更新")
                
            except Exception as e:
                print(f"   ❌ 错误: {e}")
                stats["errors"] += 1
                continue
        
        # 执行数据库操作
        if not dry_run:
            print("\n" + "-" * 60)
            print("正在写入数据库...")
            
            # 删除原记录（多岗位拆分的）
            if jobs_to_delete:
                db.query(Job).filter(Job.id.in_(jobs_to_delete)).delete(synchronize_session=False)
                print(f"   🗑️ 删除 {len(jobs_to_delete)} 条原记录")
            
            # 添加新记录（多岗位拆分的）
            for job_data in jobs_to_add:
                new_job = Job(**job_data)
                db.add(new_job)
            if jobs_to_add:
                print(f"   ➕ 添加 {len(jobs_to_add)} 条新记录")
            
            # 提交所有修改（包括普通更新的联系方式、学历、JD解析）
            db.commit()
            
            updated_count = stats["contact_updated"] + stats["education_updated"] + stats["jd_parsed"]
            if updated_count > 0:
                print(f"   📝 更新 {updated_count} 条现有记录")
            
            print("   ✅ 数据库更新完成")
        else:
            print("\n" + "-" * 60)
            print("⚠️ 演练模式，未修改数据库")
        
        # 统计输出
        print(f"\n{'='*60}")
        print(f"📊 处理统计:")
        print(f"{'='*60}")
        print(f"  - 总职位数: {stats['total']}")
        print(f"  - 多岗位检测: {stats['multi_position_detected']}")
        print(f"  - 新建记录: {stats['new_jobs_created']}")
        print(f"  - 删除原记录: {stats['original_deleted']}")
        print(f"  - 联系方式更新: {stats['contact_updated']}")
        print(f"  - 学历更新: {stats['education_updated']}")
        print(f"  - JD 解析: {stats['jd_parsed']}")
        print(f"  - 跳过: {stats['skipped']}")
        print(f"  - 错误: {stats['errors']}")
        print(f"{'='*60}")
        
        return stats
        
    finally:
        db.close()


def main():
    """主菜单"""
    print("\n" + "=" * 60)
    print("JobPal 爬虫测试工具")
    print("=" * 60)
    print("""
选择要运行的测试:

  1. 测试 V2EX 列表解析（不入库，快速）
  2. 测试抓取单个职位详情
  3. 测试保存到数据库（新方式，只保存1条）
  4. 测试查询数据库
  5. 测试薪资解析器
  6. 测试技能提取器
  
  ───────────────────────────────
  7. 🚀 完整爬取预览（列表→详情，不保存）
  8. 💾 完整爬取并保存数据库 ⚠️
  
  ───────────────────────────────
  9. 🤖 测试 JD 解析功能（示例文本）
  10. 🔍 测试真实职位 JD 解析
  11. 📦 批量解析数据库中的 JD
  
  ───────────────────────────────
  12. 🗓️  抓取最近 3 个月 V2EX 数据 ⚠️
  13. 🔄 断点续爬（从指定页码开始）⚠️
  14. 🔧 重新解析 V2EX 数据（多岗位拆分+联系方式+学历）⚠️
  
  0. 退出
""")
    
    while True:
        try:
            choice = input("请选择 [0-14]: ").strip()
            
            if choice == "0":
                print("退出")
                break
            elif choice == "1":
                test_v2ex_scraper()
            elif choice == "2":
                test_v2ex_detail()
            elif choice == "3":
                confirm = input("这会写入数据库，确认? [y/N]: ").strip().lower()
                if confirm == 'y':
                    test_save_to_db()
                else:
                    print("已取消")
            elif choice == "4":
                test_query_jobs()
            elif choice == "5":
                test_salary_parser()
            elif choice == "6":
                test_skill_extractor()
            elif choice == "7":
                test_full_scrape_preview()
            elif choice == "8":
                confirm = input("这会爬取并写入数据库，确认? [y/N]: ").strip().lower()
                if confirm == 'y':
                    test_full_scrape_to_db()
                else:
                    print("已取消")
            elif choice == "9":
                test_jd_parser()
            elif choice == "10":
                test_jd_parser_with_real_job()
            elif choice == "11":
                test_batch_parse_jds()
            elif choice == "12":
                print("\n⚠️  注意: 这将爬取最近 3 个月的所有 V2EX 求职数据")
                print("   预计耗时: 30-60 分钟（取决于网络和数据量）")
                print("   数据将自动保存到数据库\n")
                confirm = input("确认开始? [y/N]: ").strip().lower()
                if confirm == 'y':
                    test_scrape_3_months()
                else:
                    print("已取消")
            elif choice == "13":
                print("\n🔄 断点续爬 - 用于爬虫中断后从指定页码继续")
                print("   数据将自动保存到数据库\n")
                confirm = input("确认开始? [y/N]: ").strip().lower()
                if confirm == 'y':
                    test_resume_scrape()
                else:
                    print("已取消")
            elif choice == "14":
                print("\n🔧 重新解析 V2EX 数据")
                print("   - 多岗位拆分（会删除原记录，创建新记录）")
                print("   - 解析联系方式、学历")
                print("   - 可选: AI 解析岗位职责/任职要求\n")
                confirm = input("确认开始? [y/N]: ").strip().lower()
                if confirm == 'y':
                    test_reparse_v2ex_jobs()
                else:
                    print("已取消")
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
            test_v2ex_scraper()
        elif arg == "2" or arg == "detail":
            test_v2ex_detail()
        elif arg == "3" or arg == "save":
            test_save_to_db()
        elif arg == "4" or arg == "query":
            test_query_jobs()
        elif arg == "5" or arg == "salary":
            test_salary_parser()
        elif arg == "6" or arg == "skill":
            test_skill_extractor()
        elif arg == "7" or arg == "full" or arg == "preview":
            test_full_scrape_preview()
        elif arg == "8" or arg == "fullsave":
            test_full_scrape_to_db()
        elif arg == "9" or arg == "jd":
            test_jd_parser()
        elif arg == "10" or arg == "jdreal":
            test_jd_parser_with_real_job()
        elif arg == "11" or arg == "jdbatch":
            test_batch_parse_jds()
        elif arg == "12" or arg == "3months":
            test_scrape_3_months()
        elif arg == "13" or arg == "resume":
            test_resume_scrape()
        elif arg == "14" or arg == "reparse":
            test_reparse_v2ex_jobs()
        else:
            print(f"未知参数: {arg}")
            print("可用: 1/scrape, 2/detail, 3/save, 4/query, 5/salary, 6/skill, 7/full, 8/fullsave, 9/jd, 10/jdreal, 11/jdbatch, 12/3months, 13/resume, 14/reparse")
    else:
        main()

