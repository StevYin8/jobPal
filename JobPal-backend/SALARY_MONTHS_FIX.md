# Salary Months 解析修复

## 🐛 问题描述

**症状**: 描述中明确写着 `(30-50k · 15)` 表示 15 薪，但数据库中 `salary_months` 字段却是 12。

**原因**: 薪资月数的正则表达式只匹配 `14薪` 格式，不匹配 `· 15`、`·15`、`* 14`、`x 13` 等格式。

## ✅ 修复内容

### 修改的文件
`JobPal-backend/app/services/scraper/base.py`

### 修改前
```python
# Extract months (14薪, 13薪, etc.)
months_match = re.search(r'(\d+)\s*薪', salary_str)
if months_match:
    months = int(months_match.group(1))
```

**问题**: 只能匹配 `14薪` 这种格式

### 修改后
```python
# Extract months (14薪, 13薪, etc.)
# Patterns: "14薪", "· 15", "·15", "x15", "* 15"
months_match = re.search(r'[·•\*x×]\s*(\d+)(?:\s*薪)?', salary_str)
if not months_match:
    months_match = re.search(r'(\d+)\s*薪', salary_str)

if months_match:
    months = int(months_match.group(1))
    # Validate months (should be between 12-24)
    if 12 <= months <= 24:
        pass  # Valid
    else:
        months = 12  # Reset to default if invalid
```

**改进**:
1. 支持多种分隔符：`·`、`•`、`*`、`x`、`×`
2. 支持有无空格：`· 15` 和 `·15` 都可以
3. 支持有无"薪"字：`· 15` 和 `· 15薪` 都可以
4. 添加验证：月数必须在 12-24 之间

## 🧪 测试结果

运行 `test_salary_months_fix.py`，所有 12 个测试用例全部通过：

```
✅ 30-50k · 15        -> 30,000-50,000 元/月, 15薪
✅ 30-50k·15          -> 30,000-50,000 元/月, 15薪
✅ 20-35k * 14        -> 20,000-35,000 元/月, 14薪
✅ 20-35k*14          -> 20,000-35,000 元/月, 14薪
✅ 15-25k x 13        -> 15,000-25,000 元/月, 13薪
✅ 15-25k x13         -> 15,000-25,000 元/月, 13薪
✅ 15-25k·14薪        -> 15,000-25,000 元/月, 14薪
✅ 15-25k 14薪        -> 15,000-25,000 元/月, 14薪
✅ 15-25k             -> 15,000-25,000 元/月, 12薪
✅ 工作地点：北京, 上地 (30-50k · 15) -> 30,000-50,000 元/月, 15薪
✅ 薪资: 20-30k•13薪  -> 20,000-30,000 元/月, 13薪
✅ 25k-40k×15         -> 25,000-40,000 元/月, 15薪
```

## 🔧 修复已有数据

### 方法 1: 运行修复脚本（推荐）

```bash
# 1. 确保 MySQL 运行
brew services start mysql
# 或
mysql.server start

# 2. 运行修复脚本
cd JobPal-backend
python fix_salary_months.py
```

这会：
- 扫描数据库中所有 V2EX 职位
- 从 `salary_raw`、`description`、`title` 中重新提取薪资月数
- 更新不正确的 `salary_months` 字段

### 方法 2: 重新爬取

```bash
# 删除现有数据，重新爬取
cd JobPal-backend
python tests/test_scraper.py
# 选择 14: 重新解析 V2EX 数据
```

### 方法 3: 手动 SQL 更新

如果你知道具体哪些记录需要更新：

```sql
-- 示例：更新特定职位的薪资月数
UPDATE jobs 
SET salary_months = 15 
WHERE source_id = '1186108' AND source = 'v2ex';

-- 批量更新：从 salary_raw 中提取
UPDATE jobs 
SET salary_months = 15 
WHERE source = 'v2ex' 
  AND (salary_raw LIKE '%· 15%' OR salary_raw LIKE '%·15%');
```

## 📊 影响范围

### 新数据
- ✅ 从现在开始爬取的所有数据都会正确解析薪资月数

### 已有数据
- ⚠️ 需要运行修复脚本或重新爬取
- 影响的数据：所有使用 `· 15`、`* 14` 等格式的职位

## 🎯 验证修复

### 1. 测试新的解析逻辑
```bash
python test_salary_months_fix.py
```

### 2. 检查数据库
```sql
-- 查看薪资月数分布
SELECT salary_months, COUNT(*) as count 
FROM jobs 
WHERE source = 'v2ex' 
GROUP BY salary_months 
ORDER BY salary_months;

-- 查看具体记录
SELECT title, salary_raw, salary_months 
FROM jobs 
WHERE source = 'v2ex' 
  AND salary_raw IS NOT NULL 
LIMIT 10;
```

### 3. 运行爬虫测试
```bash
python tests/test_scraper.py
# 选择 8: 完整爬取并保存数据库
# 检查新爬取的数据是否正确
```

## 📝 支持的格式

| 格式 | 示例 | 解析结果 |
|------|------|----------|
| 标准格式 | `15-25k 14薪` | 14薪 |
| 点号分隔 | `30-50k · 15` | 15薪 |
| 无空格 | `30-50k·15` | 15薪 |
| 星号分隔 | `20-35k * 14` | 14薪 |
| x 分隔 | `15-25k x 13` | 13薪 |
| 乘号分隔 | `25k-40k×15` | 15薪 |
| 圆点分隔 | `20-30k•13薪` | 13薪 |
| 无月数 | `15-25k` | 12薪（默认） |

## 🚀 后续优化

1. **自动修复**: 在爬虫启动时自动检查并修复已有数据
2. **数据验证**: 添加数据质量检查，确保 salary_months 的准确性
3. **监控告警**: 如果发现 salary_months 异常（如 > 24 或 < 12），发出告警

## 📚 相关文件

- `app/services/scraper/base.py` - 薪资解析核心逻辑
- `test_salary_months_fix.py` - 测试脚本
- `fix_salary_months.py` - 数据修复脚本
- `SALARY_FIX_SUMMARY.md` - 之前的薪资修复总结
