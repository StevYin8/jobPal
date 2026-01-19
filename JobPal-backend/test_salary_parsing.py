#!/usr/bin/env python3
"""
测试薪资解析功能
"""
import sys
import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from app.services.scraper.base import BaseScraper

def test_salary_parsing():
    """测试各种薪资格式的解析"""
    
    test_cases = [
        # 格式：(输入, 期望的(min, max, months))
        
        # === 基本格式 ===
        ("15-25k", (15000, 25000, 12)),
        ("15k-25k", (15000, 25000, 12)),
        ("15K-25K", (15000, 25000, 12)),
        
        # === 带薪资月数 ===
        ("15-25k·14薪", (15000, 25000, 14)),
        ("15-25k·13薪", (15000, 25000, 13)),
        ("15-25k 14薪", (15000, 25000, 14)),
        ("15-25k（14薪）", (15000, 25000, 14)),
        
        # === 万元格式 ===
        ("1.5w-2.5w", (15000, 25000, 12)),
        ("1.5万-2.5万", (15000, 25000, 12)),
        ("30万-50万", (300000, 500000, 12)),
        
        # === 年薪格式（会自动转换为月薪）===
        ("20-40万/年", (16666, 33333, 12)),  # 年薪转月薪：200000/12, 400000/12
        ("年薪30-50万", (25000, 41666, 12)),  # 年薪转月薪：300000/12, 500000/12
        
        # === 单一值 ===
        ("25k", (25000, 25000, 12)),
        ("2.5w", (25000, 25000, 12)),
        
        # === 特殊情况 ===
        ("面议", (None, None, 12)),
        ("薪资面议", (None, None, 12)),
        ("Negotiable", (None, None, 12)),
        (None, (None, None, 12)),
        ("", (None, None, 12)),
        
        # === 实际案例 ===
        ("15-20K+奖金", (15000, 20000, 12)),
        ("10k-20K", (10000, 20000, 12)),
        ("薪资范围：15-20K", (15000, 20000, 12)),
    ]
    
    print("=" * 80)
    print("薪资解析测试")
    print("=" * 80)
    print()
    
    passed = 0
    failed = 0
    
    for i, (input_str, expected) in enumerate(test_cases, 1):
        result = BaseScraper.parse_salary(input_str)
        
        # 检查结果
        is_correct = result == expected
        status = "✅" if is_correct else "❌"
        
        if is_correct:
            passed += 1
        else:
            failed += 1
        
        # 显示结果
        print(f"{status} 测试 {i}: '{input_str}'")
        print(f"   期望: min={expected[0]}, max={expected[1]}, months={expected[2]}")
        print(f"   实际: min={result[0]}, max={result[1]}, months={result[2]}")
        
        if not is_correct:
            print(f"   ⚠️  不匹配！")
        
        print()
    
    # 总结
    print("=" * 80)
    print(f"测试总结")
    print("=" * 80)
    print(f"总测试数: {len(test_cases)}")
    print(f"通过: {passed} ({passed*100//len(test_cases)}%)")
    print(f"失败: {failed} ({failed*100//len(test_cases)}%)")
    print()
    
    if failed == 0:
        print("🎉 所有测试通过！")
    else:
        print(f"⚠️  有 {failed} 个测试失败，需要修复")
    
    return failed == 0


def test_real_job_salaries():
    """测试真实职位的薪资解析"""
    
    print("\n" + "=" * 80)
    print("真实职位薪资测试")
    print("=" * 80)
    print()
    
    # 从测试输出中提取的真实案例
    real_cases = [
        "15-20K+奖金（优秀另议）",
        "10k-20K",
        "薪资范围：15-20K",
        "20-30k·14薪",
        "年薪30-50万",
    ]
    
    for salary_str in real_cases:
        result = BaseScraper.parse_salary(salary_str)
        
        print(f"输入: '{salary_str}'")
        print(f"  最低月薪: {result[0]:,} 元" if result[0] else "  最低月薪: 未知")
        print(f"  最高月薪: {result[1]:,} 元" if result[1] else "  最高月薪: 未知")
        print(f"  年薪月数: {result[2]} 薪")
        
        # 计算年薪
        if result[0] and result[1]:
            annual_min = result[0] * result[2]
            annual_max = result[1] * result[2]
            print(f"  年薪范围: {annual_min:,} - {annual_max:,} 元")
        
        print()


def test_currency_and_type():
    """测试币种和薪资类型识别"""
    
    print("\n" + "=" * 80)
    print("币种和薪资类型测试")
    print("=" * 80)
    print()
    
    print("当前实现：")
    print("  - 币种：默认人民币（CNY）")
    print("  - 薪资类型：默认月薪")
    print("  - 年薪月数：从文本中提取（如 14薪）")
    print()
    
    print("⚠️  注意事项：")
    print("  1. 所有薪资统一存储为【月薪】（元）")
    print("  2. 年薪会自动转换为月薪（除以 12）")
    print("  3. 薪资月数单独存储在 salary_months 字段")
    print("  4. 原始文本保存在 salary_raw 字段")
    print()
    
    print("示例：")
    print("  输入: '20-40万/年'")
    result = BaseScraper.parse_salary("20-40万/年")
    print(f"  存储: min={result[0]:,}, max={result[1]:,}, months={result[2]}")
    print(f"  说明: 年薪已转换为月薪（200000-400000 元/月）")
    print()
    
    print("  输入: '15-25k·14薪'")
    result = BaseScraper.parse_salary("15-25k·14薪")
    print(f"  存储: min={result[0]:,}, max={result[1]:,}, months={result[2]}")
    print(f"  说明: 月薪 15000-25000 元，发 14 个月")
    print(f"  年薪: {result[0]*result[2]:,} - {result[1]*result[2]:,} 元")
    print()


if __name__ == "__main__":
    print("\n")
    
    # 运行基本测试
    success = test_salary_parsing()
    
    # 运行真实案例测试
    test_real_job_salaries()
    
    # 运行币种和类型测试
    test_currency_and_type()
    
    print("\n" + "=" * 80)
    print("测试完成")
    print("=" * 80)
    
    sys.exit(0 if success else 1)
