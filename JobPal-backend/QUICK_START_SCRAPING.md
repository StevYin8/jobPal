# 快速开始：完整爬虫流程

## 🚀 一键爬取（推荐）

### 方法 1: 小规模测试（2-5 页）

```bash
# 1. 运行测试脚本
/Users/stev/PyCharmMiscProject/.venv/bin/python JobPal-backend/tests/test_scraper.py

# 2. 选择选项 8
选择: 8

# 3. 输入页数
爬取页数: 3
```

**包含功能**:
- ✅ 爬取列表和详情
- ✅ 最新薪资解析（年薪转月薪、验证逻辑）
- ✅ JD 解析（公司简介、任职要求、岗位职责）
- ✅ 联系方式提取（邮箱、电话、微信）
- ✅ 学历要求提取
- ✅ 多岗位自动拆分
- ✅ 自动去重
- ✅ 批量保存到数据库

**预计时间**: 5-10 分钟（3 页约 60 个职位）

---

### 方法 2: 大规模爬取（3 个月数据）

```bash
# 1. 运行测试脚本
/Users/stev/PyCharmMiscProject/.venv/bin/python JobPal-backend/tests/test_scraper.py

# 2. 选择选项 12
选择: 12
```

**包含功能**: 同上

**预计时间**: 30-60 分钟（约 500-1000 个职位）

---

## 📊 查看结果

### 方法 1: 使用测试脚本查询

```bash
# 运行测试脚本
/Users/stev/PyCharmMiscProject/.venv/bin/python JobPal-backend/tests/test_scraper.py

# 选择选项 4
选择: 4
```

### 方法 2: 直接查询数据库

```sql
-- 查看最新职位
SELECT 
  id,
  title,
  company,
  salary_min,
  salary_max,
  salary_months,
  city,
  contact_email,
  education_required,
  created_at
FROM jobs
WHERE source = 'v2ex'
ORDER BY created_at DESC
LIMIT 20;

-- 查看拆分的职位
SELECT 
  source_id,
  title,
  salary_min,
  salary_max,
  contact_email
FROM jobs
WHERE source = 'v2ex'
AND source_id LIKE '%_pos%'
ORDER BY source_id;

-- 统计信息
SELECT 
  COUNT(*) as total_jobs,
  COUNT(CASE WHEN source_id LIKE '%_pos%' THEN 1 END) as split_jobs,
  COUNT(CASE WHEN salary_min IS NOT NULL THEN 1 END) as jobs_with_salary,
  COUNT(CASE WHEN contact_email IS NOT NULL THEN 1 END) as jobs_with_email,
  COUNT(CASE WHEN education_required IS NOT NULL THEN 1 END) as jobs_with_education
FROM jobs
WHERE source = 'v2ex';
```

---

## 🔄 定时任务

### 启用定时任务

定时任务会在每天凌晨 1:00 自动运行，包含所有最新功能。

**配置文件**: `app/services/scheduler.py`

**默认配置**:
```python
- 运行时间: 每天 01:00 (Asia/Shanghai)
- 爬取页数: 20 页
- 时间范围: 最近 30 天
- 批量保存: 每 5 条保存一次
```

**查看状态**:
```bash
# 通过 API
GET /api/admin/scheduler/status
```

**手动触发**:
```bash
# 通过 API
POST /api/admin/scheduler/run
```

---

## 🔧 重新解析已有数据

如果你已经有旧数据，想要重新解析（添加联系方式、学历、拆分多岗位等）：

```bash
# 1. 运行测试脚本
/Users/stev/PyCharmMiscProject/.venv/bin/python JobPal-backend/tests/test_scraper.py

# 2. 选择选项 14
选择: 14

# 3. 配置参数
处理数量限制: [回车，处理全部]
是否调用 AI 解析 JD: n  (如果已经解析过就选 n)
演练模式: n  (选 n 直接写入数据库)
```

**功能**:
- ✅ 检测并拆分多岗位
- ✅ 重新解析薪资（使用最新逻辑）
- ✅ 提取缺失的联系方式
- ✅ 提取缺失的学历要求
- ✅ 可选：重新解析 JD

---

## 📝 完整流程示例

### 场景 1: 第一次使用

```bash
# Step 1: 小规模测试
选择: 8
爬取页数: 2

# Step 2: 检查数据质量
选择: 4

# Step 3: 如果满意，大规模爬取
选择: 12

# Step 4: 启用定时任务（在代码中配置）
```

### 场景 2: 已有旧数据

```bash
# Step 1: 重新解析已有数据
选择: 14
处理数量限制: [回车]
是否调用 AI 解析 JD: n
演练模式: n

# Step 2: 爬取新数据
选择: 12

# Step 3: 启用定时任务
```

### 场景 3: 定期更新

```bash
# 启用定时任务后，每天凌晨 1:00 自动运行
# 无需手动操作

# 如果需要立即更新
POST /api/admin/scheduler/run
```

---

## ⚠️ 注意事项

### 1. 网络问题

如果出现 `ConnectError`：
- 等待 5-10 分钟后重试
- 已增加请求间隔（列表 3 秒，详情 2 秒）
- 如果持续失败，考虑使用代理

### 2. 数据去重

- 使用 `source_id` 自动去重
- 已存在的职位会被跳过
- 不会重复保存相同数据

### 3. 多岗位拆分

- 自动检测并拆分
- 拆分后的岗位有唯一 `source_id`（原ID_pos1, 原ID_pos2...）
- 每个拆分的岗位都会重新解析薪资、联系方式、学历

### 4. 薪资解析

- 自动识别年薪并转换为月薪
- 支持各种格式："15-25k"、"20-40万/年"、"15k起"等
- 有完善的验证逻辑，拒绝不合理的薪资

---

## 📚 相关文档

- `SCRAPER_MULTI_POSITION_UPDATE.md` - 多岗位拆分功能说明
- `SALARY_FIX_SUMMARY.md` - 薪资解析修复总结
- `COMPREHENSIVE_TEST_GUIDE.md` - 完整测试指南
- `TEST_SUMMARY.md` - 测试总结

---

## 🎯 推荐流程

```
1. 小规模测试（选项 8，2-3 页）
   ↓
2. 检查数据质量（选项 4 或 SQL）
   ↓
3. 大规模爬取（选项 12）
   ↓
4. 启用定时任务（自动更新）
```

**就这么简单！** 🎉
