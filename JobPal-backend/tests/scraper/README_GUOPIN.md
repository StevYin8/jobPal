# 国聘网爬虫测试套件

## 概述

这个目录包含国聘网（GuoPin）爬虫的完整测试套件，包括单元测试、集成测试和批量抓取工具。

## 文件说明

### 测试文件

| 文件 | 说明 | 用途 |
|------|------|------|
| `test_guopin.py` | 基础单元测试 | 测试基本的抓取功能 |
| `test_guopin_playwright.py` | Playwright集成测试 | 测试浏览器自动化 |
| `test_guopin_bulk_scrape.py` | **批量抓取工具** | 抓取大量职位数据 |

### 快速开始

#### 1. 运行基础测试

```bash
# 测试基本功能
python3 tests/scraper/test_guopin.py

# 测试Playwright
python3 tests/scraper/test_guopin_playwright.py
```

#### 2. 批量抓取（推荐）

```bash
# 小规模测试（2页）
cd JobPal-backend
./test_bulk_scrape_small.sh

# 抓取全部数据
python3 tests/scraper/test_guopin_bulk_scrape.py --max-pages 0

# 抓取特定条件
python3 tests/scraper/test_guopin_bulk_scrape.py \
  --keywords "Python,Java" \
  --cities "北京,上海" \
  --max-pages 50
```

## 批量抓取详细说明

### 基本用法

```bash
python3 tests/scraper/test_guopin_bulk_scrape.py [OPTIONS]
```

### 常用选项

```bash
# 抓取前100页（默认）
python3 tests/scraper/test_guopin_bulk_scrape.py

# 抓取全部（不限制页数）
python3 tests/scraper/test_guopin_bulk_scrape.py --max-pages 0

# 指定关键词
python3 tests/scraper/test_guopin_bulk_scrape.py --keywords "算法,机器学习"

# 指定城市
python3 tests/scraper/test_guopin_bulk_scrape.py --cities "北京,上海,深圳"

# 自定义输出文件
python3 tests/scraper/test_guopin_bulk_scrape.py --output my_jobs.json

# 调整延迟（避免被封）
python3 tests/scraper/test_guopin_bulk_scrape.py --delay 3.0
```

### 参数说明

| 参数 | 默认值 | 说明 |
|------|--------|------|
| `--max-pages` | 100 | 最大页数（0=不限制） |
| `--page-size` | 20 | 每页职位数 |
| `--delay` | 2.0 | 页面延迟（秒） |
| `--output` | guopin_jobs.json | 输出文件 |
| `--keywords` | None | 关键词（逗号分隔） |
| `--cities` | None | 城市（逗号分隔） |

## 输出格式

批量抓取会生成JSON文件，包含：

```json
{
  "metadata": {
    "total_jobs": 1500,
    "scraped_at": "2026-01-23T15:30:00",
    "source": "guopin",
    "stats": {
      "total_pages": 75,
      "successful_details": 1480,
      "failed_details": 20
    }
  },
  "jobs": [
    {
      "title": "算法工程师",
      "company": "某某公司",
      "city": "北京-海淀区",
      "salary_raw": "20-30K",
      "salary_min": 20000,
      "salary_max": 30000,
      "education_required": "硕士",
      "experience_required": "3年",
      "skills": ["Python", "机器学习"],
      "description": "...",
      "scraped_at": "2026-01-23T15:30:00"
    }
  ]
}
```

## 使用场景

### 1. 市场调研

抓取特定行业的职位数据，分析市场需求：

```bash
python3 tests/scraper/test_guopin_bulk_scrape.py \
  --keywords "人工智能,机器学习,深度学习" \
  --output ai_market_research.json
```

### 2. 薪资分析

对比不同城市的薪资水平：

```bash
# 北京
python3 tests/scraper/test_guopin_bulk_scrape.py \
  --cities "北京" \
  --output beijing_salary.json

# 上海
python3 tests/scraper/test_guopin_bulk_scrape.py \
  --cities "上海" \
  --output shanghai_salary.json
```

### 3. 技能趋势

分析热门技能需求：

```bash
python3 tests/scraper/test_guopin_bulk_scrape.py \
  --max-pages 0 \
  --output skill_trends.json
```

## 性能建议

### 速度 vs 稳定性

| 模式 | 延迟 | 特点 |
|------|------|------|
| 快速 | 1.0秒 | 速度快，可能被限流 |
| 标准 | 2.0秒 | 平衡速度和稳定性（推荐） |
| 稳定 | 3-5秒 | 最稳定，速度较慢 |

### 估算时间

- 每页约需要：`(page_size * 1秒) + delay秒`
- 100页（20个/页）约需要：`100 * (20 + 2) = 2200秒 ≈ 37分钟`
- 建议分批抓取大量数据

## 注意事项

1. **速率限制**
   - 使用合理的延迟时间
   - 避免短时间内大量请求
   - 被封后等待一段时间再试

2. **数据质量**
   - 检查 `failed_details` 数量
   - 验证关键字段是否完整
   - 定期更新数据

3. **存储空间**
   - 每个职位约1-2KB
   - 10000个职位约10-20MB
   - 确保有足够空间

4. **错误处理**
   - 脚本会自动处理大部分错误
   - 连续3页为空会自动停止
   - 详情抓取失败会记录但继续

## 数据分析

抓取完成后，可以使用Python分析数据：

```python
import json
import pandas as pd

# 读取数据
with open('guopin_jobs.json', 'r') as f:
    data = json.load(f)

df = pd.DataFrame(data['jobs'])

# 薪资分析
print("平均薪资:", df['salary_min'].mean())
print("薪资中位数:", df['salary_min'].median())

# 城市分布
print(df['city'].value_counts())

# 学历要求
print(df['education_required'].value_counts())

# 热门技能
all_skills = []
for skills in df['skills'].dropna():
    all_skills.extend(skills)
    
from collections import Counter
print(Counter(all_skills).most_common(20))
```

## 故障排除

### 问题：抓取速度很慢

**解决方案：**
- 减少 `--delay` 参数
- 使用过滤条件减少数据量
- 分批抓取

### 问题：经常被中断

**解决方案：**
- 增加 `--delay` 参数到3-5秒
- 分批抓取，每批之间间隔更长
- 检查网络连接

### 问题：某些字段为空

**解决方案：**
- 这是正常现象（页面可能没有该信息）
- 检查日志中的警告信息
- 验证URL是否正确

## 相关文档

- [批量抓取详细指南](../../GUOPIN_BULK_SCRAPE_GUIDE.md)
- [国聘网爬虫使用指南](../../GUOPIN_USAGE_GUIDE.md)
- [修复总结](../../GUOPIN_ALL_FIXES.md)
- [快速参考](../../GUOPIN_QUICK_REF.md)

## 更新日志

- 2026-01-23: 创建批量抓取工具
- 2026-01-23: 修复公司名称和城市解析
- 2026-01-23: 添加完整的字段解析
