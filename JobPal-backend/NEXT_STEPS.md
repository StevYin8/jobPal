# 下一步操作指南

## 📋 已完成的工作

✅ **1. 更新了选择器配置**
- 文件: `app/services/scraper/sources/company_configs.py`
- 修改: 第52行 `job_item_selector` 和 第78行 `wait_for`
- 新选择器基于 Fusion Design 组件库 (阿里系使用的React组件库)

✅ **2. 增强了调试功能**
- 文件: `app/services/scraper/sources/company_career_scraper.py`
- 修改: 第782-795行
- 功能: 当找不到职位时，自动打印页面上所有div的class名称

✅ **3. 创建了测试脚本**
- `run_alibaba_test.sh` - 自动化测试脚本
- `inspect_alibaba_page.py` - 页面结构分析脚本
- `test_alibaba_selector.py` - 快速选择器测试

✅ **4. 创建了文档**
- `ALIBABA_SELECTOR_FIX.md` - 详细修复方案
- `SELECTOR_UPDATE_SUMMARY.md` - 修改总结
- `NEXT_STEPS.md` - 本文档

## 🎯 现在需要做什么

### 第一步: 运行测试

```bash
cd JobPal-backend
source .venv/bin/activate
python3 tests/scraper/test_company_scraper_interactive.py
```

当提示选择时，输入 `9` (测试阿里巴巴)

### 第二步: 查看结果

测试会输出详细日志，重点关注:

**✅ 成功的标志:**
```
Selector '.item-container' found 50 items
抓到职位 #1: 阿里云智能工程师 | URL: https://... | City: 杭州
抓到职位 #2: 运维开发工程师 | URL: https://... | City: 北京
...
```

**❌ 失败的标志:**
```
Selector '...' found 1 items
过滤导航元素: 意向单
No job items found
```

### 第三步: 根据结果采取行动

#### 情况A: 测试成功 ✅

恭喜! 选择器修复成功。可以继续测试其他阿里系子站:
- careers.aliyun.com
- talent.alibaba.com
- talent.antgroup.com
- 等等

#### 情况B: 仍然失败 ❌

查看调试输出中的 "页面上前50个div的class" 部分:

```bash
# 如果有日志文件
grep "页面上前50个div" -A 30 alibaba_test_output.log

# 或者直接看终端输出
```

**示例输出:**
```
[阿里巴巴] 页面上前50个div的class:
  [1] class='header-container' | text='首页 社会招聘 校园招聘'
  [2] class='nav-menu' | text='首页'
  [3] class='position-card-wrapper' | text='阿里云智能工程师 杭州 本科及以上'  ← 这个!
  [4] class='position-card-wrapper' | text='运维开发工程师 北京 本科及以上'    ← 这个!
  ...
```

找到包含职位标题的div (如 "阿里云智能工程师")，记录其class名称 (如 `position-card-wrapper`)

### 第四步: 更新选择器 (如果需要)

如果发现正确的class名称 (假设是 `position-card-wrapper`):

1. 打开 `app/services/scraper/sources/company_configs.py`
2. 找到第52行的 `job_item_selector`
3. 将新的class名称添加到最前面:

```python
job_item_selector=".position-card-wrapper, .item-container, .next-card, ..."
```

4. 同样更新第78行的 `wait_for`:

```python
wait_for=".position-card-wrapper, .item-container, .next-card"
```

5. 保存文件，重新运行测试

## 🔍 调试技巧

### 技巧1: 查看保存的HTML

测试失败时会自动保存HTML:

```bash
# 查看主站HTML
ls -lh debug_alibaba_no_items.html

# 查看子站HTML
ls -lh tests/scraper/debug_agg_probe_*.html

# 搜索职位标题
grep -i "工程师" debug_alibaba_no_items.html | head -5
```

### 技巧2: 使用浏览器开发者工具

1. 打开浏览器访问: https://careers.aliyun.com/campus/position-list?campusType=freshman&lang=zh
2. 按 F12 打开开发者工具
3. 点击 "Elements" 标签
4. 使用选择器工具 (Ctrl+Shift+C) 点击一个职位卡片
5. 查看该元素的class名称
6. 更新配置文件中的选择器

### 技巧3: 测试单个选择器

创建一个简单的测试脚本:

```python
from bs4 import BeautifulSoup

# 读取保存的HTML
with open('debug_alibaba_no_items.html', 'r', encoding='utf-8') as f:
    html = f.read()

soup = BeautifulSoup(html, 'html.parser')

# 测试不同的选择器
selectors = [
    ".item-container",
    ".next-card",
    ".position-card-wrapper",
    "div[class*='position']",
]

for selector in selectors:
    items = soup.select(selector)
    print(f"{selector:40} | 找到 {len(items):3} 个")
    if items:
        print(f"  第1个: {items[0].get_text(strip=True)[:50]}")
```

## 📞 需要帮助?

如果遇到以下情况:

1. **测试脚本无法运行**
   - 检查虚拟环境是否激活: `source .venv/bin/activate`
   - 检查依赖是否安装: `pip install -r requirements.txt`

2. **找不到正确的选择器**
   - 提供 "页面上前50个div的class" 的输出
   - 提供 `debug_alibaba_no_items.html` 文件
   - 说明看到了哪些职位标题

3. **选择器正确但仍无职位**
   - 可能是页面加载时间不够，尝试增加 `wait_time`
   - 可能是反爬虫机制，需要添加更多等待或模拟人类行为

## 📊 预期结果

修复成功后，阿里巴巴聚合器应该能够:

1. ✅ 从 JSON 源发现 55 个子站
2. ✅ 探测每个子站的职位列表页
3. ✅ 从每个子站抓取 10-50 个职位
4. ✅ 总共抓取 500+ 个职位
5. ✅ 过滤掉导航元素 ("首页", "意向单" 等)
6. ✅ 提取职位标题、城市、URL等信息

## 🚀 完成后

选择器修复并验证成功后:

1. 提交代码:
   ```bash
   git add app/services/scraper/sources/company_configs.py
   git add app/services/scraper/sources/company_career_scraper.py
   git commit -m "fix: 修复阿里巴巴选择器，支持Fusion Design组件"
   ```

2. 测试其他公司的爬虫是否受影响

3. 部署到生产环境

---

**准备好了吗? 开始测试吧! 🎉**

```bash
cd JobPal-backend
source .venv/bin/activate
python3 tests/scraper/test_company_scraper_interactive.py
# 输入: 9
```
