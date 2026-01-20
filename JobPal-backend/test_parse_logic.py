#!/usr/bin/env python3
"""
Test the parsing logic without using Playwright (no network needed).
"""
import sys
import os
import re
from pathlib import Path

# 添加项目路径
sys.path.insert(0, str(Path(__file__).parent))

# 获取当前工作目录
cwd = os.getcwd()
output_path = os.path.join(cwd, 'parse_test_output.txt')

try:
    # 输出文件
    output_file = open(output_path, 'w')
except Exception as e:
    sys.stderr.write(f"Failed to open file {output_path}: {e}\n")
    sys.exit(1)

def log(msg):
    output_file.write(msg + '\n')
    output_file.flush()

log("===== 测试电鸭解析逻辑 =====\n")

# ============================================================
# 测试用例：从用户提供的数据中选取
# ============================================================

test_cases = [
    {
        "name": "Job #1 - Android工程师 (20-45K)",
        "title": "精选职位推荐【免费推荐/全职远程】20-45K/高级Android系统开发工程师 (ARM虚拟化/云手机底层)/SaaS 技术服务初创团队",
        "expected_salary": {"min": 20000, "max": 45000, "currency": "CNY"},
        "expected_city": "北京",
    },
    {
        "name": "Job #2 - Founding商务负责人 (年薪20-40W) - 之前解析错误!",
        "title": "精选职位推荐【全职远程】年薪¥20-40W/Founding商务负责人/共享算力方向",
        "expected_salary": {"min": 200000, "max": 400000, "currency": "CNY", "period": "annual"},
        "expected_city": None,
    },
    {
        "name": "Job #3 - 测试工程师 (4000-6000U USD)",
        "title": "精选职位推荐【免费推荐/全职远程】4000-6000U/测试工程师（DEX技术向）/交易所",
        "expected_salary": {"min": 4000, "max": 6000, "currency": "USD"},
        "expected_city": None,
    },
    {
        "name": "Job #7 - 欧洲区域负责人 ($6000–$15000)",
        "title": "精选职位推荐【免费推荐/欧洲远程】欧洲区域负责人（Perp DEX 商务增长方向）/$6000–$15000/交易所",
        "expected_salary": {"min": 6000, "max": 15000, "currency": "USD"},
        "expected_city": None,
    },
    {
        "name": "Job #8 - 设计师 ($2500-$3000)",
        "title": "精选职位推荐【免费推荐/全职远程】$2500-$3000/设计师/人工智能电商工具平台",
        "expected_salary": {"min": 2500, "max": 3000, "currency": "USD"},
        "expected_city": None,
    },
    {
        "name": "Job #15 - Flutter开发 (18-26k CNY)",
        "title": "简历智能匹配【全职坐班】18-26k/月 | 客户端开发（Flutter） /海外社交类软件",
        "expected_salary": {"min": 18000, "max": 26000, "currency": "CNY"},
        "expected_city": "杭州",
    },
    {
        "name": "Job #23 - web3测试工程师 (15-25k CNY)",
        "title": "社区帖子招聘web3测试工程师（钱包方向）",
        "description": "测试工程师（钱包方向）15-25k，远程办公线上面试",
        "expected_salary": {"min": 15000, "max": 25000, "currency": "CNY"},
        "expected_city": "海外",
    },
]

# ============================================================
# 导入解析函数（从爬虫中复制，避免依赖Playwright）
# ============================================================

def extract_salary(text: str):
    """从eleduck_playwright.py复制的薪资解析函数"""
    result = {
        'min': None,
        'max': None,
        'raw': None,
        'currency': 'CNY',
    }
    
    # 模式0a: 时薪
    hourly_pattern = r'(\d+)\s*[-–~至到]\s*(\d+)\s*(?:u|U|元|¥)?(?:/|\s*)(?:小时|时|h|hour)'
    match = re.search(hourly_pattern, text, re.IGNORECASE)
    if match:
        min_val = int(match.group(1))
        max_val = int(match.group(2))
        context_before = text[max(0, match.start()-10):match.start()]
        non_salary_context = ['每天', '每周', '工作', '上班', '需要', '大约', '约']
        if max_val <= 5 and any(kw in context_before for kw in non_salary_context):
            pass
        else:
            result['min'] = min_val
            result['max'] = max_val
            result['raw'] = match.group(0)
            result['period'] = 'hourly'
            if 'u' in match.group(0).lower() or '$' in text[max(0, match.start()-5):match.start()]:
                result['currency'] = 'USD'
            return result
    
    # 模式1: 美金月薪 - 4000-6000U
    usd_pattern1 = r'(\d+)\s*U?\s*[-–~至到]\s*(\d+)\s*(?:U|USD)\b(?!/[时h])'
    match = re.search(usd_pattern1, text, re.IGNORECASE)
    if match:
        result['min'] = int(match.group(1))
        result['max'] = int(match.group(2))
        result['raw'] = match.group(0)
        result['currency'] = 'USD'
        return result
    
    # 模式2: 美金 - $2500-$3000
    usd_pattern2 = r'\$\s*(\d+)\s*[-–~至到]\s*\$?\s*(\d+)'
    match = re.search(usd_pattern2, text)
    if match:
        result['min'] = int(match.group(1))
        result['max'] = int(match.group(2))
        result['raw'] = match.group(0)
        result['currency'] = 'USD'
        return result
    
    # 模式3: 欧元
    eur_pattern = r'(\d+)\s*[-–~至到]\s*(\d+)\s*(?:€|EUR)(?:/[月年])?'
    match = re.search(eur_pattern, text, re.IGNORECASE)
    if match:
        result['min'] = int(match.group(1))
        result['max'] = int(match.group(2))
        result['raw'] = match.group(0)
        result['currency'] = 'EUR'
        return result
    
    # 模式4: 人民币万 - 年薪20-40W (需要先于K模式检查!)
    wan_pattern = r'(?:年薪[¥￥]?)?(\d+)\s*[-–~至到]\s*(\d+)\s*[wW万]'
    match = re.search(wan_pattern, text)
    if match:
        min_val = int(match.group(1)) * 10000
        max_val = int(match.group(2)) * 10000
        result['min'] = min_val
        result['max'] = max_val
        result['raw'] = match.group(0)
        result['currency'] = 'CNY'
        result['period'] = 'annual'
        return result
    
    # 模式5: 人民币K - 15k-25k
    cny_pattern = r'(\d+)\s*[kK]?\s*[-–~至到]\s*(\d+)\s*[kK]'
    match = re.search(cny_pattern, text)
    if match:
        result['min'] = int(match.group(1)) * 1000
        result['max'] = int(match.group(2)) * 1000
        result['raw'] = match.group(0)
        result['currency'] = 'CNY'
        return result
    
    # 模式6: 纯数字范围（作为人民币K处理）
    number_pattern = r'(\d+)\s*[-–~至到]\s*(\d+)'
    match = re.search(number_pattern, text)
    if match:
        min_val = int(match.group(1))
        max_val = int(match.group(2))
        
        if min_val == 0 or max_val <= 3 or (min_val == max_val):
            return result
        
        context = text[max(0, match.start()-10):min(len(text), match.end()+10)]
        non_salary_keywords = ['条', '个', '天', '周', '人', '次', '场', '页', '张', '份']
        if any(kw in context for kw in non_salary_keywords):
            return result
        
        if 1000 <= min_val <= 20000 and 1000 <= max_val <= 20000:
            context_wider = text[max(0, match.start()-20):min(len(text), match.end()+20)]
            if any(kw in context_wider.lower() for kw in ['usd', 'dollar', '美金', '美元', '$']):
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
    # 扩展城市列表
    cities = ["北京", "上海", "深圳", "广州", "杭州", "成都", "南京", "武汉", "西安", "苏州", "海外", "其他"]
    for city in cities:
        if city in text:
            return city
    return None


# ============================================================
# 运行测试
# ============================================================

log("开始测试薪资解析...\n")

for i, case in enumerate(test_cases, 1):
    log(f"\n{'='*60}")
    log(f"测试 #{i}: {case['name']}")
    log(f"{'='*60}")
    log(f"标题: {case['title'][:80]}...")
    
    # 组合文本
    text = case['title']
    if 'description' in case:
        text += " " + case['description']
    
    # 测试薪资解析
    salary = extract_salary(text)
    expected = case.get('expected_salary', {})
    
    log(f"\n[薪资解析]")
    log(f"  输入文本: {text[:100]}...")
    log(f"  解析结果: min={salary['min']}, max={salary['max']}, raw={salary['raw']}, currency={salary['currency']}")
    log(f"  期望结果: min={expected.get('min')}, max={expected.get('max')}, currency={expected.get('currency')}")
    
    # 判断是否正确
    salary_ok = True
    if expected.get('min') and salary['min'] != expected['min']:
        log(f"  ❌ 最低薪资不匹配! 期望 {expected['min']}, 实际 {salary['min']}")
        salary_ok = False
    if expected.get('max') and salary['max'] != expected['max']:
        log(f"  ❌ 最高薪资不匹配! 期望 {expected['max']}, 实际 {salary['max']}")
        salary_ok = False
    if expected.get('currency') and salary['currency'] != expected['currency']:
        log(f"  ❌ 货币类型不匹配! 期望 {expected['currency']}, 实际 {salary['currency']}")
        salary_ok = False
    
    if salary_ok:
        log(f"  ✅ 薪资解析正确!")
    
    # 测试城市提取
    city = extract_city(text)
    expected_city = case.get('expected_city')
    log(f"\n[城市提取]")
    log(f"  解析结果: {city}")
    log(f"  期望结果: {expected_city}")
    
    if expected_city and city != expected_city:
        log(f"  ❌ 城市不匹配! 期望 {expected_city}, 实际 {city}")
    elif expected_city:
        log(f"  ✅ 城市提取正确!")

log("\n\n===== 测试完成 =====")
output_file.close()
print("测试完成，结果已写入 parse_test_output.txt")

