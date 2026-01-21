#!/usr/bin/env python3
"""
测试多货币薪资解析
"""
import sys
sys.path.insert(0, '.')

from app.services.scraper.sources.eleduck_playwright import EleduckPlaywrightScraper

# 测试用例
test_cases = [
    # 美金格式
    ("4000-6000U/测试工程师", "USD", 4000, 6000),
    ("4000-8000U/谷歌SEO优化师", "USD", 4000, 8000),
    ("$2500-$3000/设计师", "USD", 2500, 3000),
    ("$4000-$6000/资深全栈开发", "USD", 4000, 6000),
    ("5000U–15000U/Perp DEX运营", "USD", 5000, 15000),
    ("$6000–$15000/欧洲区域负责人", "USD", 6000, 15000),
    
    # 人民币格式
    ("20-45K/高级Android系统开发工程师", "CNY", 20000, 45000),
    ("15K-20K/UI/UX设计师", "CNY", 15000, 20000),
    ("25K-30K/全栈开发", "CNY", 25000, 30000),
    ("18-26k/月 | 客户端开发", "CNY", 18000, 26000),
    ("12K-15K Tiktok短视频编导", "CNY", 12000, 15000),
    ("年薪¥20-40W/Founding商务负责人", "CNY", 200000, 400000),
    
    # 欧元格式（如果有）
    ("3000-5000€/月", "EUR", 3000, 5000),
]

def main():
    scraper = EleduckPlaywrightScraper()
    
    print("=" * 100)
    print("多货币薪资解析测试")
    print("=" * 100)
    
    passed = 0
    failed = 0
    
    for text, expected_currency, expected_min, expected_max in test_cases:
        result = scraper._extract_salary(text)
        
        currency = result.get('currency')
        min_sal = result.get('min')
        max_sal = result.get('max')
        raw = result.get('raw')
        
        # 检查是否匹配
        is_correct = (
            currency == expected_currency and
            min_sal == expected_min and
            max_sal == expected_max
        )
        
        status = "✅" if is_correct else "❌"
        
        if is_correct:
            passed += 1
        else:
            failed += 1
        
        print(f"\n{status} 测试文本: {text}")
        print(f"   期望: {expected_currency} {expected_min:,} - {expected_max:,}")
        print(f"   实际: {currency} {min_sal:,} - {max_sal:,}" if min_sal and max_sal else f"   实际: 未提取到")
        print(f"   原始: {raw}")
        
        if not is_correct:
            print(f"   ⚠️  不匹配！")
    
    print("\n" + "=" * 100)
    print(f"测试结果: {passed} 通过, {failed} 失败")
    print("=" * 100)

if __name__ == "__main__":
    main()
