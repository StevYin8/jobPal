#!/usr/bin/env python3
import sys
import re
sys.path.insert(0, '.')

title = '精选职位推荐【免费推荐/全职远程】20-45K/高级Android系统开发工程师 (ARM虚拟化/云手机底层)/SaaS 技术服务初创团队'

# 移除类别前缀
clean_title = title
category_prefixes = ['精选职位推荐', '社区帖子招聘', '简历智能匹配', '社区帖子']
for prefix in category_prefixes:
    if clean_title.startswith(prefix):
        clean_title = clean_title[len(prefix):]
        break

# 移除标签
clean_title = re.sub(r'^【[^】]+】', '', clean_title).strip()

print(f"清理后的标题: {clean_title}")

# 找薪资
salary_patterns = [
    r'\d+\s*U?\s*[-–~至到]\s*\d+\s*(?:U|USD)',  # 美金
    r'\$\s*\d+\s*[-–~至到]\s*\$?\s*\d+',  # 美金$
    r'\d+\s*[-–~至到]\s*\d+\s*(?:€|EUR)',  # 欧元
    r'\d+\s*[kK]?\s*[-–~至到]\s*\d+\s*[kK]',  # 人民币K
    r'\d+\s*[-–~至到]\s*\d+\s*[wW万]',  # 人民币万
]

salary_match = None
for i, pattern in enumerate(salary_patterns):
    salary_match = re.search(pattern, clean_title, re.IGNORECASE)
    if salary_match:
        print(f"匹配模式 {i}: {pattern}")
        print(f"匹配内容: {salary_match.group(0)}")
        print(f"位置: {salary_match.start()} - {salary_match.end()}")
        break

if salary_match:
    before_salary = clean_title[:salary_match.start()].strip()
    after_salary = clean_title[salary_match.end():].strip()
    
    print(f"薪资前: '{before_salary}'")
    print(f"薪资后: '{after_salary}'")
    
    if after_salary.startswith('/'):
        after_salary = after_salary[1:].strip()
        print(f"移除/后: '{after_salary}'")
    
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
    
    print(f"分割后的部分: {remaining_parts}")
    
    if len(remaining_parts) >= 2:
        job_title = remaining_parts[0]
        company_name = remaining_parts[-1]
        print(f"职位: {job_title}")
        print(f"公司: {company_name}")
