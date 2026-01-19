#!/usr/bin/env python3
"""
测试联系方式提取功能

验证 JD 解析器能否正确提取邮箱、电话、微信等联系方式
"""
from app.services.jd_parser import get_jd_parser
from app.services.contact_extractor import get_contact_extractor


def test_contact_extraction():
    """测试联系方式提取"""
    
    # 测试用例
    test_cases = [
        {
            "name": "包含邮箱和微信的 JD",
            "jd": """
            我们是一家创业公司，寻找优秀的后端工程师。
            
            职位要求：
            - 3年以上 Python 开发经验
            - 熟悉 Django/Flask 框架
            - 有分布式系统经验
            
            联系方式：
            邮箱：hr@example.com
            微信：tech_hr_2024
            """,
            "expected": {
                "email": True,
                "wechat": True,
            }
        },
        {
            "name": "包含电话号码的 JD",
            "jd": """
            公司简介：我们是一家互联网公司
            
            岗位职责：
            - 负责后端系统开发
            - 参与架构设计
            
            联系方式：
            电话：13800138000
            邮箱：jobs@company.com
            """,
            "expected": {
                "email": True,
                "phone": True,
            }
        },
        {
            "name": "Base64 编码的邮箱",
            "jd": """
            职位描述：
            我们需要一名前端工程师
            
            联系方式：
            c2NvdXJnZW4rcGlmQGdtYWlsLmNvbQo=
            """,
            "expected": {
                "email": True,
            }
        },
        {
            "name": "包含公司地址",
            "jd": """
            公司简介：我们是一家 AI 公司
            
            工作地点：北京市朝阳区望京SOHO T3座 10层
            
            联系方式：
            邮箱：contact@aicompany.com
            """,
            "expected": {
                "email": True,
                "address": True,
            }
        },
        {
            "name": "V2EX 格式的联系方式",
            "jd": """
            我们是 Ant.fun，招聘 flutter 移动端开发。
            
            有兴趣请联系：Brendongoodluck
            
            或发送简历到：emhpeGlhb3hpYW5nQGFudC5mdW4=
            """,
            "expected": {
                "email": True,  # Base64 解码后
            }
        },
    ]
    
    jd_parser = get_jd_parser()
    contact_extractor = get_contact_extractor()
    
    print("=" * 80)
    print("测试联系方式提取功能")
    print("=" * 80)
    
    passed = 0
    failed = 0
    
    for i, test_case in enumerate(test_cases, 1):
        print(f"\n测试用例 {i}: {test_case['name']}")
        print("-" * 80)
        
        # 解析 JD
        result = jd_parser.parse_jd(test_case["jd"])
        
        # 检查提取结果
        print(f"提取结果:")
        print(f"  - 邮箱: {result.get('contact_email')}")
        print(f"  - 电话: {result.get('contact_phone')}")
        print(f"  - 微信: {result.get('contact_wechat')}")
        print(f"  - 地址: {result.get('company_address')}")
        
        # 验证期望
        expected = test_case["expected"]
        test_passed = True
        
        if expected.get("email") and not result.get("contact_email"):
            print(f"  ❌ 期望提取到邮箱，但未提取到")
            test_passed = False
        
        if expected.get("phone") and not result.get("contact_phone"):
            print(f"  ❌ 期望提取到电话，但未提取到")
            test_passed = False
        
        if expected.get("wechat") and not result.get("contact_wechat"):
            print(f"  ❌ 期望提取到微信，但未提取到")
            test_passed = False
        
        if expected.get("address") and not result.get("company_address"):
            print(f"  ❌ 期望提取到地址，但未提取到")
            test_passed = False
        
        if test_passed:
            print(f"  ✅ 测试通过")
            passed += 1
        else:
            failed += 1
    
    print("\n" + "=" * 80)
    print(f"测试完成: {passed} 通过, {failed} 失败")
    print("=" * 80)
    
    return failed == 0


def test_contact_extractor_directly():
    """直接测试 ContactExtractor"""
    
    print("\n" + "=" * 80)
    print("直接测试 ContactExtractor")
    print("=" * 80)
    
    extractor = get_contact_extractor()
    
    # 测试邮箱提取
    text1 = "请发送简历到 hr@example.com 或 jobs@company.com"
    emails = extractor.extract_emails(text1)
    print(f"\n文本: {text1}")
    print(f"提取的邮箱: {emails}")
    
    # 测试电话提取
    text2 = "联系电话：13800138000 或 010-12345678"
    phones = extractor.extract_phones(text2)
    print(f"\n文本: {text2}")
    print(f"提取的电话: {phones}")
    
    # 测试微信提取
    text3 = "微信：tech_hr_2024 或 WeChat: john_doe_123"
    wechats = extractor.extract_wechat(text3)
    print(f"\n文本: {text3}")
    print(f"提取的微信: {wechats}")
    
    # 测试 Base64 解码
    text4 = "联系方式：emhpeGlhb3hpYW5nQGFudC5mdW4="
    emails_b64 = extractor.extract_emails(text4)
    print(f"\n文本: {text4}")
    print(f"提取的邮箱（Base64）: {emails_b64}")
    
    # 测试 Cloudflare Email Protection
    text5 = '<a href="/cdn-cgi/l/email-protection" class="__cf_email__" data-cfemail="4e2b362f233e222b0e29232f2722602d2123">[email&#160;protected]</a>'
    emails_cf = extractor.extract_emails(text5)
    print(f"\n文本: {text5}")
    print(f"提取的邮箱（Cloudflare）: {emails_cf}")


if __name__ == "__main__":
    # 测试联系方式提取
    success = test_contact_extraction()
    
    # 直接测试 ContactExtractor
    test_contact_extractor_directly()
    
    # 退出码
    exit(0 if success else 1)
