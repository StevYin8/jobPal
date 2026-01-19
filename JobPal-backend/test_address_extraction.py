#!/usr/bin/env python3
"""
测试地址提取功能
"""
import re

def extract_address_from_text(text):
    """从文本中提取地址"""
    if not text:
        return None
    
    # 地址模式（扩展版）
    address_patterns = [
        # 工作地点：北京, 上地
        r'(?:工作地点|工作地址|办公地点|办公地址|公司地址|地址|Address)[：:]\s*([^()\n]{3,100}?)(?:\s*\(|$|\n)',
        # Base 在某地
        r'(?:base|Base|BASE)\s*(?:在|于|:|：)\s*([^\n]{5,80})',
        # 详细地址模式（省市区街道）
        r'((?:北京|上海|深圳|广州|杭州|成都|南京|武汉|西安|苏州|天津|重庆|厦门|青岛|长沙|郑州|合肥|佛山|东莞|珠海|宁波|无锡|大连|沈阳|济南|福州|昆明|贵阳|海口|三亚)(?:市)?[^\n]{5,80}(?:号|楼|层|室|座|栋|区|园|中心|大厦|广场|科技园))',
    ]
    
    for pattern in address_patterns:
        match = re.search(pattern, text)
        if match:
            address = match.group(1).strip()
            # 清理地址（移除多余的逗号、空格）
            address = re.sub(r'\s+', ' ', address)
            address = address.strip(',，')
            return address
    
    return None

def test_address_extraction():
    """测试地址提取"""
    
    test_cases = [
        # (输入, 预期输出)
        ("工作地点：北京, 上地 (30-50k · 15)", "北京, 上地"),
        ("工作地址：上海市浦东新区张江高科技园区", "上海市浦东新区张江高科技园区"),
        ("办公地点：深圳南山科技园", "深圳南山科技园"),
        ("公司地址：杭州市滨江区网商路699号", "杭州市滨江区网商路699号"),
        ("Base 在：北京朝阳区望京SOHO", "北京朝阳区望京SOHO"),
        ("地址: 广州天河区珠江新城", "广州天河区珠江新城"),
        ("工作地点：北京\n其他信息", "北京"),
        ("没有地址信息的文本", None),
    ]
    
    print("=" * 70)
    print("地址提取测试")
    print("=" * 70)
    print()
    
    passed = 0
    failed = 0
    
    for i, (input_text, expected) in enumerate(test_cases, 1):
        result = extract_address_from_text(input_text)
        
        success = result == expected
        status = "✅" if success else "❌"
        
        print(f"[{i}] {status}")
        print(f"  输入: {input_text[:60]}...")
        print(f"  预期: {expected}")
        print(f"  实际: {result}")
        
        if success:
            passed += 1
        else:
            failed += 1
        
        print()
    
    print("=" * 70)
    print(f"测试结果: {passed}/{len(test_cases)} 通过")
    if failed > 0:
        print(f"⚠️  {failed} 个测试失败")
    else:
        print("✅ 所有测试通过!")
    print("=" * 70)

if __name__ == "__main__":
    test_address_extraction()
