#!/usr/bin/env python3
"""
测试职位名称和公司名提取逻辑
"""
import sys
sys.path.insert(0, '.')

from app.services.scraper.sources.eleduck_playwright import EleduckPlaywrightScraper

# 测试用例
test_cases = [
    {
        "title": "精选职位推荐【免费推荐/全职远程】20-45K/高级Android系统开发工程师 (ARM虚拟化/云手机底层)/SaaS 技术服务初创团队",
        "description": "",
    },
    {
        "title": "精选职位推荐【全职远程】年薪¥20-40W/Founding商务负责人/共享算力方向",
        "description": "",
    },
    {
        "title": "社区帖子招聘招直播切片剪辑",
        "description": "",
    },
    {
        "title": "简历智能匹配【全职坐班】18-26k/月 | 客户端开发（Flutter） /海外社交类软件",
        "description": "",
    },
    {
        "title": "简历智能匹配【招事业共建者，公司直聘，非中介】招募全栈工程师/IOT物联网工程师+API",
        "description": "",
    },
    {
        "title": "社区帖子招聘【急招/全职】UPay 金融科技有限公司｜Flutter IOS开发工程师｜提供补贴",
        "description": "",
    },
]

def main():
    scraper = EleduckPlaywrightScraper()
    
    print("=" * 80)
    print("职位名称和公司名提取测试")
    print("=" * 80)
    
    for i, test_case in enumerate(test_cases, 1):
        title = test_case["title"]
        description = test_case["description"]
        
        job_title, company_name = scraper._extract_job_title_and_company(title, description)
        
        print(f"\n【测试 {i}】")
        print(f"原始标题: {title}")
        print(f"提取职位: {job_title or '(未提取到)'}")
        print(f"提取公司: {company_name or '(未提取到)'}")
        print("-" * 80)

if __name__ == "__main__":
    main()
