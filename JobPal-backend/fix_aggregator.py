#!/usr/bin/env python3
"""修复聚合器配置"""

with open('app/services/scraper/sources/company_career_scraper.py', 'r', encoding='utf-8') as f:
    lines = f.readlines()

# 找到需要修改的行
modified = False
for i, line in enumerate(lines):
    # 修复 job_item_selector
    if 'job_item_selector="div[class*=\'job\'], div[class*=\'position\'], li[class*=\'item\'], a[href*=\'job\'], a[href*=\'position\']"' in line:
        lines[i] = line.replace(
            'job_item_selector="div[class*=\'job\'], div[class*=\'position\'], li[class*=\'item\'], a[href*=\'job\'], a[href*=\'position\']"',
            'job_item_selector=self.config.job_item_selector or "li[class*=\'item\'], div[class*=\'job-card\'], div[class*=\'position-item\']"'
        )
        print(f"✅ 修复第 {i+1} 行：job_item_selector")
        modified = True
    
    # 修复 wait_for
    if 'wait_for="div[class*=\'job\'], div[class*=\'position\'], li[class*=\'item\']"' in line:
        lines[i] = line.replace(
            'wait_for="div[class*=\'job\'], div[class*=\'position\'], li[class*=\'item\']"',
            'wait_for=self.config.wait_for or "li[class*=\'item\'], div[class*=\'job\']"'
        )
        print(f"✅ 修复第 {i+1} 行：wait_for")
        modified = True

if modified:
    with open('app/services/scraper/sources/company_career_scraper.py', 'w', encoding='utf-8') as f:
        f.writelines(lines)
    print("\n✅ 修复完成！")
else:
    print("\n⚠️  未找到需要修复的代码，可能已经修复过了")

print("\n测试命令：")
print("python tests/scraper/test_company_scraper_interactive.py")
print("选择选项 9，输入 alibaba")
