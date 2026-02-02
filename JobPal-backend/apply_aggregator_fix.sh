#!/bin/bash

# 阿里巴巴爬虫聚合器修复脚本

FILE="app/services/scraper/sources/company_career_scraper.py"

echo "正在修复聚合器配置..."

# 使用 Python 进行精确替换
python3 << 'EOF'
import re

with open('app/services/scraper/sources/company_career_scraper.py', 'r', encoding='utf-8') as f:
    content = f.read()

# 查找并替换聚合器配置
pattern = r'job_item_selector="div\[class\*=\'job\'\], div\[class\*=\'position\'\], li\[class\*=\'item\'\], a\[href\*=\'job\'\], a\[href\*=\'position\'\]"'
replacement = 'job_item_selector=self.config.job_item_selector or "li[class*=\'item\'], div[class*=\'job-card\'], div[class*=\'position-item\']"'

if pattern in content:
    content = re.sub(pattern, replacement, content)
    print("✅ 修复1：job_item_selector - 成功")
else:
    print("⚠️  修复1：未找到目标代码")

# 修复 list_fields
pattern2 = r'list_fields=\{\s*"title": FieldSelector\(selector="\[class\*=\'title\'\], \[class\*=\'name\'\], h3, h4"\),\s*"url": FieldSelector\(selector="a", attribute="href"\),\s*"city": FieldSelector\(selector="\[class\*=\'city\'\], \[class\*=\'location\'\]"\),\s*\}'
replacement2 = '''list_fields=self.config.list_fields or {
                    "title": FieldSelector(selector="[class*='title'], [class*='name'], h3, h4"),
                    "url": FieldSelector(selector="a", attribute="href"),
                    "city": FieldSelector(selector="[class*='city'], [class*='location']"),
                }'''

if re.search(pattern2, content, re.DOTALL):
    content = re.sub(pattern2, replacement2, content, flags=re.DOTALL)
    print("✅ 修复2：list_fields - 成功")
else:
    print("⚠️  修复2：未找到目标代码")

# 添加 detail_fields, custom_js 等
# 在 list_fields 后面添加
pattern3 = r'(\s+city": FieldSelector\(selector="\[class\*=\'city\'\], \[class\*=\'location\'\]"\),\s+\},)'
replacement3 = r'''\1
                detail_fields=self.config.detail_fields,'''

if re.search(pattern3, content):
    content = re.sub(pattern3, replacement3, content)
    print("✅ 修复3：添加 detail_fields - 成功")

# 在 wait_for 前添加
pattern4 = r'(\s+)wait_for="div\[class\*=\'job\'\], div\[class\*=\'position\'\], li\[class\*=\'item\'\]"'
replacement4 = r'\1wait_for=self.config.wait_for or "li[class*=\'item\'], div[class*=\'job\']"'

if re.search(pattern4, content):
    content = re.sub(pattern4, replacement4, content)
    print("✅ 修复4：wait_for - 成功")

# 在 rate_limit 后添加 custom_js
pattern5 = r'(\s+rate_limit=0\.5,\s+)\)'
replacement5 = r'''\1custom_js=self.config.custom_js,  # 继承父配置的自定义JS
                custom_js_timeout=self.config.custom_js_timeout,
            )'''

if re.search(pattern5, content):
    content = re.sub(pattern5, replacement5, content)
    print("✅ 修复5：添加 custom_js - 成功")

with open('app/services/scraper/sources/company_career_scraper.py', 'w', encoding='utf-8') as f:
    f.write(content)

print("\n修复完成！")
EOF

echo ""
echo "测试命令："
echo "python tests/scraper/test_company_scraper_interactive.py"
echo "选择选项 9，输入 alibaba"
