#!/usr/bin/env python3
"""
综合测试：薪资提取和解析
测试从标题和 JD 内容中提取薪资的完整流程
"""
import sys
import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from app.services.scraper.base import BaseScraper

def test_salary_formats():
    """测试各种薪资格式"""
    print("=" * 80)
    print("薪资格式解析测试")
    print("=" * 80)
    print()
    
    test_cases = [
        # 基本格式
        ("15-25k", "月薪 K 格式"),
        ("15k-25k", "月薪 K 格式（带单位）"),
        ("15-25K", "月薪 K 格式（大写）"),
        
        # 万元格式
        ("1.5w-2.5w", "月薪万元格式"),
        ("1.5万-2.5万", "月薪万元格式（中文）"),
        ("30万-50万", "月薪万元格式（整数）"),
        
        # 年薪格式（重要！）
        ("20-40万/年", "年薪格式（应转为月薪）"),
        ("年薪30-50万", "年薪格式（应转为月薪）"),
        ("30-50万/年", "年薪格式（应转为月薪）"),
        
        # 薪资月数
        ("15-25k·14薪", "14 薪"),
        ("15-25k·13薪", "13 薪"),
        ("15-25k 16薪", "16 薪"),
        
        # 单一值
        ("25k", "单一月薪"),
        ("2.5w", "单一月薪（万元）"),
        
        # 起薪格式
        ("15k起", "起薪格式"),
        ("15k+", "起薪格式（加号）"),
        ("15k以上", "起薪格式（以上）"),
        
        # 特殊情况
        ("面议", "面议"),
        ("薪资面议", "薪资面议"),
        ("Negotiable", "Negotiable"),
        
        # 实际案例
        ("15-20K+奖金", "带奖金说明"),
        ("15-20K+奖金（优秀另议）", "带奖金和备注"),
        ("薪资范围：15-20K", "带前缀"),
        ("月薪15-20k", "明确月薪"),
        ("20-30k·14薪", "14 薪"),
    ]
    
    passed = 0
    failed = 0
    
    for salary_str, description in test_cases:
        result = BaseScraper.parse_salary(salary_str)
        
        print(f"📝 {description}")
        print(f"   输入: '{salary_str}'")
        
        if result[0] or result[1]:
            print(f"   ✅ 最低月薪: {result[0]:,} 元" if result[0] else "   ⚠️  最低月薪: 未知")
            print(f"   ✅ 最高月薪: {result[1]:,} 元" if result[1] else "   ⚠️  最高月薪: 未知")
            print(f"   ✅ 年薪月数: {result[2]} 薪")
            
            # 计算年薪
            if result[0] and result[1]:
                annual_min = result[0] * result[2]
                annual_max = result[1] * result[2]
                print(f"   💰 年薪范围: {annual_min:,} - {annual_max:,} 元")
            
            passed += 1
        else:
            if "面议" in salary_str.lower() or "negotiable" in salary_str.lower():
                print(f"   ✅ 正确识别为面议")
                passed += 1
            else:
                print(f"   ❌ 解析失败")
                failed += 1
        
        print()
    
    print("=" * 80)
    print(f"测试总结: {passed}/{len(test_cases)} 通过 ({passed*100//len(test_cases)}%)")
    print("=" * 80)
    print()
    
    return failed == 0


def test_annual_to_monthly_conversion():
    """重点测试年薪转月薪功能"""
    print("=" * 80)
    print("年薪转月薪测试（重要！）")
    print("=" * 80)
    print()
    
    test_cases = [
        ("20-40万/年", 200000, 400000),
        ("年薪30-50万", 300000, 500000),
        ("30-50万/年", 300000, 500000),
        ("年薪20万-40万", 200000, 400000),
    ]
    
    all_passed = True
    
    for salary_str, expected_annual_min, expected_annual_max in test_cases:
        result = BaseScraper.parse_salary(salary_str)
        
        # 计算实际年薪（月薪 * 12）
        actual_annual_min = result[0] * 12 if result[0] else None
        actual_annual_max = result[1] * 12 if result[1] else None
        
        # 检查是否正确转换（允许 1 元误差，因为整除）
        is_correct = (
            actual_annual_min and actual_annual_max and
            abs(actual_annual_min - expected_annual_min) <= 12 and
            abs(actual_annual_max - expected_annual_max) <= 12
        )
        
        status = "✅" if is_correct else "❌"
        
        print(f"{status} 输入: '{salary_str}'")
        print(f"   期望年薪: {expected_annual_min:,} - {expected_annual_max:,} 元")
        print(f"   实际月薪: {result[0]:,} - {result[1]:,} 元" if result[0] else "   实际月薪: 解析失败")
        print(f"   实际年薪: {actual_annual_min:,} - {actual_annual_max:,} 元" if actual_annual_min else "   实际年薪: 解析失败")
        
        if is_correct:
            print(f"   ✅ 年薪正确转换为月薪")
        else:
            print(f"   ❌ 转换错误！")
            all_passed = False
        
        print()
    
    if all_passed:
        print("🎉 所有年薪转月薪测试通过！")
    else:
        print("⚠️  部分年薪转月薪测试失败")
    
    print()
    return all_passed


def test_validation_logic():
    """测试薪资验证逻辑"""
    print("=" * 80)
    print("薪资验证逻辑测试")
    print("=" * 80)
    print()
    
    # 这些应该被拒绝
    invalid_cases = [
        ("50-20k", "最小值 > 最大值"),
        ("0-10k", "最小值为 0"),
        ("1000k-2000k", "数值过大（百万月薪）"),
        ("工作3-5年", "不是薪资"),
        ("需要10-20人", "不是薪资"),
    ]
    
    print("应该被拒绝的格式：")
    print()
    
    all_passed = True
    
    for salary_str, reason in invalid_cases:
        result = BaseScraper.parse_salary(salary_str)
        
        # 应该返回 None
        is_rejected = result[0] is None and result[1] is None
        status = "✅" if is_rejected else "❌"
        
        print(f"{status} '{salary_str}' - {reason}")
        if is_rejected:
            print(f"   ✅ 正确拒绝")
        else:
            print(f"   ❌ 错误接受: {result[0]}-{result[1]}")
            all_passed = False
        print()
    
    if all_passed:
        print("🎉 所有验证测试通过！")
    else:
        print("⚠️  部分验证测试失败")
    
    print()
    return all_passed


def test_edge_cases():
    """测试边界情况"""
    print("=" * 80)
    print("边界情况测试")
    print("=" * 80)
    print()
    
    edge_cases = [
        # 带空格
        ("15 - 25k", "带空格"),
        ("15 k - 25 k", "单位前有空格"),
        
        # 不同分隔符
        ("15k~25k", "波浪号分隔"),
        ("15k至25k", "至字分隔"),
        ("15k到25k", "到字分隔"),
        
        # 混合格式
        ("15-25K/月", "明确月薪"),
        ("15-25K 月薪", "明确月薪"),
        
        # 带说明
        ("15-25k（税前）", "税前"),
        ("15-25k到手", "到手"),
        ("15-25k税后", "税后"),
        
        # 空值
        (None, "None"),
        ("", "空字符串"),
        ("   ", "空白字符串"),
    ]
    
    for salary_str, description in edge_cases:
        result = BaseScraper.parse_salary(salary_str)
        
        print(f"📝 {description}: '{salary_str}'")
        if result[0] or result[1]:
            print(f"   ✅ 解析成功: {result[0]:,} - {result[1]:,} 元")
        else:
            print(f"   ⚠️  未解析到薪资")
        print()
    
    print()


def test_real_v2ex_titles():
    """测试真实的 V2EX 标题"""
    print("=" * 80)
    print("真实 V2EX 标题测试")
    print("=" * 80)
    print()
    
    # 从实际爬取中收集的标题
    real_titles = [
        "Web3 用户增长型产品经理 2-3 名 薪资范围： 15-20K+奖金（优秀另议）",
        "杭州古茗招前端大佬一位，年薪30-50万",
        "上海外企招聘: Golang 和前端开发，20-30k·14薪",
        "北京字节跳动招聘 Python 后端，薪资面议",
        "深圳腾讯招聘高级 Java 工程师，25k起",
        "广州创业公司招全栈工程师，1.5w-2.5w",
        "成都游戏公司招 Unity 开发，年薪20-40万/年",
        "远程招聘 React 开发，15-25k·13薪",
    ]
    
    for title in real_titles:
        # 模拟 _parse_title 的薪资提取
        result = BaseScraper.parse_salary(title)
        
        print(f"📝 标题: {title}")
        if result[0] or result[1]:
            print(f"   ✅ 最低月薪: {result[0]:,} 元" if result[0] else "   ⚠️  最低月薪: 未知")
            print(f"   ✅ 最高月薪: {result[1]:,} 元" if result[1] else "   ⚠️  最高月薪: 未知")
            print(f"   ✅ 年薪月数: {result[2]} 薪")
            
            if result[0] and result[1]:
                annual_min = result[0] * result[2]
                annual_max = result[1] * result[2]
                print(f"   💰 年薪范围: {annual_min:,} - {annual_max:,} 元")
        else:
            print(f"   ⚠️  未提取到薪资（可能在 JD 内容中）")
        print()
    
    print()


if __name__ == "__main__":
    print("\n")
    
    # 1. 基本格式测试
    test_salary_formats()
    
    # 2. 年薪转月薪测试（重要！）
    annual_passed = test_annual_to_monthly_conversion()
    
    # 3. 验证逻辑测试
    validation_passed = test_validation_logic()
    
    # 4. 边界情况测试
    test_edge_cases()
    
    # 5. 真实标题测试
    test_real_v2ex_titles()
    
    print("=" * 80)
    print("测试完成")
    print("=" * 80)
    
    if annual_passed and validation_passed:
        print("🎉 所有关键测试通过！")
        sys.exit(0)
    else:
        print("⚠️  部分关键测试失败")
        sys.exit(1)
