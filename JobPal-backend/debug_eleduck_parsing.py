#!/usr/bin/env python3
"""
Debug script to check what data is available from eleduck and how it's being parsed.
"""
import asyncio
import sys
from pathlib import Path

# 添加项目路径
sys.path.insert(0, str(Path(__file__).parent))

print("Starting debug script...", flush=True)

try:
    from app.services.scraper.sources.eleduck_playwright import EleduckPlaywrightScraper
    print("Import successful", flush=True)
except Exception as e:
    print(f"Import failed: {e}", flush=True)
    import traceback
    traceback.print_exc()
    sys.exit(1)


async def test_detail_page():
    """测试详情页解析"""
    scraper = EleduckPlaywrightScraper(headless=True)
    
    # 测试几个不同类型的帖子
    test_urls = [
        # Job #2: 年薪¥20-40W - 薪资解析错误的帖子
        "https://eleduck.com/tposts/5Bf0b0",
        # Job #23: web3测试工程师（钱包方向） - 有薪资 15-25k
        "https://eleduck.com/posts/K7fn0l",
        # Job #1: 精选职位推荐【免费推荐/全职远程】20-45K
        "https://eleduck.com/tposts/98fnqW",
    ]
    
    try:
        await scraper._init_browser()
        
        for url in test_urls:
            print(f"\n{'='*60}")
            print(f"测试URL: {url}")
            print('='*60)
            
            # 创建新页面
            page = await scraper.context.new_page()
            
            try:
                # 访问页面
                await page.goto(url, wait_until='domcontentloaded', timeout=30000)
                await asyncio.sleep(2)
                
                # 获取原始标题
                h1_elements = await page.query_selector_all('h1')
                raw_title = ""
                if h1_elements:
                    raw_title = await h1_elements[0].inner_text()
                print(f"\n[原始标题]:\n{raw_title}")
                
                # 获取完整描述
                body_elements = await page.query_selector_all('[class*="body"]')
                raw_description = ""
                if body_elements:
                    raw_description = await body_elements[0].inner_text()
                print(f"\n[原始描述] (前800字):\n{raw_description[:800]}")
                
                # 提取详情
                detail = await scraper._extract_job_detail(page, url)
                
                if detail:
                    print(f"\n[解析结果]:")
                    print(f"  title: {detail.get('title')}")
                    print(f"  job_title: {detail.get('job_title')}")
                    print(f"  company_name: {detail.get('company_name')}")
                    print(f"  tags: {detail.get('tags')}")
                    print(f"  contact_info: {detail.get('contact_info')}")
                    print(f"  company_website: {detail.get('company_website')}")
                    print(f"  application_link: {detail.get('application_link')}")
                    print(f"  pub_date: {detail.get('pub_date')}")
                    print(f"  author: {detail.get('author')}")
                    
                    # 测试薪资解析
                    text = raw_title + " " + raw_description[:1000]
                    salary_info = scraper._extract_salary(text)
                    print(f"\n[薪资解析]:")
                    print(f"  输入文本(前200字): {text[:200]}")
                    print(f"  解析结果: {salary_info}")
                    
                    # 测试城市提取
                    city = scraper._extract_city_from_text(text)
                    print(f"\n[城市提取]:")
                    print(f"  解析结果: {city}")
                    
                    # 测试技能提取
                    skills = scraper.extract_skills(text)
                    print(f"\n[技能提取]:")
                    print(f"  解析结果: {skills}")
                    
                    # 解析成JobItem
                    job = scraper._parse_detail_to_job(detail, url)
                    print(f"\n[最终JobItem]:")
                    print(f"  title: {job.title}")
                    print(f"  company: {job.company}")
                    print(f"  city: {job.city}")
                    print(f"  salary_min: {job.salary_min}")
                    print(f"  salary_max: {job.salary_max}")
                    print(f"  salary_raw: {job.salary_raw}")
                    print(f"  salary_currency: {job.salary_currency}")
                    print(f"  is_remote: {job.is_remote}")
                    print(f"  skills: {job.skills}")
                    print(f"  contact_email: {job.contact_email}")
                    print(f"  contact_wechat: {job.contact_wechat}")
                    print(f"  contact_phone: {job.contact_phone}")
                
                # 检查页面上是否有联系方式
                page_text = await page.inner_text('body')
                
                # 检查邮箱
                import re
                emails = re.findall(r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Z|a-z]{2,}\b', page_text)
                print(f"\n[页面中的邮箱]: {emails if emails else '无'}")
                
                # 检查微信
                wechat_matches = re.findall(r'微信[：:]\s*([A-Za-z0-9_-]+)', page_text)
                print(f"[页面中的微信]: {wechat_matches if wechat_matches else '无'}")
                
                # 检查经验要求
                exp_matches = re.findall(r'(\d+[-~到至]\d+年|[\d]+年以上|不限经验|应届)', page_text)
                print(f"[页面中的经验要求]: {exp_matches if exp_matches else '无'}")
                
                # 检查学历要求
                edu_matches = re.findall(r'(本科|硕士|博士|大专|学历不限|不限学历)', page_text)
                print(f"[页面中的学历要求]: {edu_matches if edu_matches else '无'}")
                
            finally:
                await page.close()
            
            await asyncio.sleep(2)  # 避免请求过快
    
    except Exception as e:
        print(f"错误: {e}")
        import traceback
        traceback.print_exc()
    
    finally:
        await scraper.close()


if __name__ == "__main__":
    asyncio.run(test_detail_page())

