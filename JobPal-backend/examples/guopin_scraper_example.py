"""
国聘网爬虫使用示例

展示如何使用国聘网爬虫获取职位信息
"""
import asyncio
import sys
from pathlib import Path

# 添加项目根目录到路径
project_root = Path(__file__).parent.parent
sys.path.insert(0, str(project_root))

from loguru import logger
from app.services.scraper.factory import ScraperFactory


async def example_1_basic():
    """示例1: 基本使用 - 获取职位列表"""
    print("\n" + "=" * 80)
    print("示例1: 基本使用 - 获取职位列表")
    print("=" * 80)
    
    # 创建爬虫实例
    scraper = ScraperFactory.create("guopin")
    
    try:
        # 获取第一页职位
        jobs = await scraper.fetch_job_list(page=1)
        
        print(f"\n找到 {len(jobs)} 个职位\n")
        
        # 显示前3个职位
        for i, job in enumerate(jobs[:3], 1):
            print(f"职位 {i}:")
            print(f"  标题: {job.title}")
            print(f"  公司: {job.company}")
            print(f"  城市: {job.city}")
            print(f"  薪资: {job.salary_raw}")
            print(f"  URL: {job.url}")
            print()
    
    finally:
        await scraper.close()


async def example_2_keyword_search():
    """示例2: 关键词搜索"""
    print("\n" + "=" * 80)
    print("示例2: 关键词搜索")
    print("=" * 80)
    
    scraper = ScraperFactory.create("guopin")
    
    try:
        # 搜索 Python 相关职位
        print("\n搜索关键词: Python")
        jobs = await scraper.fetch_job_list(keyword="Python", page=1)
        
        print(f"找到 {len(jobs)} 个相关职位\n")
        
        for i, job in enumerate(jobs[:3], 1):
            print(f"{i}. {job.title} @ {job.company}")
            print(f"   城市: {job.city} | 薪资: {job.salary_raw}")
            print()
    
    finally:
        await scraper.close()


async def example_3_city_filter():
    """示例3: 城市筛选"""
    print("\n" + "=" * 80)
    print("示例3: 城市筛选")
    print("=" * 80)
    
    scraper = ScraperFactory.create("guopin")
    
    try:
        # 搜索北京的职位
        print("\n搜索城市: 北京")
        jobs = await scraper.fetch_job_list(city="北京", page=1)
        
        print(f"找到 {len(jobs)} 个职位\n")
        
        for i, job in enumerate(jobs[:3], 1):
            print(f"{i}. {job.title} @ {job.company}")
            print(f"   薪资: {job.salary_raw}")
            print()
    
    finally:
        await scraper.close()


async def example_4_combined_search():
    """示例4: 组合搜索"""
    print("\n" + "=" * 80)
    print("示例4: 组合搜索 - Python + 北京")
    print("=" * 80)
    
    scraper = ScraperFactory.create("guopin")
    
    try:
        # 搜索北京的 Python 职位
        jobs = await scraper.fetch_job_list(
            keyword="Python",
            city="北京",
            page=1
        )
        
        print(f"\n找到 {len(jobs)} 个符合条件的职位\n")
        
        for i, job in enumerate(jobs[:5], 1):
            print(f"{i}. {job.title}")
            print(f"   公司: {job.company}")
            print(f"   城市: {job.city}")
            print(f"   薪资: {job.salary_raw}")
            if job.salary_min and job.salary_max:
                print(f"   薪资范围: {job.salary_min:,}-{job.salary_max:,} 元/月")
            print()
    
    finally:
        await scraper.close()


async def example_5_job_detail():
    """示例5: 获取职位详情"""
    print("\n" + "=" * 80)
    print("示例5: 获取职位详情")
    print("=" * 80)
    
    scraper = ScraperFactory.create("guopin")
    
    try:
        # 先获取职位列表
        print("\n获取职位列表...")
        jobs = await scraper.fetch_job_list(keyword="Python", page=1)
        
        if not jobs:
            print("没有找到职位")
            return
        
        # 获取第一个职位的详情
        job = jobs[0]
        print(f"\n获取职位详情: {job.title}")
        
        if job.url:
            detail = await scraper.fetch_job_detail(job.url)
            
            if detail:
                print("\n职位详细信息:")
                print(f"  标题: {detail.title}")
                print(f"  公司: {detail.company}")
                print(f"  城市: {detail.city}")
                print(f"  薪资: {detail.salary_raw}")
                print(f"  学历要求: {detail.education_required or '不限'}")
                print(f"  经验要求: {detail.experience_required or '不限'}")
                print(f"  公司规模: {detail.company_size or '未知'}")
                print(f"  公司行业: {detail.company_industry or '未知'}")
                
                if detail.skills:
                    print(f"  技能标签: {', '.join(detail.skills[:10])}")
                
                if detail.description:
                    print(f"\n  职位描述:")
                    print(f"  {detail.description[:200]}...")
            else:
                print("职位详情获取失败")
        else:
            print("职位没有详情URL")
    
    finally:
        await scraper.close()


async def example_6_batch_scrape():
    """示例6: 批量爬取多页"""
    print("\n" + "=" * 80)
    print("示例6: 批量爬取多页")
    print("=" * 80)
    
    scraper = ScraperFactory.create("guopin")
    
    try:
        all_jobs = []
        
        # 爬取前3页
        for page in range(1, 4):
            print(f"\n爬取第 {page} 页...")
            jobs = await scraper.fetch_job_list(keyword="Java", page=page)
            all_jobs.extend(jobs)
            print(f"  获取到 {len(jobs)} 个职位")
        
        print(f"\n总计获取 {len(all_jobs)} 个职位")
        
        # 统计信息
        cities = {}
        for job in all_jobs:
            if job.city:
                cities[job.city] = cities.get(job.city, 0) + 1
        
        print("\n城市分布:")
        for city, count in sorted(cities.items(), key=lambda x: x[1], reverse=True)[:5]:
            print(f"  {city}: {count} 个职位")
    
    finally:
        await scraper.close()


async def example_7_save_to_database():
    """示例7: 保存到数据库"""
    print("\n" + "=" * 80)
    print("示例7: 保存到数据库")
    print("=" * 80)
    
    scraper = ScraperFactory.create("guopin")
    
    try:
        # 获取职位
        jobs = await scraper.fetch_job_list(keyword="Python", page=1)
        
        print(f"\n获取到 {len(jobs)} 个职位")
        
        # 这里演示如何转换为字典格式（用于保存到数据库）
        print("\n职位数据格式示例:")
        if jobs:
            job_dict = jobs[0].to_dict()
            print(f"  标题: {job_dict['title']}")
            print(f"  公司: {job_dict['company']}")
            print(f"  来源: {job_dict['source']}")
            print(f"  城市: {job_dict['city']}")
            print(f"  薪资范围: {job_dict['salary_min']}-{job_dict['salary_max']}")
            
            # 实际保存到数据库的代码（需要取消注释）
            # from app.services.job_service import JobService
            # job_service = JobService()
            # for job in jobs:
            #     await job_service.save_job(job)
            # print(f"\n已保存 {len(jobs)} 个职位到数据库")
    
    finally:
        await scraper.close()


async def main():
    """运行所有示例"""
    print("=" * 80)
    print("国聘网爬虫使用示例")
    print("=" * 80)
    
    examples = [
        ("基本使用", example_1_basic),
        ("关键词搜索", example_2_keyword_search),
        ("城市筛选", example_3_city_filter),
        ("组合搜索", example_4_combined_search),
        ("获取详情", example_5_job_detail),
        ("批量爬取", example_6_batch_scrape),
        ("保存数据", example_7_save_to_database),
    ]
    
    print("\n可用示例:")
    for i, (name, _) in enumerate(examples, 1):
        print(f"  {i}. {name}")
    
    print("\n选择要运行的示例 (1-7, 0=全部):")
    try:
        choice = input("> ").strip()
        
        if choice == "0":
            # 运行所有示例
            for name, func in examples:
                await func()
                await asyncio.sleep(2)  # 间隔2秒
        elif choice.isdigit() and 1 <= int(choice) <= len(examples):
            # 运行选定的示例
            name, func = examples[int(choice) - 1]
            await func()
        else:
            print("无效的选择")
    
    except KeyboardInterrupt:
        print("\n\n已取消")
    except Exception as e:
        logger.error(f"运行示例时出错: {e}", exc_info=True)


if __name__ == "__main__":
    # 配置日志
    logger.remove()
    logger.add(
        sys.stdout,
        format="<green>{time:HH:mm:ss}</green> | <level>{level: <8}</level> | <level>{message}</level>",
        level="INFO"
    )
    
    # 运行示例
    asyncio.run(main())
