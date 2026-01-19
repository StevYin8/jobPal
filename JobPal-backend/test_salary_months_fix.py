#!/usr/bin/env python3
"""
测试薪资月数解析修复
"""
from app.services.scraper.base import BaseScraper

def test_salary_months():
    """测试各种薪资月数格式"""
    
    test_cases = [
        # (输入, 预期_min, 预期_max, 预期_months)
        ("30-50k · 15", 30000, 50000, 15),
        ("30-50k·15", 30000, 50000, 15),
        ("20-35k * 14", 20000, 35000, 14),
        ("20-35k*14", 20000, 35000, 14),
        ("15-25k x 13", 15000, 25000, 13),
        ("15-25k x13", 15000, 25000, 13),
        ("15-25k·14薪", 15000, 25000, 14),
        ("15-25k 14薪", 15000, 25000, 14),
        ("15-25k", 15000, 25000, 12),  # 没有月数，默认12
        ("工作地点：北京, 上地 (30-50k · 15)", 30000, 50000, 15),
        ("薪资: 20-30k•13薪", 20000, 30000, 13),
        ("25k-40k×15", 25000, 40000, 15),
    ]
    
    print("=" * 70)
    print("薪资月数解析测试")
    print("=" * 70)
    print()
    
    passed = 0
    failed = 0
    
    for i, (input_str, expected_min, expected_max, expected_months) in enumerate(test_cases, 1):
        min_val, max_val, months = BaseScraper.parse_salary(input_str)
        
        # Check if all values match
        success = (
            min_val == expected_min and 
            max_val == expected_max and 
            months == expected_months
        )
        
        status = "✅" if success else "❌"
        
        print(f"[{i:2d}] {status} {input_str}")
        print(f"     预期: {expected_min:,}-{expected_max:,} 元/月, {expected_months}薪")
        print(f"     实际: {min_val:,}-{max_val:,} 元/月, {months}薪" if min_val else f"     实际: 解析失败")
        
        if not success:
            failed += 1
            if min_val != expected_min:
                print(f"     ⚠️  最低薪资不匹配: 预期 {expected_min}, 实际 {min_val}")
            if max_val != expected_max:
                print(f"     ⚠️  最高薪资不匹配: 预期 {expected_max}, 实际 {max_val}")
            if months != expected_months:
                print(f"     ⚠️  薪资月数不匹配: 预期 {expected_months}, 实际 {months}")
        else:
            passed += 1
        
        print()
    
    print("=" * 70)
    print(f"测试结果: {passed}/{len(test_cases)} 通过")
    if failed > 0:
        print(f"⚠️  {failed} 个测试失败")
    else:
        print("✅ 所有测试通过!")
    print("=" * 70)

if __name__ == "__main__":
    test_salary_months()
