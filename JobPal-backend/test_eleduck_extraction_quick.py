#!/usr/bin/env python3
"""
快速测试电鸭职位提取（不需要实际爬取）
"""
import sys
import asyncio
sys.path.insert(0, '.')

from app.services.scraper.sources.eleduck_playwright import EleduckPlaywrightScraper

async def test_extraction():
    """测试职位提取逻辑"""
    scraper = EleduckPlaywrightScraper()
    
    # 模拟从详情页提取的数据
    test_details = [
        {
            'title': '精选职位推荐【免费推荐/全职远程】20-45K/高级Android系统开发工程师 (ARM虚拟化/云手机底层)/SaaS 技术服务初创团队',
            'description': '我们是一家专注于赋能跨境电商的 SaaS 技术服务初创团队...',
            'contact_info': {},
            'company_website': None,
            'application_link': None,
            'tags': ['远程', '全职'],
            'pub_date': None,
            'author': 'Kari',
        },
        {
            'title': '社区帖子招聘【急招/全职】UPay 金融科技有限公司｜Flutter IOS开发工程师｜提供补贴',
            'description': 'UPay金融科技有限公司作为区块链支付领域的领先创新者...',
            'contact_info': {},
            'company_website': None,
            'application_link': None,
            'tags': ['全职', '急招'],
            'pub_date': None,
            'author': 'Hr Miranda',
        },
        {
            'title': '简历智能匹配【全职坐班】18-26k/月 | 客户端开发（Flutter） /海外社交类软件',
            'description': '杭州出海社交类公司，拱墅西湖，从事社交行业6年左右...',
            'contact_info': {},
            'company_website': None,
            'application_link': None,
            'tags': ['全职', '坐班'],
            'pub_date': None,
            'author': '111',
        },
    ]
    
    print("=" * 80)
    print("电鸭职位提取测试")
    print("=" * 80)
    
    for i, detail in enumerate(test_details, 1):
        # 先提取职位名称和公司名
        job_title, company_name = scraper._extract_job_title_and_company(
            detail['title'], 
            detail['description']
        )
        
        # 添加到 detail 中
        detail['job_title'] = job_title
        detail['company_name'] = company_name
        
        # 转换为 JobItem
        job_item = scraper._parse_detail_to_job(detail, f'https://eleduck.com/posts/test{i}')
        
        print(f"\n【职位 {i}】")
        print(f"原始标题: {detail['title']}")
        print(f"提取职位: {job_item.title}")
        print(f"提取公司: {job_item.company}")
        print(f"城市: {job_item.city or '(未提取到)'}")
        print(f"薪资: {job_item.salary_raw or '(未提取到)'}")
        print(f"远程: {'是' if job_item.is_remote else '否'}")
        print("-" * 80)
    
    print("\n✅ 测试完成！")

if __name__ == "__main__":
    asyncio.run(test_extraction())
