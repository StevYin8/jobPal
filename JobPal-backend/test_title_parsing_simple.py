#!/usr/bin/env python3
"""
简单测试标题解析（不需要async）
"""
import sys
import os
import re

# 添加项目路径
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))


def extract_job_title_and_company(title: str, description: str):
    """
    从标题和描述中提取职位名称和公司名
    """
    job_title = None
    company_name = None
    
    # 移除类别前缀
    clean_title = title
    category_prefixes = ['精选职位推荐', '社区帖子招聘', '简历智能匹配', '社区帖子']
    for prefix in category_prefixes:
        if clean_title.startswith(prefix):
            clean_title = clean_title[len(prefix):]
            break
    
    # 移除标签（【xxx】）
    clean_title = re.sub(r'^【[^】]+】', '', clean_title).strip()
    
    # 如果清理后的标题很短且没有明显的分隔符，可能整个就是职位名称
    if len(clean_title) < 30 and '/' not in clean_title and '|' not in clean_title and '｜' not in clean_title:
        # 移除"招聘"、"招募"等前缀
        clean_title = re.sub(r'^(?:招聘|招募|诚聘|急招|招)\s*', '', clean_title)
        # 移除薪资信息
        clean_title = re.sub(r'\d+[kKwW万$€¥￥]?\s*[-~至到]\s*\d+[kKwW万$€¥￥]?[/月年]?', '', clean_title).strip()
        if clean_title:
            return clean_title, None
    
    # 处理特殊分隔符 ｜ (全角竖线)
    if '｜' in clean_title:
        parts = [p.strip() for p in clean_title.split('｜') if p.strip()]
        if len(parts) >= 2:
            # 格式: 公司｜职位｜其他
            # 第一个部分如果包含"公司"关键词，则是公司名
            if any(kw in parts[0] for kw in ['公司', '团队', '科技', 'Inc', 'Ltd', 'Co']):
                company_name = parts[0]
                job_title = parts[1] if len(parts) > 1 else None
            else:
                # 否则第一个可能是职位
                job_title = parts[0]
                if len(parts) > 1 and any(kw in parts[1] for kw in ['公司', '团队', '科技']):
                    company_name = parts[1]
            
            return job_title, company_name
    
    # 处理 | (半角竖线) 分隔符
    if '|' in clean_title:
        # 先移除薪资部分（包括 /月、/年 等后缀）
        title_without_salary = re.sub(r'\d+[kKwW万$€¥￥]?\s*[-~至到]\s*\d+[kKwW万$€¥￥]?(?:/[月年])?', '', clean_title)
        # 移除美金格式
        title_without_salary = re.sub(r'\d+\s*U?\s*[-–~至到]\s*\d+\s*(?:U|USD)', '', title_without_salary, flags=re.IGNORECASE)
        # 移除 $ 格式
        title_without_salary = re.sub(r'\$\s*\d+\s*[-–~至到]\s*\$?\s*\d+', '', title_without_salary)
        
        parts = [p.strip() for p in title_without_salary.split('|') if p.strip()]
        if len(parts) >= 1:
            # 第一部分可能是空的（如果薪资在最前面）
            if not parts[0] and len(parts) > 1:
                parts = parts[1:]
            
            # 现在处理剩余部分
            if len(parts) >= 1:
                first_part = parts[0]
                # 第一部分可能包含职位和公司，用 / 分割
                if '/' in first_part:
                    sub_parts = [p.strip() for p in first_part.split('/') if p.strip()]
                    if len(sub_parts) >= 2:
                        job_title = sub_parts[0]
                        company_name = sub_parts[1]
                    else:
                        job_title = sub_parts[0] if sub_parts else None
                else:
                    job_title = first_part
                
                # 如果有第二部分且还没有公司名
                if len(parts) > 1 and not company_name:
                    company_name = parts[1]
            
            return job_title, company_name
    
    # 尝试按 / 分割（常见格式：薪资/职位/公司）
    # 找到薪资部分的位置（支持多种货币格式）
    salary_patterns = [
        r'\d+\s*U?\s*[-–~至到]\s*\d+\s*(?:U|USD)',  # 美金: 4000-6000U, 5000U-15000U
        r'\$\s*\d+\s*[-–~至到]\s*\$?\s*\d+',  # 美金: $2500-$3000
        r'\d+\s*[-–~至到]\s*\d+\s*(?:€|EUR)',  # 欧元
        r'\d+\s*[kK]?\s*[-–~至到]\s*\d+\s*[kK]',  # 人民币K: 20-45K, 20K-45K
        r'\d+\s*[-–~至到]\s*\d+\s*[wW万]',  # 人民币万
    ]
    
    salary_match = None
    for pattern in salary_patterns:
        salary_match = re.search(pattern, clean_title, re.IGNORECASE)
        if salary_match:
            break
    
    if salary_match:
        # 移除薪资部分
        before_salary = clean_title[:salary_match.start()].strip()
        after_salary = clean_title[salary_match.end():].strip()
        
        # 薪资后面的部分按 / 分割
        if after_salary.startswith('/'):
            after_salary = after_salary[1:].strip()
        
        # 如果薪资前面有内容，可能是职位名称
        # 但要排除一些明显不是职位的前缀（如"年薪"、"月薪"等）
        if before_salary:
            # 移除薪资相关前缀
            before_salary = re.sub(r'^(?:年薪|月薪|薪资|薪水)[¥￥$€]*\s*', '', before_salary)
            # 如果还有内容且不包含常见的非职位关键词
            if before_salary and not any(kw in before_salary for kw in ['推荐', '招聘', '远程', '全职', '兼职']):
                job_title = before_salary
        
        # 分割剩余部分
        remaining_parts = []
        current_part = ""
        paren_depth = 0
        
        for char in after_salary:
            if char in '（([':
                paren_depth += 1
                current_part += char
            elif char in '）)]':
                paren_depth -= 1
                current_part += char
            elif char == '/' and paren_depth == 0:
                if current_part.strip():
                    remaining_parts.append(current_part.strip())
                current_part = ""
            else:
                current_part += char
        
        if current_part.strip():
            remaining_parts.append(current_part.strip())
        
        # 识别职位和公司
        if len(remaining_parts) >= 2:
            # 如果还没有职位名称，第一个通常是职位
            if not job_title:
                job_title = remaining_parts[0]
            # 最后一个通常是公司
            company_name = remaining_parts[-1]
        elif len(remaining_parts) == 1:
            # 只有一个部分
            if not job_title:
                # 如果还没有职位，这个部分可能是职位
                job_title = remaining_parts[0]
            else:
                # 如果已经有职位，这个部分可能是公司
                company_name = remaining_parts[0]
    else:
        # 没有薪资，直接按 / 分割
        parts = [p.strip() for p in clean_title.split('/') if p.strip()]
        
        if len(parts) >= 2:
            # 识别哪个部分是职位、公司
            title_part = None
            company_part = None
            
            for part in parts:
                # 检查是否是公司（包含"公司"、"团队"等词）
                if any(kw in part for kw in ['公司', '团队', '初创', 'startup', 'Inc', 'Ltd', 'Co', '科技']) and not company_part:
                    company_part = part
                # 否则可能是职位名称
                elif not title_part:
                    title_part = part
            
            # 如果没有明确的公司标识，最后一个部分可能是公司
            if not company_part and len(parts) >= 2:
                company_part = parts[-1]
                if not title_part:
                    title_part = parts[0]
            
            job_title = title_part
            company_name = company_part
        
        elif len(parts) == 1:
            # 只有一个部分，可能是纯职位名称
            job_title = parts[0]
    
    # 如果还是没有提取到职位名称，使用整个清理后的标题
    if not job_title:
        job_title = clean_title
    
    # 清理职位名称
    if job_title:
        # 移除薪资信息
        job_title = re.sub(r'\d+[kKwW万$€¥￥]?\s*[-~至到]\s*\d+[kKwW万$€¥￥]?[/月年]?', '', job_title)
        # 移除标签
        job_title = re.sub(r'[\[【]([^】\]]+)[\]】]', '', job_title)
        # 移除"招聘"、"招募"等词
        job_title = re.sub(r'^(?:招聘|招募|诚聘|急招|招)\s*', '', job_title)
        # 移除尾部的 /
        job_title = job_title.rstrip('/')
        # 移除多余空格
        job_title = re.sub(r'\s+', ' ', job_title).strip()
        
        # 如果职位名称太长（超过80个字符），可能包含了过多信息，尝试截取
        if len(job_title) > 80:
            # 尝试在第一个句号、逗号或"负责"等词处截断
            truncated = re.split(r'[。，,]|(?=负责|岗位职责|任职要求)', job_title)[0]
            if len(truncated) >= 5 and len(truncated) <= 80:
                job_title = truncated.strip()
    
    # 清理公司名
    if company_name:
        # 移除标签
        company_name = re.sub(r'[\[【]([^】\]]+)[\]】]', '', company_name)
        # 移除多余空格
        company_name = re.sub(r'\s+', ' ', company_name).strip()
        # 如果公司名太短或包含明显的职位词汇，可能不是公司名
        if len(company_name) < 3 or any(kw in company_name for kw in ['工程师', '设计师', '开发', '经理', '主管', '专员']):
            company_name = None
        # 如果公司名太长（超过50个字符），可能是描述而不是公司名
        elif len(company_name) > 50:
            # 尝试截取到第一个逗号或句号
            truncated = re.split(r'[，。,]', company_name)[0]
            if len(truncated) <= 50 and len(truncated) >= 3:
                company_name = truncated
            else:
                company_name = None
    
    return job_title, company_name


def extract_salary(text: str):
    """提取薪资信息"""
    result = {
        'min': None,
        'max': None,
        'raw': None,
        'currency': 'CNY',
    }
    
    # 模式1: 美金 - 4000-6000U, 4000-6000USD, 5000U–15000U
    usd_pattern1 = r'(\d+)\s*U?\s*[-–~至到]\s*(\d+)\s*(?:U|USD)\b'
    match = re.search(usd_pattern1, text, re.IGNORECASE)
    if match:
        result['min'] = int(match.group(1))
        result['max'] = int(match.group(2))
        result['raw'] = match.group(0)
        result['currency'] = 'USD'
        return result
    
    # 模式2: 美金 - $2500-$3000, $4000-$6000
    usd_pattern2 = r'\$\s*(\d+)\s*[-–~至到]\s*\$?\s*(\d+)'
    match = re.search(usd_pattern2, text)
    if match:
        result['min'] = int(match.group(1))
        result['max'] = int(match.group(2))
        result['raw'] = match.group(0)
        result['currency'] = 'USD'
        return result
    
    # 模式3: 人民币 - 15k-25k, 15-25k, 15K-25K, 20-45K (支持全角和半角连字符)
    cny_pattern = r'(\d+)\s*[kK]?\s*[-–~至到]\s*(\d+)\s*[kK]'
    match = re.search(cny_pattern, text)
    if match:
        result['min'] = int(match.group(1)) * 1000
        result['max'] = int(match.group(2)) * 1000
        result['raw'] = match.group(0)
        result['currency'] = 'CNY'
        return result
    
    # 模式4: 人民币万 - 年薪20-40W, 20-40万
    wan_pattern = r'(\d+)\s*[-–~至到]\s*(\d+)\s*[wW万]'
    match = re.search(wan_pattern, text)
    if match:
        result['min'] = int(match.group(1)) * 10000
        result['max'] = int(match.group(2)) * 10000
        result['raw'] = match.group(0)
        result['currency'] = 'CNY'
        return result
    
    return result


# 测试用例
test_cases = [
    {
        'title': '精选职位推荐【免费推荐/全职远程】20-45K/高级Android系统开发工程师 (ARM虚拟化/云手机底层)/SaaS 技术服务初创团队',
        'description': '',
    },
    {
        'title': '【全职远程】年薪¥20-40W/Founding商务负责人/共享算力方向',
        'description': '',
    },
    {
        'title': '精选职位推荐【免费推荐/全职远程】4000-6000U/测试工程师（DEX技术向）/交易所',
        'description': '',
    },
    {
        'title': '社区帖子招聘招直播切片剪辑',
        'description': '',
    },
    {
        'title': '【全职坐班】18-26k/月 | 客户端开发（Flutter） /海外社交类软件',
        'description': '',
    },
    {
        'title': '【急招/全职】UPay 金融科技有限公司｜Flutter IOS开发工程师｜提供补贴',
        'description': '',
    },
    {
        'title': '【招事业共建者，公司直聘，非中介】招募全栈工程师/IOT物联网工程师+API',
        'description': '公司简介： 我们公司是一家专注于智能居家养老领域的新型服务科技公，融合先进的物联网、人工智能与大数据技术，致力于为长者提供安全、便捷、舒适、有尊严的智慧居家生活',
    },
    {
        'title': '精选职位推荐【免费推荐/欧洲远程】欧洲区域负责人（Perp DEX 商务增长方向）/$6000–$15000/交易所',
        'description': '',
    },
    {
        'title': '精选职位推荐【免费推荐/全职远程】$2500-$3000/设计师/人工智能电商工具平台',
        'description': '',
    },
    {
        'title': '精选职位推荐【免费推荐/海外远程】25K-35K/全栈开发工程师/一体化社区平台',
        'description': '',
    },
]

print("=" * 80)
print("电鸭标题和公司名提取测试")
print("=" * 80)
print()

for i, test_case in enumerate(test_cases, 1):
    title = test_case['title']
    description = test_case['description']
    
    # 提取职位名称和公司名
    job_title, company_name = extract_job_title_and_company(title, description)
    
    # 提取薪资
    salary_info = extract_salary(title + " " + description)
    
    print(f"【测试 {i}】")
    print(f"原始标题: {title}")
    print(f"✓ 提取职位: {job_title}")
    print(f"✓ 提取公司: {company_name}")
    print(f"✓ 薪资范围: {salary_info.get('min')} - {salary_info.get('max')} {salary_info.get('currency', 'CNY')}")
    print(f"  薪资原文: {salary_info.get('raw')}")
    print()

print("=" * 80)
print("测试完成")
print("=" * 80)
