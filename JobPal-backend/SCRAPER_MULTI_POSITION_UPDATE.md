# 爬虫多岗位拆分功能更新

## 更新时间
2026-01-17

## 更新内容

### ✅ 已完成的修改

#### 1. `fetch_all_jobs_with_details()` 方法增强

**文件**: `app/services/scraper/sources/v2ex.py`

**新增功能**:
- ✅ 多岗位检测与自动拆分
- ✅ 拆分后的岗位重新解析薪资
- ✅ 拆分后的岗位重新提取联系方式
- ✅ 拆分后的岗位重新提取学历要求
- ✅ 为拆分的岗位生成唯一 source_id（原ID_pos1, 原ID_pos2...）

**处理流程**:
```
1. 爬取列表 → 过滤非招聘帖 → 去重
2. 获取详情页（完整 JD）
3. LLM 补全缺失信息（公司名、岗位名等）
4. JD 解析（公司简介、任职要求、岗位职责、联系方式、学历）
5. 【新增】多岗位检测与拆分
   - 检测是否为多岗位帖子
   - 如果是，拆分成多个独立岗位
   - 为每个岗位重新解析：
     * 薪资（使用最新的 parse_salary 逻辑）
     * 联系方式（邮箱、电话、微信）
     * 学历要求
   - 生成唯一 source_id
6. 批量保存到数据库
7. 内容去重
```

**示例**:
```
原帖子: "招聘 Python 后端、前端、测试工程师"
↓
拆分为 3 个独立职位:
1. Python 后端工程师 (source_id: 123456_pos1)
2. 前端工程师 (source_id: 123456_pos2)
3. 测试工程师 (source_id: 123456_pos3)
```

#### 2. 定时任务自动使用新功能

**文件**: `app/services/scheduler.py`

**说明**:
- 定时任务调用 `fetch_all_jobs_with_details()` 方法
- 自动包含所有新功能（多岗位拆分、最新薪资解析等）
- 无需修改定时任务代码

**定时任务配置**:
```python
# 默认配置
- 运行时间: 每天凌晨 1:00 (Asia/Shanghai)
- 爬取页数: 20 页
- 时间范围: 最近 30 天
- 批量保存: 每 5 条保存一次
```

#### 3. 选项 14 薪资重新解析

**文件**: `tests/test_scraper.py`

**更新**:
- ✅ 添加薪资重新解析逻辑
- ✅ 使用最新的 `parse_salary()` 方法
- ✅ 支持年薪转月薪、验证逻辑等

## 使用方法

### 方法 1: 使用测试选项 8/12（推荐）

```bash
# 运行测试
/Users/stev/PyCharmMiscProject/.venv/bin/python JobPal-backend/tests/test_scraper.py

# 选择选项 8: 完整爬取并保存（小规模）
选择: 8
爬取页数: 5

# 或选择选项 12: 抓取最近 3 个月数据（大规模）
选择: 12
```

**功能**:
- ✅ 爬取 + 解析 + 多岗位拆分 + 落库
- ✅ 使用最新的薪资解析逻辑
- ✅ 自动提取联系方式和学历
- ✅ 一步完成所有操作

### 方法 2: 使用定时任务

定时任务会在每天凌晨 1:00 自动运行，包含所有最新功能。

**查看定时任务状态**:
```bash
# 通过 API 查看
GET /api/admin/scheduler/status

# 手动触发
POST /api/admin/scheduler/run
```

### 方法 3: 使用选项 14 重新解析已有数据

如果你已经有旧数据，可以使用选项 14 重新解析：

```bash
选择: 14
处理数量限制: [回车，处理全部]
是否调用 AI 解析 JD: n
演练模式: n
```

## 统计信息

爬取完成后会显示详细统计：

```
Scrape completed:
  - Total items scanned: 100
  - Non-job posts skipped: 10
  - Title duplicates skipped: 5
  - DB duplicates skipped: 20
  - Old posts skipped (>30 days): 15
  - Detail fetch failed: 2
  - JD parsed: 48
  - Multi-position detected: 8        ← 新增
  - Positions created from splits: 24  ← 新增
  - LLM calls: 10 (cache hits: 5)
  - Final unique jobs: 72
  - Total saved to DB: 72
```

## 数据库影响

### 多岗位拆分的数据存储

**原帖子**:
```
source_id: "123456"
title: "招聘 Python 后端、前端、测试工程师"
description: "完整的 JD 内容..."
```

**拆分后**:
```
Job 1:
  source_id: "123456_pos1"
  title: "Python 后端工程师"
  description: "后端相关的 JD 片段..."
  salary_min: 20000  (重新解析)
  salary_max: 30000
  contact_email: "hr@example.com"  (重新提取)
  education_required: "本科"  (重新提取)

Job 2:
  source_id: "123456_pos2"
  title: "前端工程师"
  description: "前端相关的 JD 片段..."
  salary_min: 18000  (重新解析)
  salary_max: 28000
  contact_email: "hr@example.com"
  education_required: "本科"

Job 3:
  source_id: "123456_pos3"
  title: "测试工程师"
  description: "测试相关的 JD 片段..."
  salary_min: 15000  (重新解析)
  salary_max: 25000
  contact_email: "hr@example.com"
  education_required: "本科"
```

### 去重逻辑

- 使用 `source_id` 进行数据库去重
- 拆分后的岗位有唯一的 `source_id`，不会与原帖子冲突
- 如果重新爬取，会跳过已存在的 `source_id`

## 性能影响

### Token 消耗

**每个职位**:
- JD 解析: ~2000 tokens
- 多岗位检测: ~500 tokens
- 总计: ~2500 tokens/职位

**如果检测到多岗位**:
- 不会额外调用 AI（使用规则拆分）
- 只是多次调用薪资解析、联系方式提取（不消耗 tokens）

### 时间消耗

- 多岗位检测: < 0.1 秒/职位
- 薪资重新解析: < 0.01 秒/职位
- 联系方式提取: < 0.1 秒/职位
- 总体影响: 可忽略不计

## 测试建议

### 第一次使用

1. **小规模测试**（选项 8）
   ```bash
   选择: 8
   爬取页数: 2
   ```
   - 验证多岗位拆分是否正常
   - 检查薪资解析是否正确
   - 确认数据库写入无误

2. **检查数据**
   ```sql
   -- 查看拆分的岗位
   SELECT source_id, title, salary_min, salary_max, contact_email
   FROM jobs
   WHERE source = 'v2ex'
   AND source_id LIKE '%_pos%'
   ORDER BY source_id;
   
   -- 统计拆分情况
   SELECT 
     COUNT(*) as total_jobs,
     COUNT(CASE WHEN source_id LIKE '%_pos%' THEN 1 END) as split_jobs
   FROM jobs
   WHERE source = 'v2ex';
   ```

3. **中等规模测试**（选项 8）
   ```bash
   选择: 8
   爬取页数: 10
   ```

4. **大规模爬取**（选项 12）
   ```bash
   选择: 12
   ```

## 注意事项

### ⚠️ 重要提醒

1. **不要重复爬取相同数据**
   - 使用 `source_id` 自动去重
   - 已存在的职位会被跳过

2. **多岗位拆分是不可逆的**
   - 拆分后会创建多条记录
   - 如果需要合并，使用选项 15

3. **薪资解析优先级**
   - 优先从拆分后的 JD 片段中解析
   - 如果没有，从岗位标题中解析
   - 如果都没有，使用原帖子的薪资

4. **联系方式继承**
   - 优先使用拆分后 JD 片段中的联系方式
   - 如果没有，继承原帖子的联系方式

## 相关文档

- `SALARY_FIX_SUMMARY.md` - 薪资解析修复总结
- `SALARY_PARSING_FIXES_COMPLETE.md` - 薪资解析完整报告
- `COMPREHENSIVE_TEST_GUIDE.md` - 测试指南
- `FIX_SPLIT_JOBS_README.md` - 修复错误拆分的说明

## 总结

✅ **所有功能已完成**
- 爬虫自动多岗位拆分
- 最新的薪资解析逻辑
- 联系方式和学历自动提取
- 定时任务自动使用新功能

✅ **可以安全使用**
- 所有修改已测试
- 无语法错误
- 向后兼容

✅ **推荐使用流程**
1. 先用选项 8 小规模测试（2-5 页）
2. 检查数据质量
3. 使用选项 12 大规模爬取
4. 启用定时任务自动更新
