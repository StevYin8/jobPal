#!/usr/bin/env python3
"""
测试官方投递链接提取功能
"""
import sys
import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from app.services.application_link_extractor import get_application_link_extractor

def test_application_link_extraction():
    print("=" * 80)
    print("测试官方投递链接提取")
    print("=" * 80)
    
    extractor = get_application_link_extractor()
    
    test_cases = [
        {
            "name": "Boss直聘链接",
            "description": "投递方式：请通过 Boss直聘 https://www.zhipin.com/job_detail/123456.html 投递简历",
            "expected": "zhipin.com"
        },
        {
            "name": "金数据表单",
            "description": "请填写申请表：https://jinshuju.net/f/abc123 我们会尽快联系您",
            "expected": "jinshuju.net"
        },
        {
            "name": "公司招聘页面",
            "description": "更多信息请访问：https://company.com/careers/backend-engineer 欢迎投递",
            "expected": "careers"
        },
        {
            "name": "Greenhouse ATS",
            "description": "Apply here: https://boards.greenhouse.io/company/jobs/123456",
            "expected": "greenhouse.io"
        },
        {
            "name": "拉勾网",
            "description": "职位详情：https://www.lagou.com/jobs/123456.html",
            "expected": "lagou.com"
        },
        {
            "name": "问卷星",
            "description": "简历投递：https://www.wjx.cn/vm/abc123.aspx",
            "expected": "wjx.cn"
        },
        {
            "name": "多个链接（应选招聘平台）",
            "description": """
                公司官网：https://company.com
                GitHub: https://github.com/company
                投递链接：https://www.zhipin.com/job_detail/123.html
            """,
            "expected": "zhipin.com"
        },
        {
            "name": "只有邮箱（无链接）",
            "description": "投递邮箱：jobs@example.com 期待您的加入",
            "expected": None
        },
        {
            "name": "V2EX 真实案例",
            "description": """
                有意向者请将 中英文简历 投递至招聘邮箱：china.hiring.team@gmail.com
                合适者我们将通过邮箱或微信进一步联系。
            """,
            "expected": None  # 邮箱不是链接
        },
        {
            "name": "包含申请表单链接",
            "description": """
                岗位要求：...
                
                申请方式：请填写在线申请表 https://forms.gle/abc123xyz
                
                我们会在3个工作日内回复
            """,
            "expected": "forms.gle"
        },
    ]
    
    print(f"\n共 {len(test_cases)} 个测试用例\n")
    
    passed = 0
    failed = 0
    
    for i, test in enumerate(test_cases, 1):
        print(f"【测试 {i}】{test['name']}")
        print("-" * 80)
        
        result = extractor.extract_application_link(test['description'])
        
        print(f"描述: {test['description'][:100].replace(chr(10), ' ')}...")
        print(f"提取结果: {result or '(无)'}")
        print(f"预期包含: {test['expected'] or '(无)'}")
        
        # 验证
        if test['expected']:
            if result and test['expected'] in result:
                print("✅ 通过")
                passed += 1
            else:
                print("❌ 失败")
                failed += 1
        else:
            if result is None:
                print("✅ 通过")
                passed += 1
            else:
                print("❌ 失败（应该返回 None）")
                failed += 1
        
        print()
    
    print("=" * 80)
    print(f"测试结果: {passed}/{len(test_cases)} 通过, {failed}/{len(test_cases)} 失败")
    print("=" * 80)
    
    return failed == 0

if __name__ == "__main__":
    success = test_application_link_extraction()
    sys.exit(0 if success else 1)
