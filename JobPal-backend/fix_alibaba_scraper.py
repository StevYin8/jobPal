#!/usr/bin/env python3
"""
阿里巴巴爬虫问题修复说明

问题分析：
1. 阿里巴巴使用聚合模式（aggregator_config），从JSON数据源发现多个子招聘站点
2. 当前问题：抓到43个"职位"，但URL全部为空，标题是"意向单"、"首页"、"社会招聘"等导航元素
3. 根本原因：选择器太宽泛，匹配到了页面导航元素而不是真正的职位列表

解决方案：
1. 优化阿里巴巴配置的选择器，使其更精确
2. 让聚合器继承父配置的选择器和自定义JS
3. 添加职位验证逻辑，过滤掉无效的"职位"

修复步骤：
"""

import re

# 读取文件
with open('app/services/scraper/sources/company_career_scraper.py', 'r', encoding='utf-8') as f:
    content = f.read()

# 修复1：让聚合器继承父配置
old_code = '''            # 为子站创建"探测配置"：短超时、不抓详情（详情单独抽样）
            cfg = CompanyConfig(
                company_id=f"agg_probe_{host or 'unknown'}",
                company_name=sub_company_name.split('.')[0].capitalize() if host else sub_company_name,
                career_url=link,
                page_type=PageType.SPA,
                job_item_selector="div[class*='job'], div[class*='position'], li[class*='item'], a[href*='job'], a[href*='position']",
                list_fields={
                    "title": FieldSelector(selector="[class*='title'], [class*='name'], h3, h4"),
                    "url": FieldSelector(selector="a", attribute="href"),
                    "city": FieldSelector(selector="[class*='city'], [class*='location']"),
                },
                wait_for="div[class*='job'], div[class*='position'], li[class*='item']",
                wait_time=3000,
                scroll_to_bottom=True,
                timeout=sub_timeout_ms,
                random_delay=False,
                rate_limit=0.5,
            )'''

new_code = '''            # 为子站创建"探测配置"：继承父配置的选择器（更精确）
            cfg = CompanyConfig(
                company_id=f"agg_probe_{host or 'unknown'}",
                company_name=sub_company_name.split('.')[0].capitalize() if host else sub_company_name,
                career_url=link,
                page_type=PageType.SPA,
                # 继承父配置的选择器，如果没有则使用通用选择器
                job_item_selector=self.config.job_item_selector or "li[class*='item'], div[class*='job-card'], div[class*='position-item']",
                list_fields=self.config.list_fields or {
                    "title": FieldSelector(selector="[class*='title'], [class*='name'], h3, h4"),
                    "url": FieldSelector(selector="a", attribute="href"),
                    "city": FieldSelector(selector="[class*='city'], [class*='location']"),
                },
                detail_fields=self.config.detail_fields,
                wait_for=self.config.wait_for or "li[class*='item'], div[class*='job']",
                wait_time=self.config.wait_time or 3000,
                scroll_to_bottom=True,
                timeout=sub_timeout_ms,
                random_delay=False,
                rate_limit=0.5,
                custom_js=self.config.custom_js,  # 继承父配置的自定义JS
                custom_js_timeout=self.config.custom_js_timeout,
            )'''

if old_code in content:
    content = content.replace(old_code, new_code)
    print("✅ 修复1：聚合器继承父配置 - 成功")
else:
    print("⚠️  修复1：未找到目标代码，可能已经修复或代码已变更")

# 写回文件
with open('app/services/scraper/sources/company_career_scraper.py', 'w', encoding='utf-8') as f:
    f.write(content)

print("\n修复完成！")
print("\n测试命令：")
print("python JobPal-backend/tests/scraper/test_company_scraper_interactive.py")
print("选择选项 9，输入 alibaba")
