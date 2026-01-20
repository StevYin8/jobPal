#!/usr/bin/env python3
"""
电鸭完整提取测试 - 测试职位名称、公司名和多货币薪资
"""
import sys
import asyncio
sys.path.insert(0, '.')

from app.services.scraper.sources.eleduck_playwright import EleduckPlaywrightScraper

async def test_complete_extraction():
    """测试完整的职位提取流程"""
    scraper = EleduckPlaywrightScraper()
    
    # 模拟从详情页提取的数据（基于实际电鸭数据）
    test_cases = [
        {
            'title': '精选职位推荐【免费推荐/全职远程】20-45K/高级Android系统开发工程师 (ARM虚拟化/云手机底层)/SaaS 技术服务初创团队',
            'description': '我们是一家专注于赋能跨境电商的 SaaS 技术服务初创团队...',
            'expected': {
                'job_title': '高级Android系统开发工程师 (ARM虚拟化/云手机底层)',
                'company': 'SaaS 技术服务初创团队',
                'salary_min': 20000,
                'salary_max': 45000,
                'currency': 'CNY',
            }
        },
        {
            'title': '精选职位推荐【免费推荐/全职远程】4000-6000U/测试工程师（DEX技术向）/交易所',
            'description': '必须要做过 1 年以上智能合约测试...',
            'expected': {
                'job_title': '测试工程师（DEX技术向）',
                'company': '交易所',
                'salary_min': 4000,
                'salary_max': 6000,
                'currency': 'USD',
            }
        },
        {
            'title': '精选职位推荐【免费推荐/全职远程】$2500-$3000/设计师/人工智能电商工具平台',
            'description': '我们是一个由顶级风投投资的人工智能电商工具平台...',
            'expected': {
                'job_title': '设计师',
                'company': '人工智能电商工具平台',
                'salary_min': 2500,
                'salary_max': 3000,
                'currency': 'USD',
            }
        },
        {
            'title': '社区帖子招聘【急招/全职】UPay 金融科技有限公司｜Flutter IOS开发工程师｜提供补贴',
            'description': 'UPay金融科技有限公司作为区块链支付领域的领先创新者...',
            'expected': {
                'job_title': 'Flutter IOS开发工程师',
                'company': 'UPay 金融科技有限公司',
                'salary_min': None,
                'salary_max': None,
                'currency': 'CNY',
            }
        },
        {
            'title': '简历智能匹配【全职坐班】18-26k/月 | 客户端开发（Flutter） /海外社交类软件',
            'description': '杭州出海社交类公司，拱墅西湖...',
            'expected': {
                'job_title': '客户端开发（Flutter）',
                'company': '海外社交类软件',
                'salary_min': 18000,
                'salary_max': 26000,
                'currency': 'CNY',
            }
        },
    ]
    
    print("=" * 100)
    print("电鸭完整提取测试")
    print("=" * 100)
    
    passed = 0
    failed = 0
    
    for i, test_case in enumerate(test_cases, 1):
        title = test_case['title']
        description = test_case['description']
        expected = test_case['expected']
        
        # 提取职位名称和公司名
        job_title, company_name = scraper._extract_job_title_and_company(title, description)
        
        # 提取薪资
        salary_info = scraper._extract_salary(title + " " + description)
        
        # 检查结果
        checks = {
            '职位名称': job_title == expected['job_title'],
            '公司名': company_name == expected['company'],
            '最低薪资': salary_info.get('min') == expected['salary_min'],
            '最高薪资': salary_info.get('max') == expected['salary_max'],
            '货币': salary_info.get('currency') == expected['currency'],
        }
        
        all_passed = all(checks.values())
        status = "✅" if all_passed else "❌"
        
        if all_passed:
            passed += 1
        else:
            failed += 1
        
        print(f"\n{status} 【测试 {i}】")
        print(f"原始标题: {title[:80]}...")
        print(f"\n提取结果:")
        print(f"  职位: {job_title} {'✅' if checks['职位名称'] else '❌'}")
        print(f"  公司: {company_name or '(未提取到)'} {'✅' if checks['公司名'] else '❌'}")
        
        if salary_info.get('min') and salary_info.get('max'):
            currency_symbol = {'USD': '$', 'EUR': '€', 'CNY': '¥'}.get(salary_info.get('currency'), '')
            print(f"  薪资: {currency_symbol}{salary_info.get('min'):,}-{currency_symbol}{salary_info.get('max'):,} {salary_info.get('currency')} {'✅' if checks['最低薪资'] and checks['最高薪资'] and checks['货币'] else '❌'}")
        else:
            print(f"  薪资: 未提供 {'✅' if expected['salary_min'] is None else '❌'}")
        
        if not all_passed:
            print(f"\n  期望结果:")
            print(f"  职位: {expected['job_title']}")
            print(f"  公司: {expected['company']}")
            if expected['salary_min'] and expected['salary_max']:
                currency_symbol = {'USD': '$', 'EUR': '€', 'CNY': '¥'}.get(expected['currency'], '')
                print(f"  薪资: {currency_symbol}{expected['salary_min']:,}-{currency_symbol}{expected['salary_max']:,} {expected['currency']}")
        
        print("-" * 100)
    
    print(f"\n{'=' * 100}")
    print(f"测试结果: {passed} 通过, {failed} 失败")
    print(f"{'=' * 100}")
    
    if failed == 0:
        print("\n🎉 所有测试通过！电鸭职位提取功能完美运行！")
    else:
        print(f"\n⚠️  有 {failed} 个测试失败，需要进一步优化。")

if __name__ == "__main__":
    asyncio.run(test_complete_extraction())
