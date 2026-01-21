#!/usr/bin/env python3
"""
测试电鸭爬虫解析逻辑修复后的结果
"""
import sys
import re
from pathlib import Path

# 添加项目路径
sys.path.insert(0, str(Path(__file__).parent))

# ============================================================
# 从 eleduck_playwright.py 中导入解析函数进行测试
# ============================================================

def extract_salary(text: str):
    """从 eleduck_playwright.py 复制的修复后的薪资解析函数"""
    result = {
        'min': None,
        'max': None,
        'raw': None,
        'currency': 'CNY',
    }
    
    # === 优先级1: 带明确单位的格式 ===
    
    # 模式1a: 人民币万 - 年薪¥20-40W, 年薪20-40W, 20-40万
    wan_pattern = r'(?:年薪[¥￥]?)?(\d+)\s*[-–~至到]\s*(\d+)\s*[wW万]'
    match = re.search(wan_pattern, text)
    if match:
        min_val = int(match.group(1)) * 10000
        max_val = int(match.group(2)) * 10000
        if min_val <= max_val:
            result['min'] = min_val
            result['max'] = max_val
            result['raw'] = match.group(0)
            result['currency'] = 'CNY'
            result['period'] = 'annual'
            return result
    
    # 模式1b: 美金月薪 - 4000-6000U, 5000U–15000U
    usd_pattern1 = r'(\d+)\s*U?\s*[-–~至到]\s*(\d+)\s*(?:U|USD)\b(?!/[时h])'
    match = re.search(usd_pattern1, text, re.IGNORECASE)
    if match:
        min_val = int(match.group(1))
        max_val = int(match.group(2))
        if min_val <= max_val:
            result['min'] = min_val
            result['max'] = max_val
            result['raw'] = match.group(0)
            result['currency'] = 'USD'
            return result
    
    # 模式1c: 美金 - $2500-$3000
    usd_pattern2 = r'\$\s*(\d+)\s*[-–~至到]\s*\$?\s*(\d+)'
    match = re.search(usd_pattern2, text)
    if match:
        min_val = int(match.group(1))
        max_val = int(match.group(2))
        if min_val <= max_val:
            result['min'] = min_val
            result['max'] = max_val
            result['raw'] = match.group(0)
            result['currency'] = 'USD'
            return result
    
    # 模式1d: 欧元 - 3000-5000€, 3000-5000EUR
    eur_pattern = r'(\d+)\s*[-–~至到]\s*(\d+)\s*(?:€|EUR)(?:/[月年])?'
    match = re.search(eur_pattern, text, re.IGNORECASE)
    if match:
        min_val = int(match.group(1))
        max_val = int(match.group(2))
        if min_val <= max_val:
            result['min'] = min_val
            result['max'] = max_val
            result['raw'] = match.group(0)
            result['currency'] = 'EUR'
            return result
    
    # === 优先级2: K格式 ===
    
    # 模式2: 人民币K - 15k-25k, 20-45K
    cny_pattern = r'(\d+)\s*[kK]?\s*[-–~至到]\s*(\d+)\s*[kK]'
    match = re.search(cny_pattern, text)
    if match:
        min_val = int(match.group(1)) * 1000
        max_val = int(match.group(2)) * 1000
        if min_val <= max_val:
            result['min'] = min_val
            result['max'] = max_val
            result['raw'] = match.group(0)
            result['currency'] = 'CNY'
            return result
    
    # === 优先级3: 带时薪标记的格式 ===
    
    # 模式3a: 明确的时薪格式 - 15-30u/时
    hourly_explicit_pattern = r'(\d+)\s*(?:u|U|\$|元|¥)\s*[-–~至到]\s*(\d+)\s*(?:u|U|\$|元|¥)?\s*(?:/|\s*)(?:小时|时|h|hour)'
    match = re.search(hourly_explicit_pattern, text, re.IGNORECASE)
    if match:
        min_val = int(match.group(1))
        max_val = int(match.group(2))
        if min_val <= max_val and 5 <= min_val <= 1000:
            result['min'] = min_val
            result['max'] = max_val
            result['raw'] = match.group(0)
            result['period'] = 'hourly'
            if 'u' in match.group(0).lower() or '$' in match.group(0):
                result['currency'] = 'USD'
            return result
    
    # === 优先级4: 纯数字范围 ===
    
    number_pattern = r'(\d+)\s*[-–~至到]\s*(\d+)'
    match = re.search(number_pattern, text)
    if match:
        min_val = int(match.group(1))
        max_val = int(match.group(2))
        
        if min_val > max_val or min_val == 0 or max_val <= 3 or min_val == max_val:
            return result
        
        context = text[max(0, match.start()-15):min(len(text), match.end()+15)]
        non_salary_keywords = ['条', '个', '天', '周', '人', '次', '场', '页', '张', '份', '小时', '分钟', '年']
        if any(kw in context for kw in non_salary_keywords):
            return result
        
        if 1000 <= min_val <= 20000 and 1000 <= max_val <= 20000:
            context_wider = text[max(0, match.start()-30):min(len(text), match.end()+30)]
            if any(kw in context_wider.lower() for kw in ['usd', 'dollar', '美金', '美元', '$', 'u/月']):
                result['min'] = min_val
                result['max'] = max_val
                result['raw'] = match.group(0)
                result['currency'] = 'USD'
                return result
        
        if 5 <= min_val < 100 and 5 <= max_val <= 200:
            result['min'] = min_val * 1000
            result['max'] = max_val * 1000
            result['raw'] = match.group(0)
            result['currency'] = 'CNY'
            return result
    
    return result


def extract_city(text: str):
    """提取城市"""
    cities = [
        "北京", "上海", "深圳", "广州",
        "杭州", "成都", "南京", "武汉", "西安", "苏州", "重庆", "天津",
        "郑州", "长沙", "东莞", "佛山", "宁波", "青岛", "沈阳",
        "合肥", "厦门", "福州", "昆明", "济南", "大连", "无锡", "珠海", "贵阳", "长春",
        "太原", "南昌", "南宁", "海口", "三亚", "兰州", "乌鲁木齐", "呼和浩特",
        "海外", "欧洲", "北美", "东南亚", "新加坡", "香港", "台湾", "日本", "美国",
    ]
    for city in cities:
        if city in text:
            return city
    if "其他" in text and ("城市" in text or "地区" in text):
        return "其他"
    return None


def extract_experience(text: str):
    """提取经验要求"""
    if not text:
        return None
    
    patterns = [
        r'(\d+)\s*[-–~至到]\s*(\d+)\s*年(?:以上)?(?:经验|工作经验)?',
        r'(\d+)\s*年以上(?:经验|工作经验)?',
        r'(\d+)\s*\+?\s*年(?:经验|工作经验)',
        r'经验要求[：:]\s*(\d+)\s*[-–~至到]\s*(\d+)\s*年',
        r'经验要求[：:]\s*(\d+)\s*年以上',
        r'(?:不限经验|经验不限)',
        r'应届(?:生|毕业生)?',
        r'(\d+)\s*[-–~至到]\s*(\d+)\s*years?',
        r'(\d+)\+?\s*years?\s*(?:experience)?',
    ]
    
    for pattern in patterns:
        match = re.search(pattern, text, re.IGNORECASE)
        if match:
            matched_text = match.group(0)
            if '不限' in matched_text:
                return "不限"
            elif '应届' in matched_text:
                return "应届"
            else:
                return matched_text
    
    return None


def extract_education(text: str):
    """提取学历要求"""
    if not text:
        return None
    
    patterns = [
        r'(?:学历要求[：:]\s*)?(本科|硕士|博士|大专|高中|中专)',
        r'(本科|硕士|博士|大专)(?:及)?以上(?:学历)?',
        r'(?:学历不限|不限学历)',
        r"(?:Bachelor'?s?|Master'?s?|PhD|Doctor)",
    ]
    
    for pattern in patterns:
        match = re.search(pattern, text, re.IGNORECASE)
        if match:
            matched_text = match.group(0)
            if '不限' in matched_text:
                return "不限"
            for edu in ['博士', '硕士', '本科', '大专', '高中', '中专']:
                if edu in matched_text:
                    return edu
            matched_lower = matched_text.lower()
            if 'phd' in matched_lower or 'doctor' in matched_lower:
                return "博士"
            elif 'master' in matched_lower:
                return "硕士"
            elif 'bachelor' in matched_lower:
                return "本科"
            return matched_text
    
    return None


# ============================================================
# 测试用例
# ============================================================

test_cases = [
    {
        "name": "Job #1 - Android工程师 (20-45K CNY)",
        "title": "精选职位推荐【免费推荐/全职远程】20-45K/高级Android系统开发工程师 (ARM虚拟化/云手机底层)/SaaS 技术服务初创团队",
        "description": "3-5年经验要求，本科及以上学历",
        "expected_salary": {"min": 20000, "max": 45000, "currency": "CNY"},
        "expected_city": "北京",
    },
    {
        "name": "Job #2 - Founding商务负责人 (年薪20-40W) - 之前解析错误!",
        "title": "精选职位推荐【全职远程】年薪¥20-40W/Founding商务负责人/共享算力方向",
        "description": "工作时间：每天5-1小时弹性安排",  # 这里有"5-1小时"，之前会被错误匹配为时薪
        "expected_salary": {"min": 200000, "max": 400000, "currency": "CNY", "period": "annual"},
        "expected_city": None,
    },
    {
        "name": "Job #3 - 测试工程师 (4000-6000U USD)",
        "title": "精选职位推荐【免费推荐/全职远程】4000-6000U/测试工程师（DEX技术向）/交易所",
        "description": "",
        "expected_salary": {"min": 4000, "max": 6000, "currency": "USD"},
        "expected_city": None,
    },
    {
        "name": "Job #7 - 欧洲区域负责人 ($6000–$15000)",
        "title": "精选职位推荐【免费推荐/欧洲远程】欧洲区域负责人（Perp DEX 商务增长方向）/$6000–$15000/交易所",
        "description": "",
        "expected_salary": {"min": 6000, "max": 15000, "currency": "USD"},
        "expected_city": "欧洲",
    },
    {
        "name": "Job #8 - 设计师 ($2500-$3000)",
        "title": "精选职位推荐【免费推荐/全职远程】$2500-$3000/设计师/人工智能电商工具平台",
        "description": "",
        "expected_salary": {"min": 2500, "max": 3000, "currency": "USD"},
        "expected_city": None,
    },
    {
        "name": "Job #15 - Flutter开发 (18-26k CNY)",
        "title": "简历智能匹配【全职坐班】18-26k/月 | 客户端开发（Flutter） /海外社交类软件",
        "description": "杭州出海社交类公司，3年以上经验",
        "expected_salary": {"min": 18000, "max": 26000, "currency": "CNY"},
        "expected_city": "杭州",
    },
    {
        "name": "Job #23 - web3测试工程师 (15-25k CNY)",
        "title": "社区帖子招聘web3测试工程师（钱包方向）",
        "description": "测试工程师（钱包方向）15-25k，远程办公线上面试，海外团队，本科学历",
        "expected_salary": {"min": 15000, "max": 25000, "currency": "CNY"},
        "expected_city": "海外",
    },
    {
        "name": "时薪测试 - 不应该被错误匹配",
        "title": "工作描述",
        "description": "工作时间每天1-2小时，薪资面议",  # 这里的 "1-2小时" 不应该被解析为薪资
        "expected_salary": {"min": None, "max": None, "currency": "CNY"},
        "expected_city": None,
    },
    {
        "name": "时薪测试 - 应该被正确解析",
        "title": "兼职工作",
        "description": "时薪50元/小时，工作轻松",
        "expected_salary": {"min": 50, "max": 50, "currency": "CNY", "period": "hourly"},
        "expected_city": None,
    },
]


# ============================================================
# 运行测试
# ============================================================

print("=" * 70)
print("测试电鸭解析逻辑修复")
print("=" * 70)

passed = 0
failed = 0

for i, case in enumerate(test_cases, 1):
    print(f"\n{'='*60}")
    print(f"测试 #{i}: {case['name']}")
    print(f"{'='*60}")
    
    text = case['title'] + " " + case.get('description', '')
    
    # 测试薪资解析
    salary = extract_salary(text)
    expected = case.get('expected_salary', {})
    
    print(f"\n[薪资解析]")
    print(f"  输入: {text[:80]}...")
    print(f"  结果: min={salary['min']}, max={salary['max']}, currency={salary['currency']}, raw={salary.get('raw')}")
    print(f"  期望: min={expected.get('min')}, max={expected.get('max')}, currency={expected.get('currency')}")
    
    salary_ok = True
    if expected.get('min') is not None and salary['min'] != expected['min']:
        print(f"  ❌ 最低薪资不匹配!")
        salary_ok = False
    if expected.get('max') is not None and salary['max'] != expected['max']:
        print(f"  ❌ 最高薪资不匹配!")
        salary_ok = False
    if expected.get('currency') and salary['currency'] != expected['currency']:
        print(f"  ❌ 货币类型不匹配!")
        salary_ok = False
    
    if salary_ok:
        print(f"  ✅ 薪资解析正确!")
        passed += 1
    else:
        failed += 1
    
    # 测试城市提取
    city = extract_city(text)
    expected_city = case.get('expected_city')
    print(f"\n[城市提取]")
    print(f"  结果: {city}")
    print(f"  期望: {expected_city}")
    
    if expected_city is not None:
        if city == expected_city:
            print(f"  ✅ 城市提取正确!")
        else:
            print(f"  ❌ 城市不匹配!")

# 额外测试经验和学历
print(f"\n{'='*60}")
print("额外测试：经验和学历提取")
print(f"{'='*60}")

exp_edu_tests = [
    ("3-5年经验，本科学历", "3-5年经验", "本科"),
    ("5年以上工作经验，硕士及以上", "5年以上工作经验", "硕士"),
    ("应届生优先，大专以上", "应届", "大专"),
    ("不限经验，学历不限", "不限", "不限"),
    ("3+ years experience, Bachelor's degree", "3+ years", "本科"),
]

for text, exp_exp, exp_edu in exp_edu_tests:
    experience = extract_experience(text)
    education = extract_education(text)
    print(f"\n输入: {text}")
    print(f"  经验: {experience} (期望: {exp_exp})")
    print(f"  学历: {education} (期望: {exp_edu})")


print(f"\n{'='*70}")
print(f"测试结果: {passed} 通过, {failed} 失败")
print(f"{'='*70}")

